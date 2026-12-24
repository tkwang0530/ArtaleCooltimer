import Foundation

@main
struct VoicePackRemovalCheck {
    @MainActor
    static func main() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = UUID().uuidString
        let preferences = UserDefaults(suiteName: suite)!
        defer {
            try? FileManager.default.removeItem(at: root)
            preferences.removePersistentDomain(forName: suite)
        }
        let text = "Black lightning in five seconds"
        let clip = KokoroSpeech.clip(for: text, voice: .xiaoxiao, speed: .standard, at: root)
        let python = root.appendingPathComponent("runtime/bin/python3")
        for url in [clip, python] {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        let wav = Data(base64Encoded: "UklGRigAAABXQVZFZm10IBAAAAABAAEAwF0AAIC7AAACABAAZGF0YQQAAAAAAAAA")!
        try wav.write(to: clip)
        try Data().write(to: python)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: python.path)
        for entry in ["ready", "models", "python", "installer-cache", "installation.log", "unrelated"] {
            try Data().write(to: root.appendingPathComponent(entry))
        }
        let manager = SkillManager(defaults: preferences, voicePackDirectory: root)
        precondition(manager.voicePackInstalled)
        manager.removeVoicePack()
        for _ in 0..<100 where manager.isRemovingVoicePack {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        precondition(!manager.isRemovingVoicePack && !manager.voicePackInstalled && !manager.voicePackRemovalFailed)
        let remaining = try Set(FileManager.default.contentsOfDirectory(atPath: root.path))
        precondition(remaining == ["clips-v1", "unrelated"])
        let retained = try Data(contentsOf: clip)
        precondition(retained == wav)
        precondition(manager.offlineVoiceStatus(for: text) == "使用已合成的 Kokoro 語音")
        precondition(manager.offlineVoiceStatus(for: text + "!") == "未合成，將使用 macOS 女聲")
        let reopened = SkillManager(defaults: preferences, voicePackDirectory: root)
        precondition(!reopened.voicePackInstalled)
        precondition(reopened.offlineVoiceStatus(for: text) == "使用已合成的 Kokoro 語音")
        preferences.set(VoiceAlertSpeed.fast.rawValue, forKey: VoiceAlertSpeed.storageKey)
        precondition(manager.offlineVoiceStatus(for: text) == "未合成，將使用 macOS 女聲")
        preferences.set(VoiceAlertSpeed.standard.rawValue, forKey: VoiceAlertSpeed.storageKey)
        preferences.set(AlertVoice.xiaoyi.rawValue, forKey: AlertVoice.storageKey)
        precondition(manager.offlineVoiceStatus(for: text) == "未合成，將使用 macOS 女聲")
        preferences.set(AlertVoice.system.rawValue, forKey: AlertVoice.storageKey)
        precondition(manager.offlineVoiceStatus(for: text) == nil)
        preferences.set(AlertVoice.xiaoxiao.rawValue, forKey: AlertVoice.storageKey)
        try Data([0, 1, 2]).write(to: clip)
        precondition(manager.offlineVoiceStatus(for: text) == "未合成，將使用 macOS 女聲")
        print("PASS: pack-only removal, cached WAV preserved, exact cache matching and fallback labels")
    }
}
