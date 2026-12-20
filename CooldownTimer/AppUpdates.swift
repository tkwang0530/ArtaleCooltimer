import AppKit
import Combine

@MainActor
final class AppUpdates: ObservableObject {
    private static let preference = "automaticallyChecksGitHubReleases"
    private static let interval: TimeInterval = 24 * 60 * 60

    @Published private(set) var canCheck = true
    @Published private(set) var automaticallyChecks: Bool
    private let defaults: UserDefaults
    private let releases: GitHubReleases
    private var timer: Timer?
    private var lastOfferedVersion: ReleaseVersion?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.releases = GitHubReleases()
        automaticallyChecks = defaults.bool(forKey: Self.preference)
    }

    func start() {
        timer?.invalidate()
        timer = nil
        guard automaticallyChecks else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.beginCheck(manual: false) }
        }
        beginCheck(manual: false)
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
        guard let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let current = ReleaseVersion(version) else { return }
        canCheck = false
        Task {
            defer { canCheck = true }
            do {
                let update = try await releases.newest(after: current)
                guard manual || automaticallyChecks else { return }
                if let update {
                    guard manual || lastOfferedVersion != update.version else { return }
                    lastOfferedVersion = update.version
                    let choice = show(title: "有新版 v\(update.version)",
                                      message: "要前往 GitHub 下載新版嗎？目前的 App 不會自動替換。", offerDownload: true)
                    Self.handleDownloadChoice(choice, for: update) { NSWorkspace.shared.open($0) }
                } else if manual {
                    _ = show(title: "沒有可用更新", message: "目前版本：v\(current)")
                }
            } catch {
                if manual {
                    _ = show(title: "無法檢查更新", message: "連線至 GitHub 時發生問題，請稍後再試。")
                }
            }
        }
    }

    static func handleDownloadChoice(_ choice: NSApplication.ModalResponse, for update: GitHubReleases.Update, open: (URL) -> Void) {
        if choice == .alertFirstButtonReturn { open(update.page) }
    }

    private func show(title: String, message: String, offerDownload: Bool = false) -> NSApplication.ModalResponse {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: offerDownload ? "前往下載" : "好")
        if offerDownload {
            alert.addButton(withTitle: "稍後").keyEquivalent = "\u{1b}"
        }
        alert.window.level = .floating
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal()
    }
}
