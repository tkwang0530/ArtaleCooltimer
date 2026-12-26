import Foundation
import Combine
import SwiftUI
import AVFoundation

enum VoiceAlertSpeed: String, CaseIterable, Identifiable {
    case slow, standard, fast

    static let storageKey = "voiceAlertSpeed"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .slow: "慢"
        case .standard: "標準"
        case .fast: "快"
        }
    }

    var multiplier: Float {
        switch self {
        case .slow: 0.85
        case .standard: 1
        case .fast: 1.20
        }
    }

    var systemRate: Float {
        min(AVSpeechUtteranceMaximumSpeechRate,
            max(AVSpeechUtteranceMinimumSpeechRate, AVSpeechUtteranceDefaultSpeechRate * multiplier))
    }
}

class SkillManager: ObservableObject {
    static let voiceVolumeKey = "voiceAlertVolume"
    static let countdownToneKey = "countdownTone"
    static let countdownToneSecondsKey = "countdownToneSeconds"
    static let countdownToneVolumeKey = "countdownToneVolume"
    static let uiScaleKey = "uiScale"
    static let foregroundOnlyKey = "foregroundOnlyShortcuts"
    static let gameBundleKey = "shortcutGameBundleIdentifier"
    static let gameNameKey = "shortcutGameName"
    static let settingsBackupURL = URL.applicationSupportDirectory
        .appendingPathComponent(Bundle.main.bundleIdentifier ?? "Ming.CooldownTimer", isDirectory: true)
        .appendingPathComponent("Profiles.json")

    @Published var skills: [Skill] = []
    @Published private(set) var profiles: [TimerProfile] = []
    @Published private(set) var activeProfileID: UUID?
    @Published var isInputLocked = false
    var needsStarterChoice: Bool { profiles.isEmpty }
    @Published var isEditingVoiceAlerts = false
    private var countdownTicker: Timer?
    private var deadlines: [UUID: TimeInterval] = [:]
    private let now: () -> TimeInterval
    private let defaults: UserDefaults
    private let resourceBundle: Bundle
    private let voicePackDirectory: URL
    private let backupURL: URL?
    private let legacyBackupURL: URL?
    private lazy var speech = AVSpeechSynthesizer()
    private var renderedSpeech: AVAudioPlayer?
    private var voicePreparation: Task<Void, Never>?
    @Published private(set) var isPreparingVoice = false
    @Published private(set) var voicePreparationFailed = false
    @Published private(set) var voicePackInstalled: Bool
    @Published private(set) var voicePackInstallStep: VoicePackInstallStep?
    @Published private(set) var voicePackInstallFailure: VoicePackInstallStep?
    @Published private(set) var isRemovingVoicePack = false
    @Published private(set) var voicePackRemovalFailed = false
    private var tonePlayers: [CountdownTone: AVAudioPlayer] = [:]
    private lazy var alertVoice: AVSpeechSynthesisVoice? = {
        let voices = AVSpeechSynthesisVoice.speechVoices()
        return voices.first { $0.language == "zh-TW" && $0.name == "Meijia" }
            ?? voices.first { $0.language == "zh-TW" && $0.gender == .female }
            ?? voices.first { $0.language == "zh-CN" && $0.gender == .female }
            ?? AVSpeechSynthesisVoice(language: "zh-TW")
    }()
    
    init(defaults: UserDefaults = .standard, resourceBundle: Bundle = .main, backupURL: URL? = nil,
         legacyBackupURL: URL? = nil, voicePackDirectory: URL? = nil,
         now: @escaping () -> TimeInterval = { TimeInterval(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000 }) {
        self.defaults = defaults
        self.now = now
        self.resourceBundle = resourceBundle
        self.backupURL = backupURL
        self.legacyBackupURL = legacyBackupURL
        let root = voicePackDirectory ?? KokoroSpeech.directory
        self.voicePackDirectory = root
        voicePackInstalled = KokoroSpeech.isInstalled(at: root)
        loadSkills()
        prepareVoiceAlerts()
    }
    
    private let legacyKey = "SavedSkills_v1"
    private let saveKey = "SavedProfiles_v2"
    
    func saveSkills() {
        backUpSettings()
        prepareVoiceAlerts()
    }

    func backUpSettings() {
        guard let backup = makeBackup(
            uiScale: defaults.object(forKey: Self.uiScaleKey) as? Double ?? 1,
            voiceVolume: defaults.object(forKey: Self.voiceVolumeKey) as? Double ?? 1
        ) else { return }
        do {
            let data = try backup.encoded()
            defaults.set(data, forKey: saveKey)
            guard let backupURL else { return }
            try FileManager.default.createDirectory(at: backupURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: backupURL, options: .atomic)
        } catch {
            NSLog("Could not back up timer settings: %@", error.localizedDescription)
        }
    }

    func makeBackup(uiScale: Double, voiceVolume: Double) -> SettingsBackup? {
        guard let activeProfileID else { return nil }
        let snapshots = profiles.map { profile in
            profile.id == activeProfileID ? TimerProfile(id: profile.id, name: profile.name, skills: skills) : profile
        }
        return SettingsBackup(
            profiles: snapshots, activeProfileID: activeProfileID, uiScale: uiScale,
            voiceVolume: voiceVolume, countdownToneVolume: countdownToneVolume
        )
    }
    
    func loadSkills() {
        if let data = defaults.data(forKey: saveKey), let backup = try? SettingsBackup.decode(data) {
            loadSettings(backup, restoreGlobals: false)
            return
        }
        if let backupURL, let data = try? Data(contentsOf: backupURL),
           let backup = try? SettingsBackup.decode(data) {
            loadSettings(backup)
            saveSkills()
            return
        }
        if let data = defaults.data(forKey: legacyKey),
           let decoded = try? JSONDecoder().decode([Skill].self, from: data) {
            createProfile(name: "目前配置", initialSkills: decoded.map { skill in
                var cleanSkill = skill
                cleanSkill.isActive = false
                cleanSkill.remainingTime = 0
                return cleanSkill
            })
            return
        }
        if let legacyBackupURL, let data = try? Data(contentsOf: legacyBackupURL),
           let backup = try? SettingsBackup.decode(data) {
            loadSettings(backup)
            saveSkills()
            return
        }
    }

    private func loadSettings(_ backup: SettingsBackup, restoreGlobals: Bool = true) {
        profiles = backup.profiles
        activeProfileID = backup.activeProfileID
        skills = profiles.first { $0.id == activeProfileID }?.skills ?? []
        if restoreGlobals {
            defaults.set(backup.uiScale, forKey: Self.uiScaleKey)
            defaults.set(backup.voiceVolume, forKey: Self.voiceVolumeKey)
            if let volume = backup.countdownToneVolume {
                defaults.set(volume, forKey: Self.countdownToneVolumeKey)
            }
        }
    }

    @discardableResult
    func useStarterProfile() -> Bool {
        guard needsStarterChoice,
              let url = resourceBundle.url(forResource: "ArkariumStarter", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let backup = try? SettingsBackup.decode(data),
              let profile = backup.profiles.first else { return false }
        createProfile(name: "阿卡伊農", initialSkills: profile.skills)
        return true
    }

    func createProfile(name: String, copyCurrent: Bool = false) {
        createProfile(name: name, initialSkills: copyCurrent ? skills.map { $0.duplicated() } : [])
    }

    private func createProfile(name: String, initialSkills: [Skill]) {
        let name = TimerProfile.normalizedName(name)
        guard !name.isEmpty else { return }
        let profile = TimerProfile(name: name, skills: initialSkills)
        profiles.append(profile)
        selectProfile(profile.id)
    }

    func selectProfile(_ id: UUID) {
        guard id != activeProfileID, let incoming = profiles.first(where: { $0.id == id }) else { return }
        if let index = profiles.firstIndex(where: { $0.id == activeProfileID }) {
            resetAllCooldowns()
            profiles[index].skills = skills
        }
        activeProfileID = id
        skills = incoming.skills
        saveSkills()
    }

    func renameProfile(_ id: UUID, to name: String) {
        let name = TimerProfile.normalizedName(name)
        guard !name.isEmpty, let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles[index].name = name
        saveSkills()
    }

    func moveProfile(_ source: UUID, to target: UUID) -> Bool {
        guard source != target,
              let from = profiles.firstIndex(where: { $0.id == source }),
              let to = profiles.firstIndex(where: { $0.id == target }) else { return false }
        profiles.move(fromOffsets: IndexSet(integer: from), toOffset: to + (from < to ? 1 : 0))
        saveSkills()
        return true
    }

    func deleteProfile(_ id: UUID) {
        guard profiles.count > 1, let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        if activeProfileID == id {
            selectProfile(profiles[index == 0 ? 1 : index - 1].id)
        }
        profiles.removeAll { $0.id == id }
        saveSkills()
    }
    
    static func allowsShortcut(foregroundOnly: Bool, gameBundle: String, foregroundBundle: String?) -> Bool {
        !foregroundOnly || (!gameBundle.isEmpty && gameBundle == foregroundBundle)
    }

    func triggerSkill(withKey key: String, foregroundBundle: String? = nil, pressedAt: TimeInterval? = nil) {
        guard !isInputLocked, !isEditingVoiceAlerts,
              Self.allowsShortcut(foregroundOnly: defaults.bool(forKey: Self.foregroundOnlyKey),
                                  gameBundle: defaults.string(forKey: Self.gameBundleKey) ?? "",
                                  foregroundBundle: foregroundBundle) else { return }
        
        let targets = shortcutTargetIndices(for: key)
        guard !targets.isEmpty else { return }
        let receivedAt = now()
        let startedAt = min(pressedAt ?? receivedAt, receivedAt)
        for index in targets {
            startCountdown(at: index, startedAt: startedAt, announceStart: receivedAt - startedAt <= 1)
        }
        if receivedAt - startedAt >= 0.1 { updateCountdowns() }
    }

    func shortcutTargets(for key: String) -> [Skill] {
        shortcutTargetIndices(for: key).map { skills[$0] }
    }

    private func shortcutTargetIndices(for key: String) -> [Int] {
        let requestedKey = canonicalKey(key)
        guard !requestedKey.isEmpty else { return [] }
        return skills.indices.filter { skills[$0].isEnabled && canonicalKey(skills[$0].key) == requestedKey }
    }

    func testCountdown(id: UUID) {
        guard let index = skills.firstIndex(where: { $0.id == id && !$0.isAwaitingShortcut }) else { return }
        startCountdown(at: index)
    }

    func startWithoutShortcut(id: UUID) {
        guard let index = skills.firstIndex(where: { $0.id == id && $0.key.isEmpty }) else { return }
        startCountdown(at: index)
    }

    private func startCountdown(at index: Int, startedAt: TimeInterval? = nil, announceStart: Bool = true) {
        guard skills[index].isEnabled else { return }
        let id = skills[index].id
        deadlines[id] = (startedAt ?? now()) + skills[index].cooldown
        skills[index].isAwaitingShortcut = false
        skills[index].isActive = true
        skills[index].remainingTime = skills[index].cooldown
        if announceStart { announceCycleStart(for: skills[index]) }
        guard countdownTicker == nil else { return }
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }
            self.updateCountdowns()
        }
        countdownTicker = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func stopCountdown(id: UUID) {
        deadlines.removeValue(forKey: id)
        stopTickerIfIdle()
    }

    private func stopTickerIfIdle() {
        guard deadlines.isEmpty else { return }
        countdownTicker?.invalidate()
        countdownTicker = nil
    }

    func setTimerEnabled(_ enabled: Bool, id: UUID) {
        guard let index = skills.firstIndex(where: { $0.id == id }), skills[index].isEnabled != enabled else { return }
        var skill = skills[index]
        skill.isEnabled = enabled
        if !enabled {
            stopCountdown(id: id)
            skill.isActive = false
            skill.remainingTime = 0
            skill.isAwaitingShortcut = false
        }
        skills[index] = skill
        saveSkills()
    }
    
    private func updateCountdowns() {
        let time = now()
        var updated = skills
        var alerts: [(Skill, Double?)] = []
        var changed = false
        for index in updated.indices {
            let id = updated[index].id
            guard let deadline = deadlines[id] else { continue }
            var skill = updated[index]
            let previous = skill.remainingTime
            let remaining = max(0, deadline - time)
            guard remaining != previous || remaining == 0 else { continue }
            skill.remainingTime = remaining
            if remaining == 0, skill.repeatsWhenFinished, skill.cooldown > 0 {
                let overdue = time - deadline
                // Keep the original cadence rather than starting a new cycle at the late callback.
                let next = skill.cooldown - overdue.truncatingRemainder(dividingBy: skill.cooldown)
                deadlines[id] = time + next
                if overdue <= 1 { alerts.append((skill, min(previous, 1))) }
                skill.remainingTime = next
                alerts.append((skill, next == skill.cooldown ? nil : min(next + 1, skill.cooldown + 0.00001)))
            } else {
                alerts.append((skill, min(previous, remaining + 1)))
                if remaining == 0 {
                    skill.isActive = false
                    skill.isAwaitingShortcut = skill.expirationReminderEnabled
                    deadlines.removeValue(forKey: id)
                }
            }
            updated[index] = skill
            changed = true
        }
        if changed { skills = updated }
        stopTickerIfIdle()
        for (skill, previous) in alerts where skill.voiceAlertsEnabled {
            announceCountdownProgress(for: skill, previous: previous)
        }
    }

    private func announceCountdownProgress(for skill: Skill, previous: Double?) {
        for message in Self.voiceMessages(for: skill, previous: previous) {
            speak(message)
        }
        playCountdownTone(for: skill, previous: previous)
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
        playCountdownTone(for: skill, previous: nil)
    }

    private var selectedVoice: AlertVoice {
        defaults.string(forKey: AlertVoice.storageKey).flatMap(AlertVoice.init(rawValue:)) ?? .xiaoxiao
    }

    private var voiceSpeed: VoiceAlertSpeed {
        defaults.string(forKey: VoiceAlertSpeed.storageKey)
            .flatMap(VoiceAlertSpeed.init(rawValue:)) ?? .standard
    }

    static let voicePreview = "魅惑十秒，白蛇五秒，黑雷出現。"

    func installVoicePack() {
        guard voicePackInstallStep == nil, !voicePackInstalled, !isRemovingVoicePack else { return }
        voicePackInstallFailure = nil
        voicePackRemovalFailed = false
        voicePackInstallStep = .tools
        Task { @MainActor in
            do {
                try await VoicePackInstaller.install(at: voicePackDirectory,
                    worker: resourceBundle.url(forResource: "kokoro-worker", withExtension: "txt")) { [weak self] step in
                    self?.voicePackInstallStep = step
                }
                voicePackInstalled = KokoroSpeech.isInstalled(at: voicePackDirectory)
                prepareVoiceAlerts()
            } catch {
                voicePackInstallFailure = voicePackInstallStep
            }
            voicePackInstallStep = nil
        }
    }

    func removeVoicePack() {
        guard voicePackInstallStep == nil, !isRemovingVoicePack, voicePackInstalled || voicePackRemovalFailed else { return }
        isRemovingVoicePack = true
        voicePackRemovalFailed = false
        voicePreparation?.cancel()
        isPreparingVoice = false
        voicePreparationFailed = false
        Task { @MainActor in
            do { try await KokoroSpeech.removePack(at: voicePackDirectory) }
            catch { voicePackRemovalFailed = true }
            voicePackInstalled = KokoroSpeech.isInstalled(at: voicePackDirectory)
            isRemovingVoicePack = false
        }
    }

    func offlineVoiceStatus(for message: String) -> String? {
        guard selectedVoice != .system, !voicePackInstalled, !message.isEmpty else { return nil }
        return cachedVoicePlayer(for: message) != nil
            ? "使用已合成的 Kokoro 語音"
            : "未合成，將使用 macOS 女聲"
    }

    private func cachedVoicePlayer(for message: String) -> AVAudioPlayer? {
        guard selectedVoice != .system else { return nil }
        return try? AVAudioPlayer(contentsOf: KokoroSpeech.clip(for: message, voice: selectedVoice, speed: voiceSpeed,
                                                               at: voicePackDirectory))
    }

    func prepareVoiceAlerts(extra: String? = nil, playWhenReady: Bool = false) {
        voicePreparation?.cancel()
        let voice = selectedVoice
        let speed = voiceSpeed
        voicePreparationFailed = false
        guard voice != .system, voicePackInstalled, !isRemovingVoicePack else {
            isPreparingVoice = false
            return
        }
        isPreparingVoice = true
        let messages = [extra, Self.voicePreview].compactMap { $0 } + skills.filter {
            $0.isEnabled && $0.voiceAlertsEnabled
        }.flatMap { skill in skill.voiceAlerts.map { $0.resolvedMessage(name: skill.name) } }
        let directory = voicePackDirectory
        let worker = resourceBundle.url(forResource: "kokoro-worker", withExtension: "txt")
        voicePreparation = Task { @MainActor [weak self] in
            do { try await Task.sleep(nanoseconds: 300_000_000) } catch { return }
            let result = await KokoroSpeech.render(messages, voice: voice, speed: speed, at: directory, worker: worker)
            guard !Task.isCancelled, let self else { return }
            self.isPreparingVoice = false
            self.voicePreparationFailed = !result
            if result, playWhenReady, let extra, self.selectedVoice == voice, self.voiceSpeed == speed {
                self.speak(extra)
            }
        }
    }

    private func speak(_ message: String) {
        let savedVolume = defaults.object(forKey: Self.voiceVolumeKey) as? Double ?? 1
        let volume = min(1, max(0, savedVolume))
        guard volume > 0 else { return }
        let speed = voiceSpeed
        if !speech.isSpeaking, renderedSpeech?.isPlaying != true,
           let player = cachedVoicePlayer(for: message) {
            player.volume = Float(volume)
            if player.play() {
                renderedSpeech = player
                return
            }
        }
        guard let alertVoice else { return }
        let utterance = AVSpeechUtterance(string: message)
        utterance.voice = alertVoice
        utterance.rate = speed.systemRate
        utterance.volume = Float(volume)
        speech.speak(utterance)
    }

    private func playCountdownTone(for skill: Skill, previous: Double?) {
        let seconds = defaults.object(forKey: Self.countdownToneSecondsKey) as? Int ?? CountdownTone.defaultSeconds
        guard skill.voiceAlertsEnabled,
              CountdownTone.shouldPlay(seconds: seconds, remaining: skill.remainingTime, previous: previous) else { return }
        let tone = defaults.string(forKey: Self.countdownToneKey).flatMap(CountdownTone.init(rawValue:)) ?? .soft
        previewCountdownTone(tone)
    }

    private var countdownToneVolume: Double {
        defaults.object(forKey: Self.countdownToneVolumeKey) as? Double ?? CountdownTone.defaultVolume
    }

    func previewCountdownTone(_ tone: CountdownTone) {
        let volume = countdownToneVolume
        guard volume > 0, !tonePlayers.values.contains(where: { $0.isPlaying }) else { return }
        guard let player = tonePlayers[tone] ?? (try? AVAudioPlayer(data: tone.wav(), fileTypeHint: AVFileType.wav.rawValue)) else { return }
        tonePlayers[tone] = player
        player.currentTime = 0
        player.volume = CountdownTone.playbackVolume(toneLevel: volume)
        player.play()
    }

    func previewVoiceAlert(_ message: String = SkillManager.voicePreview) {
        guard !message.isEmpty, !speech.isSpeaking, renderedSpeech?.isPlaying != true else { return }
        if selectedVoice != .system, voicePackInstalled, !isRemovingVoicePack, message.count <= 300,
           cachedVoicePlayer(for: message) == nil {
            prepareVoiceAlerts(extra: message, playWhenReady: true)
            return
        }
        speak(message)
    }

    func setVoiceAlerts(_ alerts: [VoiceAlert], for id: UUID) {
        guard alerts.count == VoiceAlert.defaults.count, alerts.allSatisfy({ $0.seconds >= 0 }),
              let index = skills.firstIndex(where: { $0.id == id }) else { return }
        skills[index].voiceAlerts = alerts
        saveSkills()
    }
    
    func addSkill(_ skill: Skill) {
        guard activeProfileID != nil else { return }
        skills.append(skill)
        saveSkills()
    }

    func setIcon(_ data: Data?, for id: UUID) {
        guard let index = skills.firstIndex(where: { $0.id == id }) else { return }
        skills[index].iconData = data
        saveSkills()
    }
    
    func removeSkill(at index: Int) {
        let skill = skills[index]
        stopCountdown(id: skill.id)
        skills.remove(at: index)
        saveSkills()
    }
    
    func resetAllCooldowns() {
        speech.stopSpeaking(at: .immediate)
        tonePlayers.values.forEach { $0.stop() }
        deadlines.removeAll()
        stopTickerIfIdle()
        
        for index in skills.indices {
            skills[index].isActive = false
            skills[index].remainingTime = 0
            skills[index].isAwaitingShortcut = false
        }
    }

    func restoreSkills(from backup: SettingsBackup) {
        resetAllCooldowns()
        loadSettings(backup)
        saveSkills()
    }
    
    func move(from source: IndexSet, to destination: Int) {
        skills.move(fromOffsets: source, toOffset: destination)
        saveSkills()
    }

    func moveTimer(_ source: UUID, to target: UUID) -> Bool {
        guard source != target,
              let from = skills.firstIndex(where: { $0.id == source }),
              let to = skills.firstIndex(where: { $0.id == target }) else { return false }
        move(from: IndexSet(integer: from), to: to + (from < to ? 1 : 0))
        return true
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
