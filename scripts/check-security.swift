import AppKit

@main
struct SecurityChecks {
    static func main() throws {
        for mask in 0..<32 {
            let allowed = KeyMonitor.shouldListen(enabled: mask & 1 != 0, locked: mask & 2 != 0,
                foregroundAllowed: mask & 4 != 0, busy: mask & 8 != 0, hasShortcuts: mask & 16 != 0)
            precondition(allowed == (mask == 21))
        }

        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let backupURL = root.appendingPathComponent("backup.json")
        let sample = URL(fileURLWithPath: "CooldownTimer/ArkariumStarter.json")
        let original = try SettingsBackup.readImport(from: sample)
        precondition(original.timerCount > 0)
        try original.encodedForExport().write(to: backupURL)
        let roundTrip = try SettingsBackup.readImport(from: backupURL)
        precondition(roundTrip.timerCount == original.timerCount)
        precondition(roundTrip.profiles.flatMap(\.skills).map(\.iconData) ==
                     original.profiles.flatMap(\.skills).map(\.iconData))
        for path in CommandLine.arguments.dropFirst() {
            let shared = try SettingsBackup.readImport(from: URL(fileURLWithPath: path))
            precondition(shared.timerCount > 0)
        }

        let handle = try FileHandle(forWritingTo: backupURL)
        try handle.truncate(atOffset: UInt64(SettingsBackup.maxFileBytes + 1))
        try handle.close()
        try rejects { try SettingsBackup.readImport(from: backupURL) }
        try rejects { try SettingsBackup.readImport(from: root) }

        var profiles = original.profiles
        profiles[0].skills[0].iconData = Data([1, 2, 3])
        try rejects { try SettingsBackup.decodeImport(makeBackup(profiles).encoded()) }
        profiles[0].skills[0].iconData = Data(repeating: 0, count: SettingsBackup.maxIconBytes + 1)
        try rejects { try SettingsBackup.decodeImport(makeBackup(profiles).encoded()) }
        profiles[0].skills[0].iconData = try Data(contentsOf: URL(fileURLWithPath:
            "CooldownTimer/Assets.xcassets/AppIcon.appiconset/icon_512x512.png"))
        precondition(profiles[0].skills[0].iconData!.count <= SettingsBackup.maxIconBytes)
        try rejects { try SettingsBackup.decodeImport(makeBackup(profiles).encoded()) }
        profiles[0].skills = (0...SettingsBackup.maxTimers).map { _ in Skill(name: "Test", key: "K", cooldown: 5) }
        try rejects { try SettingsBackup.decodeImport(makeBackup(profiles).encoded()) }
        profiles = (0...SettingsBackup.maxProfiles).map { _ in TimerProfile(name: "Test", skills: []) }
        try rejects { try SettingsBackup.decodeImport(makeBackup(profiles).encoded()) }
        print("PASS: keyboard policy, starter backup round trip, and import limits")
    }

    static func makeBackup(_ profiles: [TimerProfile]) -> SettingsBackup {
        SettingsBackup(profiles: profiles, activeProfileID: profiles[0].id, uiScale: 1, voiceVolume: 1)
    }

    static func rejects(_ operation: () throws -> SettingsBackup) throws {
        do { _ = try operation() }
        catch { return }
        preconditionFailure("Expected import to be rejected")
    }
}
