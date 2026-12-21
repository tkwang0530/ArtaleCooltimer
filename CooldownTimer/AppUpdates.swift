import AppKit
import Combine

@MainActor
final class AppUpdates: ObservableObject {
    private static let preference = "automaticallyChecksGitHubReleases"
    private static let lastCheckKey = "lastGitHubUpdateCheck"
    private static let interval: TimeInterval = 24 * 60 * 60

    @Published private(set) var canCheck = true
    @Published private(set) var automaticallyChecks: Bool
    private let defaults: UserDefaults
    private let releases: GitHubReleases
    private var timer: Timer?
    private var lastOfferedVersion: ReleaseVersion?
    private var rateLimit: GitHubReleases.RateLimit?

    static func automaticCheckDelay(lastCheck: Date?, now: Date = Date()) -> TimeInterval {
        guard let lastCheck, lastCheck <= now else { return 0 }
        return max(0, interval - now.timeIntervalSince(lastCheck))
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.releases = GitHubReleases()
        automaticallyChecks = defaults.bool(forKey: Self.preference)
    }

    func start() {
        timer?.invalidate()
        timer = nil
        guard automaticallyChecks else { return }
        scheduleAutomaticCheck()
    }

    private func scheduleAutomaticCheck() {
        timer?.invalidate()
        guard automaticallyChecks else { return }
        let delay = Self.automaticCheckDelay(lastCheck: defaults.object(forKey: Self.lastCheckKey) as? Date)
        if delay == 0, canCheck, rateLimit?.retryAt ?? .distantPast <= Date() {
            beginCheck(manual: false)
            return
        }
        let wait = max(1, delay, rateLimit?.retryAt.timeIntervalSinceNow ?? 0)
        timer = Timer.scheduledTimer(withTimeInterval: wait, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in self?.scheduleAutomaticCheck() }
        }
    }

    func setAutomaticallyChecks(_ enabled: Bool) {
        automaticallyChecks = enabled
        defaults.set(enabled, forKey: Self.preference)
        start()
    }

    func check() {
        beginCheck(manual: true)
    }

    private func beginCheck(manual: Bool) {
        guard canCheck, manual || automaticallyChecks else { return }
        if let rateLimit, rateLimit.retryAt > Date() {
            if manual { showRateLimit(rateLimit) }
            return
        }
        rateLimit = nil
        guard let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let current = ReleaseVersion(version) else { return }
        canCheck = false
        defaults.set(Date(), forKey: Self.lastCheckKey)
        Task {
            defer {
                canCheck = true
                if automaticallyChecks { scheduleAutomaticCheck() }
            }
            do {
                let update = try await releases.newest(after: current)
                guard manual || automaticallyChecks else { return }
                if let update {
                    guard manual || lastOfferedVersion != update.version else { return }
                    lastOfferedVersion = update.version
                    let choice = show(title: "有新版 v\(update.version)",
                                      message: "要前往 GitHub 下載新版嗎？目前的 App 不會自動替換。", downloadButton: "前往下載")
                    Self.handleDownloadChoice(choice, page: update.page) { NSWorkspace.shared.open($0) }
                } else if manual {
                    _ = show(title: "沒有可用更新", message: "目前版本：v\(current)")
                }
            } catch let limit as GitHubReleases.RateLimit {
                rateLimit = limit
                if manual { showRateLimit(limit) }
            } catch {
                if manual {
                    _ = show(title: "無法檢查更新", message: "連線至 GitHub 時發生問題，請稍後再試。")
                }
            }
        }
    }

    private func showRateLimit(_ limit: GitHubReleases.RateLimit) {
        let retryTime = limit.retryAt.formatted(date: .abbreviated, time: .standard)
        let retryMessage = limit.isEstimated ? "GitHub 未提供重試時間，建議於 \(retryTime) 後再試。" : "可於 \(retryTime) 後再試。"
        let choice = show(title: "GitHub 更新查詢額度已用完",
                          message: "\(retryMessage)\n\n也可以直接開啟下載頁查看最新版本。",
                          downloadButton: "開啟下載頁")
        Self.handleDownloadChoice(choice, page: GitHubReleases.downloadPage) { NSWorkspace.shared.open($0) }
    }

    static func handleDownloadChoice(_ choice: NSApplication.ModalResponse, page: URL, open: (URL) -> Void) {
        if choice == .alertFirstButtonReturn { open(page) }
    }

    private func show(title: String, message: String, downloadButton: String? = nil) -> NSApplication.ModalResponse {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: downloadButton ?? "好")
        if downloadButton != nil {
            alert.addButton(withTitle: "稍後").keyEquivalent = "\u{1b}"
        }
        alert.window.level = .floating
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal()
    }
}
