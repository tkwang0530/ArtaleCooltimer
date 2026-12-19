import Foundation

struct SettingsBackup: Codable {
    private static let version = 1
    static let scaleRange = 0.5...1.5
    static let volumeRange = 0.0...1.0

    private let formatVersion: Int
    private(set) var skills: [Skill]
    let uiScale: Double
    let voiceVolume: Double

    init(skills: [Skill], uiScale: Double, voiceVolume: Double) {
        formatVersion = Self.version
        self.skills = Self.resettingCountdowns(skills)
        self.uiScale = uiScale
        self.voiceVolume = voiceVolume
    }

    func encoded() throws -> Data {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    static func decode(_ data: Data) throws -> SettingsBackup {
        var backup = try JSONDecoder().decode(Self.self, from: data)
        try backup.validate()
        backup.skills = resettingCountdowns(backup.skills)
        return backup
    }

    private func validate() throws {
        guard formatVersion == Self.version else { throw BackupError.unsupportedVersion }
        guard Self.scaleRange.contains(uiScale), Self.volumeRange.contains(voiceVolume),
              Set(skills.map(\.id)).count == skills.count,
              skills.allSatisfy({ $0.cooldown.isFinite && $0.cooldown >= 0 }) else {
            throw BackupError.invalidSettings
        }
    }

    private static func resettingCountdowns(_ skills: [Skill]) -> [Skill] {
        skills.map {
            var skill = $0
            skill.remainingTime = 0
            skill.isActive = false
            return skill
        }
    }

    private enum BackupError: LocalizedError {
        case unsupportedVersion, invalidSettings

        var errorDescription: String? {
            switch self {
            case .unsupportedVersion: return "不支援這個備份版本。"
            case .invalidSettings: return "備份內含無效的秒數、縮放、音量或重複的計時器 ID。"
            }
        }
    }
}
