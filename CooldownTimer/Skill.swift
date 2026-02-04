import Foundation

struct Skill: Identifiable, Codable {
    let id: UUID
    var name: String
    var key: String
    var cooldown: Double
    var remainingTime: Double
    var isActive: Bool
    var isVisible: Bool = true
    
    init(name: String, key: String, cooldown: Double, isVisible: Bool = true) {
        self.id = UUID()
        self.name = name
        self.key = key
        self.cooldown = cooldown
        self.remainingTime = 0
        self.isActive = false
        self.isVisible = isVisible
    }
}
