import Combine
import Sparkle

final class AppUpdates: ObservableObject {
    // Sparkle presents the install prompt; silent installs are disabled in Info.plist.
    private let controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil
    )
    @Published private(set) var canCheck = false
    @Published private(set) var automaticallyChecks = false
    private var observations: [NSKeyValueObservation] = []

    func start() {
        controller.startUpdater()
        let updater = controller.updater
        observations = [
            updater.observe(\.canCheckForUpdates, options: [.initial, .new]) { [weak self] updater, _ in
                self?.canCheck = updater.canCheckForUpdates
            },
            updater.observe(\.automaticallyChecksForUpdates, options: [.initial, .new]) { [weak self] updater, _ in
                self?.automaticallyChecks = updater.automaticallyChecksForUpdates
            }
        ]
    }

    func setAutomaticallyChecks(_ enabled: Bool) {
        controller.updater.automaticallyChecksForUpdates = enabled
    }

    func check() {
        controller.checkForUpdates(nil)
    }
}
