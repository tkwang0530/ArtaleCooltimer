import Foundation

@main
struct Checks {
    static func main() throws {
        let name = "Artale.ReorderTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let manager = SkillManager(defaults: defaults)
        manager.createProfile(name: "First")
        let first = manager.activeProfileID!
        manager.createProfile(name: "Second")
        let second = manager.activeProfileID!
        let a = Skill(name: "a", key: "A", cooldown: 30)
        let b = Skill(name: "b", key: "B", cooldown: 30, isVisible: false)
        let c = Skill(name: "c", key: "C", cooldown: 30)
        for skill in [a,b,c] { manager.addSkill(skill) }
        manager.triggerSkill(withKey: "A")
        precondition(manager.moveTimer(a.id, to: c.id))
        precondition(manager.skills.map(\.id) == [b.id, c.id, a.id])
        precondition(manager.skills.filter(\.isVisible).map(\.id) == [c.id, a.id])
        precondition(manager.moveTimer(a.id, to: b.id))
        precondition(manager.skills.map(\.id) == [a.id, b.id, c.id])
        precondition(!manager.moveTimer(a.id, to: UUID()))
        precondition(manager.moveProfile(second, to: first))
        precondition(manager.activeProfileID == second && manager.skills[0].isActive)
        let reopened = SkillManager(defaults: defaults)
        precondition(reopened.profiles.map(\.id) == [second, first])
        precondition(reopened.activeProfileID == second && reopened.skills.map(\.id) == [a.id, b.id, c.id])
        reopened.triggerSkill(withKey: "B")
        reopened.testCountdown(id: b.id)
        precondition(!reopened.skills[1].isActive, "Legacy hidden timer is disabled")
        let icon = Data([1, 2, 3])
        reopened.skills[0].iconData = icon
        reopened.skills[0].note = "69%"
        reopened.skills[0].voiceAlerts[1].message = "提醒測試"
        reopened.skills[0].endMode = .repeatCountdown
        reopened.triggerSkill(withKey: "A")
        reopened.triggerSkill(withKey: "C")
        precondition(reopened.skills[0].isActive && reopened.skills[2].isActive)
        reopened.setTimerEnabled(false, id: a.id)
        precondition(!reopened.skills[0].isActive && reopened.skills[0].remainingTime == 0)
        precondition(reopened.skills[2].isActive, "Disabling one timer does not reset others")
        reopened.triggerSkill(withKey: "A")
        precondition(!reopened.skills[0].isActive)
        let restored = SkillManager(defaults: defaults)
        let saved = restored.skills[0]
        precondition(!saved.isEnabled && saved.key == "A" && saved.cooldown == 30 &&
                     saved.note == "69%" && saved.iconData == icon && saved.endMode == .repeatCountdown &&
                     saved.voiceAlerts[1].message == "提醒測試")
        restored.setTimerEnabled(true, id: a.id)
        precondition(!restored.skills[0].isActive)
        restored.triggerSkill(withKey: "A")
        precondition(restored.skills[0].isActive)
        print("PASS: timer and profile reorder, visible order, persistence, running countdown")
        print("PASS: disabled timers, settings preserved, re-enable and other timers unaffected")
    }
}
