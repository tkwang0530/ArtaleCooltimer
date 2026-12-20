import Foundation
import Combine
import SwiftUI
import AVFoundation

class SkillManager: ObservableObject {
    static let voiceVolumeKey = "voiceAlertVolume"
    static let uiScaleKey = "uiScale"
    static let settingsBackupURL = URL.applicationSupportDirectory
        .appendingPathComponent(Bundle.main.bundleIdentifier ?? "Ming.CooldownTimer", isDirectory: true)
        .appendingPathComponent("Settings.json")

    @Published var skills: [Skill] = []
    @Published var isInputLocked = false
    var isEditingVoiceAlerts = false
    private var timers: [UUID: Timer] = [:]
    private let defaults: UserDefaults
    private let resourceBundle: Bundle
    private let backupURL: URL?
    private lazy var speech = AVSpeechSynthesizer()
    private lazy var alertVoice: AVSpeechSynthesisVoice? = {
        let voices = AVSpeechSynthesisVoice.speechVoices()
        return voices.first { $0.language == "zh-TW" && $0.name == "Meijia" }
            ?? voices.first { $0.language == "zh-TW" && $0.gender == .female }
            ?? voices.first { $0.language == "zh-CN" && $0.gender == .female }
            ?? AVSpeechSynthesisVoice(language: "zh-TW")
    }()
    
    init(defaults: UserDefaults = .standard, resourceBundle: Bundle = .main, backupURL: URL? = nil) {
        self.defaults = defaults
        self.resourceBundle = resourceBundle
        self.backupURL = backupURL
        loadSkills()
    }
    
    private let saveKey = "SavedSkills_v1"
    
    func saveSkills() {
        if let encoded = try? JSONEncoder().encode(skills) {
            defaults.set(encoded, forKey: saveKey)
            backUpSettings()
        }
    }

    func backUpSettings() {
        guard let backupURL else { return }
        let backup = SettingsBackup(
            skills: skills,
            uiScale: defaults.object(forKey: Self.uiScaleKey) as? Double ?? 1,
            voiceVolume: defaults.object(forKey: Self.voiceVolumeKey) as? Double ?? 1
        )
        do {
            try FileManager.default.createDirectory(at: backupURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try backup.encoded().write(to: backupURL, options: .atomic)
        } catch {
            NSLog("Could not back up timer settings: %@", error.localizedDescription)
        }
    }
    
    func loadSkills() {
        if let data = defaults.data(forKey: saveKey),
           let decoded = try? JSONDecoder().decode([Skill].self, from: data) {
            skills = decoded.map { skill in
                var cleanSkill = skill
                cleanSkill.isActive = false
                cleanSkill.remainingTime = 0
                return cleanSkill
            }
            backUpSettings()
            return
        }
        if let backupURL, let data = try? Data(contentsOf: backupURL),
           let backup = try? SettingsBackup.decode(data) {
            loadSettings(backup)
            saveSkills()
            return
        }
        if defaults.object(forKey: saveKey) != nil ||
            backupURL.map({ FileManager.default.fileExists(atPath: $0.path) }) == true {
            loadDefaultSkills()
            return
        }

        if let url = resourceBundle.url(forResource: "ArkariumStarter", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let backup = try? SettingsBackup.decode(data) {
            loadSettings(backup)
        } else {
            loadDefaultSkills()
        }
        saveSkills()
    }

    private func loadSettings(_ backup: SettingsBackup) {
        skills = backup.skills
        defaults.set(backup.uiScale, forKey: Self.uiScaleKey)
        defaults.set(backup.voiceVolume, forKey: Self.voiceVolumeKey)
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
        guard !isInputLocked, !isEditingVoiceAlerts else { return }
        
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
            announceCycleStart(for: skills[index])
            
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
        
        let previous = skills[index].remainingTime
        let next = previous - 0.1
        skills[index].remainingTime = next <= 0.000001 ? 0 : next
        let skill = skills[index]

        for message in Self.voiceMessages(for: skill, previous: previous) {
            speak(message)
        }
        
        if skill.remainingTime == 0 {
            if skill.repeatsWhenFinished && skill.cooldown > 0 {
                skills[index].remainingTime = skill.cooldown
                announceCycleStart(for: skills[index])
                return
            }
            
            skills[index].isActive = false
            skills[index].remainingTime = 0
            timers[id]?.invalidate()
            timers.removeValue(forKey: id)
        }
    }

    static func voiceMessages(for skill: Skill, previous: Double? = nil) -> [String] {
        guard skill.voiceAlertsEnabled else { return [] }
        // Ignore floating-point residue so a threshold is crossed only once.
        let epsilon = 0.000001
        return skill.voiceAlerts.sorted { $0.seconds > $1.seconds }.compactMap { alert in
            let threshold = Double(alert.seconds)
            if let previous {
                guard previous > threshold + epsilon, skill.remainingTime <= threshold + epsilon else { return nil }
            } else {
                guard abs(skill.remainingTime - threshold) <= epsilon else { return nil }
            }
            let message = alert.resolvedMessage(name: skill.name)
            return message.isEmpty ? nil : message
        }
    }

    private func announceCycleStart(for skill: Skill) {
        for message in Self.voiceMessages(for: skill) {
            speak(message)
        }
    }

    private func speak(_ message: String) {
        let savedVolume = defaults.object(forKey: Self.voiceVolumeKey) as? Double ?? 1
        let volume = min(1, max(0, savedVolume))
        guard volume > 0, let alertVoice else { return }
        let utterance = AVSpeechUtterance(string: message)
        utterance.voice = alertVoice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        utterance.volume = Float(volume)
        speech.speak(utterance)
    }

    func previewVoiceAlert(_ message: String = "語音音量試聽") {
        guard !message.isEmpty, !speech.isSpeaking else { return }
        speak(message)
    }

    func setVoiceAlerts(_ alerts: [VoiceAlert], for id: UUID) {
        guard let index = skills.firstIndex(where: { $0.id == id }) else { return }
        skills[index].voiceAlerts = alerts
        saveSkills()
    }
    
    func addSkill(name: String, key: String, cooldown: Double, iconData: Data? = nil, note: String = "") {
        var newSkill = Skill(name: name, key: key, cooldown: cooldown)
        newSkill.iconData = iconData
        newSkill.note = Skill.limitedNote(note)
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
        speech.stopSpeaking(at: .immediate)
        for timer in timers.values {
            timer.invalidate()
        }
        timers.removeAll()
        
        for index in skills.indices {
            skills[index].isActive = false
            skills[index].remainingTime = 0
        }
    }

    func restoreSkills(from backup: SettingsBackup) {
        resetAllCooldowns()
        skills = backup.skills
        saveSkills()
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
