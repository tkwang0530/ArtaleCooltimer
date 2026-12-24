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
    static let maxFileBytes = 24 * 1024 * 1024
    static let maxProfiles = 64
    static let maxTimers = 512
    static let maxIconBytes = 128 * 1024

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

    static func readImport(from url: URL) throws -> SettingsBackup {
        let opened = url.startAccessingSecurityScopedResource()
        defer { if opened { url.stopAccessingSecurityScopedResource() } }
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true else { throw BackupError.invalidSettings }
        guard (values.fileSize ?? 0) <= maxFileBytes else { throw BackupError.fileTooLarge }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var data = Data()
        while let chunk = try handle.read(upToCount: min(64 * 1024, maxFileBytes + 1 - data.count)), !chunk.isEmpty {
            data.append(chunk)
            guard data.count <= maxFileBytes else { throw BackupError.fileTooLarge }
        }
        return try decodeImport(data)
    }

    static func decodeImport(_ data: Data) throws -> SettingsBackup {
        guard data.count <= maxFileBytes else { throw BackupError.fileTooLarge }
        let backup = try decode(data)
        try backup.validateTransfer()
        return backup
    }

    func encodedForExport() throws -> Data {
        try validateTransfer()
        let data = try encoded()
        guard data.count <= Self.maxFileBytes else { throw BackupError.fileTooLarge }
        return data
    }

    private func validateTransfer() throws {
        guard profiles.count <= Self.maxProfiles, timerCount <= Self.maxTimers else { throw BackupError.tooManyTimers }
        for profile in profiles {
            for skill in profile.skills {
                if let icon = skill.iconData, !SkillIconImport.isValidBackupIcon(icon, maxBytes: Self.maxIconBytes) {
                    throw BackupError.invalidIcon
                }
            }
        }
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
        case unsupportedVersion, invalidSettings, fileTooLarge, tooManyTimers, invalidIcon

        var errorDescription: String? {
            switch self {
            case .unsupportedVersion: return "不支援這個備份版本。"
            case .invalidSettings: return "備份內含無效的配置、計時器、縮放或音量設定。"
            case .fileTooLarge: return "備份檔案不可超過 24 MB。"
            case .tooManyTimers: return "備份最多可包含 64 套配置和 512 個計時器。"
            case .invalidIcon: return "備份內有無效或超限的圖示（每張最多 128 KB、256 × 256 像素）。"
            }
        }
    }
}
