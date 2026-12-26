import CoreGraphics
import Foundation

@main
struct ShortcutDeliveryCheck {
    static func main() {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var time: TimeInterval = 100
        let manager = SkillManager(defaults: defaults, now: { time })
        manager.createProfile(name: "Shortcut check")
        for key in ["J", "H", "J"] {
            manager.addSkill(Skill(name: key, key: key, cooldown: 90))
        }

        let monitor = KeyMonitor()
        var accepts = true
        monitor.acceptsGlobalEvent = { accepts }
        var received: [String] = []
        monitor.onGlobalShortcut = { key, pressedAt in
            received.append(key)
            manager.triggerSkill(withKey: key, pressedAt: pressedAt)
        }
        monitor.enqueueGlobalShortcut("J", timestamp: 100_000_000_000)
        monitor.enqueueGlobalShortcut("H", timestamp: 100_050_000_000)
        monitor.enqueueGlobalShortcut("J", timestamp: 100_100_000_000)
        precondition(received.isEmpty)
        time = 102.4
        drain()
        precondition(received == ["J", "H", "J"])
        let remaining = manager.skills.map(\.remainingTime)
        for (actual, expected) in zip(remaining, [87.7, 87.65, 87.7]) {
            precondition(abs(actual - expected) < 0.00001)
        }

        monitor.enqueueGlobalShortcut("J", timestamp: 102_400_000_000)
        accepts = false
        drain()
        precondition(received.count == 3)
        accepts = true
        monitor.enqueueGlobalShortcut("J", timestamp: 102_400_000_000)
        monitor.stopMonitoring()
        drain()
        precondition(received.count == 3)

        manager.isEditingVoiceAlerts = true
        manager.triggerSkill(withKey: "J")
        precondition(manager.skills.map(\.remainingTime) == remaining)
        manager.resetAllCooldowns()
        print("PASS: burst delivery in order, delayed key timestamps, shared-key timing, and pause/stop guards")
    }

    private static func drain() {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.15))
    }
}
