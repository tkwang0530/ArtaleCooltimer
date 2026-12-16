import Foundation

struct Skill: Identifiable, Codable {
    static let noteLimit = 4

    let id: UUID
    var name: String
    var key: String
    var cooldown: Double
    var remainingTime: Double
    var isActive: Bool
    var isVisible: Bool = true
    var repeatsWhenFinished: Bool = false
    var iconData: Data?
    var voiceAlertsEnabled = false
    var note = ""

    var displayNote: String {
        Self.limitedNote(note).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func limitedNote(_ text: String) -> String {
        String(text.prefix(noteLimit))
    }
    
    init(name: String, key: String, cooldown: Double, isVisible: Bool = true, repeatsWhenFinished: Bool = false) {
        self.id = UUID()
        self.name = name
        self.key = key
        self.cooldown = cooldown
        self.remainingTime = 0
        self.isActive = false
        self.isVisible = isVisible
        self.repeatsWhenFinished = repeatsWhenFinished
    }

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case key
        case cooldown
        case remainingTime
        case isActive
        case isVisible
        case repeatsWhenFinished
        case iconData
        case voiceAlertsEnabled
        case note
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        key = try container.decode(String.self, forKey: .key)
        cooldown = try container.decode(Double.self, forKey: .cooldown)
        remainingTime = try container.decodeIfPresent(Double.self, forKey: .remainingTime) ?? 0
        isActive = try container.decodeIfPresent(Bool.self, forKey: .isActive) ?? false
        isVisible = try container.decodeIfPresent(Bool.self, forKey: .isVisible) ?? true
        repeatsWhenFinished = try container.decodeIfPresent(Bool.self, forKey: .repeatsWhenFinished) ?? false
        iconData = try container.decodeIfPresent(Data.self, forKey: .iconData)
        voiceAlertsEnabled = try container.decodeIfPresent(Bool.self, forKey: .voiceAlertsEnabled) ?? false
        note = Self.limitedNote(try container.decodeIfPresent(String.self, forKey: .note) ?? "")
    }
}
