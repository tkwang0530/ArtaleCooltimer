import Foundation
import Combine

@main
struct CountdownDriftCheck {
    static func main() {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var time: TimeInterval = 100
        let manager = SkillManager(defaults: defaults, now: { time })
        manager.createProfile(name: "Drift check")
        manager.addSkill(Skill(name: "Charm", key: "J", cooldown: 90))
        var confirmation = Skill(name: "Confirmation", key: "K", cooldown: 30)
        confirmation.endMode = .reminder
        manager.addSkill(confirmation)
        manager.addSkill(Skill(name: "Loop", key: "L", cooldown: 20, repeatsWhenFinished: true))
        manager.triggerSkill(withKey: "J")
        manager.triggerSkill(withKey: "K")
        manager.triggerSkill(withKey: "L")

        // The clock advances while the run loop cannot deliver any callbacks.
        time += 80
        tick()
        precondition(manager.skills[0].remainingTime == 10)
        precondition(!manager.skills[1].isActive && manager.skills[1].isAwaitingShortcut)
        precondition(manager.skills[2].isActive && manager.skills[2].remainingTime == 20)
        time += 5
        tick()
        precondition(manager.skills[2].remainingTime == 15)
        manager.triggerSkill(withKey: "K")
        precondition(manager.skills[1].remainingTime == 30 && !manager.skills[1].isAwaitingShortcut)
        manager.triggerSkill(withKey: "J")
        time += 2
        tick()
        precondition(manager.skills[0].remainingTime == 88)
        manager.resetAllCooldowns()
        time += 100
        tick()
        precondition(manager.skills.allSatisfy { !$0.isActive && $0.remainingTime == 0 })

        checkBusyRunLoop(defaults)
        checkSparseUpdates(defaults)
        print("PASS: elapsed-time catch-up, looping cadence, expiration confirmation, retrigger and reset")
    }

    private static func checkSparseUpdates(_ defaults: UserDefaults) {
        var time: TimeInterval = 100
        let manager = SkillManager(defaults: defaults, now: { time })
        manager.createProfile(name: "Recording reproduction")
        manager.addSkill(Skill(name: "Charm", key: "J", cooldown: 44))
        manager.addSkill(Skill(name: "Snake", key: "H", cooldown: 89))
        manager.addSkill(Skill(name: "Revive", key: "E", cooldown: 1014))
        for key in ["J", "H", "E"] { manager.triggerSkill(withKey: key) }
        let initial = manager.skills.map(\.remainingTime)
        for seconds in stride(from: 4.0, through: 32.0, by: 4.0) {
            time = 100 + seconds
            tick()
            precondition(manager.skills.map(\.remainingTime) == initial.map { $0 - seconds })
        }
        manager.resetAllCooldowns()
        print("PASS: with sparse updates, 32 real seconds deduct 32 seconds from all three timers")
    }

    private static func checkBusyRunLoop(_ defaults: UserDefaults) {
        let manager = SkillManager(defaults: defaults)
        manager.createProfile(name: "Busy run loop")
        let cooldowns: [Double] = [75, 1140, 600, 300, 300, 570, 110, 180, 150, 50, 120, 10, 110]
        for (index, duration) in cooldowns.enumerated() {
            manager.addSkill(Skill(name: "Timer \(index)", key: "J", cooldown: duration))
        }
        manager.triggerSkill(withKey: "J")
        var changes = 0
        let observation = manager.$skills.dropFirst().sink { _ in changes += 1 }
        Thread.sleep(forTimeInterval: 2.4)
        precondition(manager.skills.map(\.remainingTime) == cooldowns)
        let limit = Date(timeIntervalSinceNow: 1)
        while changes == 0 && Date() < limit {
            RunLoop.main.run(mode: .default, before: limit)
        }
        precondition(changes == 1, "One tick should publish all 13 timers together")
        for (skill, cooldown) in zip(manager.skills, cooldowns) {
            precondition((cooldown - skill.remainingTime) >= 2.35)
        }
        precondition(ceil(manager.skills[9].remainingTime) == 48)
        observation.cancel()
        manager.resetAllCooldowns()
        print("PASS: 13 timers froze for 2.4 seconds; J recovered from 50 to 48 in one shared update")
    }

    private static func tick() {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.15))
    }
}
