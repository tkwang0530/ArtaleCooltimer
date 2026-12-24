import Foundation

struct VoiceAlert: Codable, Equatable {
    static let nameToken = "{名稱}"
    static let defaults = [
        VoiceAlert(seconds: 12, message: "{名稱}10秒，{名稱}10秒"),
        VoiceAlert(seconds: 7, message: "{名稱}5秒"),
        VoiceAlert(seconds: 2, message: "{名稱}出現"),
    ]

    var seconds: Int
    var message: String

    func resolvedMessage(name: String) -> String {
        message.replacingOccurrences(of: Self.nameToken, with: name)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct Skill: Identifiable, Codable {
    static let noteLimit = 4

    let id: UUID
    var name: String
    var key: String
    var cooldown: Double
    var remainingTime: Double
    var isActive: Bool
    var isVisible: Bool = true
    var isEnabled: Bool {
        get { isVisible }
        set { isVisible = newValue }
    }
    private(set) var repeatsWhenFinished = false
    private(set) var expirationReminderEnabled = false
    var isAwaitingShortcut = false
    var iconData: Data?
    var voiceAlertsEnabled = false
    var voiceAlerts = VoiceAlert.defaults
    var note = ""

    enum EndMode: CaseIterable {
        case ready, reminder, repeatCountdown
    }

    var endMode: EndMode {
        get {
            if expirationReminderEnabled { return .reminder }
            return repeatsWhenFinished ? .repeatCountdown : .ready
        }
        set {
            repeatsWhenFinished = newValue == .repeatCountdown
            expirationReminderEnabled = newValue == .reminder
            if !expirationReminderEnabled { isAwaitingShortcut = false }
        }
    }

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
        case expirationReminderEnabled
        case iconData
        case voiceAlertsEnabled
        case voiceAlerts
        case note
    }

    func duplicated() -> Skill {
        var copy = Skill(name: name, key: key, cooldown: cooldown, isVisible: isVisible, repeatsWhenFinished: repeatsWhenFinished)
        copy.iconData = iconData
        copy.note = note
        copy.voiceAlertsEnabled = voiceAlertsEnabled
        copy.voiceAlerts = voiceAlerts
        copy.endMode = endMode
        return copy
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
        expirationReminderEnabled = try container.decodeIfPresent(Bool.self, forKey: .expirationReminderEnabled) ?? false
        if repeatsWhenFinished && expirationReminderEnabled {
            expirationReminderEnabled = false
        }
        iconData = try container.decodeIfPresent(Data.self, forKey: .iconData)
        voiceAlertsEnabled = try container.decodeIfPresent(Bool.self, forKey: .voiceAlertsEnabled) ?? false
        if let alerts = try? container.decode([VoiceAlert].self, forKey: .voiceAlerts),
           alerts.count == VoiceAlert.defaults.count, alerts.allSatisfy({ $0.seconds >= 0 }) {
            voiceAlerts = alerts
        }
        note = Self.limitedNote(try container.decodeIfPresent(String.self, forKey: .note) ?? "")
    }
}
