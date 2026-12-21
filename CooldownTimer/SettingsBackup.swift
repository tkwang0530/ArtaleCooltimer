import Foundation

struct TimerProfile: Identifiable, Codable {
    var id = UUID()
    var name: String
    var skills: [Skill]

    static func normalizedName(_ name: String) -> String {
        String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
    }
}

struct SettingsBackup: Codable {
    private static let version = 2
    static let scaleRange = 0.5...1.5
    static let volumeRange = 0.0...1.0

    private let formatVersion: Int
    private(set) var profiles: [TimerProfile]
    let activeProfileID: UUID
    let uiScale: Double
    let voiceVolume: Double
    let countdownToneVolume: Double?

    var timerCount: Int { profiles.reduce(0) { $0 + $1.skills.count } }
    var isLegacy: Bool { formatVersion == 1 }

    init(profiles: [TimerProfile], activeProfileID: UUID, uiScale: Double, voiceVolume: Double, countdownToneVolume: Double? = nil) {
        formatVersion = Self.version
        self.profiles = Self.resettingCountdowns(profiles)
        self.activeProfileID = activeProfileID
        self.uiScale = uiScale
        self.voiceVolume = voiceVolume
        self.countdownToneVolume = countdownToneVolume
    }

    private enum CodingKeys: String, CodingKey {
        case formatVersion, profiles, activeProfileID, uiScale, voiceVolume, countdownToneVolume, skills
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        uiScale = try container.decode(Double.self, forKey: .uiScale)
        voiceVolume = try container.decode(Double.self, forKey: .voiceVolume)
        countdownToneVolume = try container.decodeIfPresent(Double.self, forKey: .countdownToneVolume)
        formatVersion = try container.decode(Int.self, forKey: .formatVersion)
        switch formatVersion {
        case 1:
            let profile = TimerProfile(name: "匯入配置", skills: try container.decode([Skill].self, forKey: .skills))
            profiles = [profile]
            activeProfileID = profile.id
        case Self.version:
            profiles = try container.decode([TimerProfile].self, forKey: .profiles)
            activeProfileID = try container.decode(UUID.self, forKey: .activeProfileID)
        default:
            throw BackupError.unsupportedVersion
        }
        try validate()
        profiles = Self.resettingCountdowns(profiles)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(Self.version, forKey: .formatVersion)
        try container.encode(profiles, forKey: .profiles)
        try container.encode(activeProfileID, forKey: .activeProfileID)
        try container.encode(uiScale, forKey: .uiScale)
        try container.encode(voiceVolume, forKey: .voiceVolume)
        try container.encodeIfPresent(countdownToneVolume, forKey: .countdownToneVolume)
    }

    func encoded() throws -> Data {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    static func decode(_ data: Data) throws -> SettingsBackup {
        try JSONDecoder().decode(Self.self, from: data)
    }

    private func validate() throws {
        guard Self.scaleRange.contains(uiScale), Self.volumeRange.contains(voiceVolume),
              countdownToneVolume.map(Self.volumeRange.contains) ?? true,
              Set(profiles.map(\.id)).count == profiles.count,
              profiles.contains(where: { $0.id == activeProfileID }),
              profiles.allSatisfy({ profile in
                  !profile.name.isEmpty && profile.name == TimerProfile.normalizedName(profile.name) &&
                  Set(profile.skills.map(\.id)).count == profile.skills.count &&
                  profile.skills.allSatisfy { $0.cooldown.isFinite && $0.cooldown >= 0 }
              }) else {
            throw BackupError.invalidSettings
        }
    }

    private static func resettingCountdowns(_ profiles: [TimerProfile]) -> [TimerProfile] {
        profiles.map { profile in
            var copy = profile
            for index in copy.skills.indices {
                copy.skills[index].remainingTime = 0
                copy.skills[index].isActive = false
                copy.skills[index].isAwaitingShortcut = false
            }
            return copy
        }
    }

    private enum BackupError: LocalizedError {
        case unsupportedVersion, invalidSettings

        var errorDescription: String? {
            switch self {
            case .unsupportedVersion: return "不支援這個備份版本。"
            case .invalidSettings: return "備份內含無效的配置、計時器、縮放或音量設定。"
            }
        }
    }
}
