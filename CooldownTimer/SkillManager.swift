import Foundation
import Combine
import SwiftUI

class SkillManager: ObservableObject {
    @Published var skills: [Skill] = []
    @Published var isInputLocked = false
    private var timers: [UUID: Timer] = [:]
    
    init() {
        loadSkills()
    }
    
    private let saveKey = "SavedSkills_v1"
    
    func saveSkills() {
        if let encoded = try? JSONEncoder().encode(skills) {
            UserDefaults.standard.set(encoded, forKey: saveKey)
        }
    }
    
    func loadSkills() {
        if let data = UserDefaults.standard.data(forKey: saveKey),
           let decoded = try? JSONDecoder().decode([Skill].self, from: data) {
            skills = decoded.map { skill in
                var cleanSkill = skill
                cleanSkill.isActive = false
                cleanSkill.remainingTime = 0
                return cleanSkill
            }
        } else {
            loadDefaultSkills()
            saveSkills()
        }
    }
    
    func loadDefaultSkills() {
        skills = [
            Skill(name: "章魚", key: "Ctrl", cooldown: 10),
            Skill(name: "海鷗", key: "A", cooldown: 5),
            Skill(name: "鳥蛋", key: "F", cooldown: 30),
            Skill(name: "楓祝", key: "Help", cooldown: 270),
            Skill(name: "Buff機", key: "1", cooldown: 290),
            Skill(name: "章魚燒", key: "PgUp", cooldown: 300),
            Skill(name: "雪花", key: "PgUp", cooldown: 600),
            Skill(name: "迴避藥丸", key: "PgDn", cooldown: 600),
            Skill(name: "疼痛舒緩", key: "Del", cooldown: 1800),
        ]
    }
    
    func triggerSkill(withKey key: String) {
        guard !isInputLocked else { return }
        
        let requestedKey = canonicalKey(key)
        let indices = skills.indices.filter { canonicalKey(skills[$0].key) == requestedKey }
        
        if indices.isEmpty { return }
        
        for index in indices {
            let id = skills[index].id
            
            if let existingTimer = timers[id] {
                existingTimer.invalidate()
            }
            
            skills[index].isActive = true
            skills[index].remainingTime = skills[index].cooldown
            
            let timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                self?.updateSkillTimer(id: id)
            }
            timers[id] = timer
        }
    }
    
    private func updateSkillTimer(id: UUID) {
        guard let index = skills.firstIndex(where: { $0.id == id }) else {
            return
        }
        
        skills[index].remainingTime -= 0.1
        
        if skills[index].remainingTime <= 0 {
            if skills[index].repeatsWhenFinished && skills[index].cooldown > 0 {
                skills[index].remainingTime = skills[index].cooldown
                return
            }
            
            skills[index].isActive = false
            skills[index].remainingTime = 0
            timers[id]?.invalidate()
            timers.removeValue(forKey: id)
        }
    }
    
    func addSkill(name: String, key: String, cooldown: Double, iconData: Data? = nil) {
        var newSkill = Skill(name: name, key: key, cooldown: cooldown)
        newSkill.iconData = iconData
        skills.append(newSkill)
        saveSkills()
    }

    func setIcon(_ data: Data?, for id: UUID) {
        guard let index = skills.firstIndex(where: { $0.id == id }) else { return }
        skills[index].iconData = data
        saveSkills()
    }
    
    func removeSkill(at index: Int) {
        let skill = skills[index]
        timers[skill.id]?.invalidate()
        timers.removeValue(forKey: skill.id)
        skills.remove(at: index)
        saveSkills()
    }
    
    func resetAllCooldowns() {
        for timer in timers.values {
            timer.invalidate()
        }
        timers.removeAll()
        
        for index in skills.indices {
            skills[index].isActive = false
            skills[index].remainingTime = 0
        }
    }
    
    func move(from source: IndexSet, to destination: Int) {
        skills.move(fromOffsets: source, toOffset: destination)
        saveSkills()
    }
    
    func save() {
        saveSkills()
    }

    private func canonicalKey(_ key: String) -> String {
        switch key {
        case "Ins":
            return "Help"
        default:
            return key
        }
    }
}
