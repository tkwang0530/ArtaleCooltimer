import CryptoKit
import Foundation

enum AlertVoice: String, CaseIterable, Identifiable {
    case xiaoxiao = "zf_xiaoxiao"
    case xiaoyi = "zf_xiaoyi"
    case yunxi = "zm_yunxi"
    case system

    static let storageKey = "alertVoice"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .xiaoxiao: "Xiaoxiao（女聲）"
        case .xiaoyi: "Xiaoyi（女聲）"
        case .yunxi: "Yunxi（男聲）"
        case .system: "macOS 內建女聲"
        }
    }
}

private struct KokoroClip: Encodable, Sendable {
    let text: String
    let path: String
}

struct KokoroSpeech {
    static let directory = URL.applicationSupportDirectory.appendingPathComponent("ArtaleCoolTimerVoice", isDirectory: true)
    private static let python = directory.appendingPathComponent("runtime/bin/python3")
    private static let workerQueue = DispatchQueue(label: "Artale.Kokoro", qos: .utility)
    private static var cache: URL { directory.appendingPathComponent("clips-v1", isDirectory: true) }

    static var isInstalled: Bool {
        FileManager.default.isExecutableFile(atPath: python.path) &&
        FileManager.default.fileExists(atPath: directory.appendingPathComponent("ready").path)
    }

    static func clip(for text: String, voice: AlertVoice, speed: VoiceAlertSpeed) -> URL {
        let key = Data("\(voice.rawValue)\u{0}\(speed.rawValue)\u{0}\(text)".utf8)
        let name = SHA256.hash(data: key).map { String(format: "%02x", $0) }.joined()
        return cache.appendingPathComponent(name).appendingPathExtension("wav")
    }

    static func render(_ texts: [String], voice: AlertVoice, speed: VoiceAlertSpeed) async -> Bool {
        guard voice != .system, isInstalled, let worker = Bundle.main.url(forResource: "kokoro-worker", withExtension: "txt") else {
            return false
        }
        var seen = Set<String>()
        let jobs = texts.compactMap { text -> KokoroClip? in
            guard !text.isEmpty, text.count <= 300, seen.insert(text).inserted else { return nil }
            let path = clip(for: text, voice: voice, speed: speed).path
            return FileManager.default.fileExists(atPath: path) ? nil : KokoroClip(text: text, path: path)
        }
        guard !jobs.isEmpty else { return true }
        let arguments = [worker.path, voice.rawValue, String(speed.multiplier)]
        let executable = python
        let cacheDirectory = cache
        let root = directory
        let modelCache = root.appendingPathComponent("models").path
        let render: @Sendable () -> Bool = {
            do {
                try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
                let missing = jobs.filter { !FileManager.default.fileExists(atPath: $0.path) }
                guard !missing.isEmpty else { return true }
                let input = root.appendingPathComponent(UUID().uuidString + ".json")
                try JSONEncoder().encode(missing).write(to: input, options: .atomic)
                defer { try? FileManager.default.removeItem(at: input) }
                let process = Process()
                process.executableURL = executable
                process.arguments = arguments + [input.path]
                process.environment = ProcessInfo.processInfo.environment.merging([
                    "HF_HOME": modelCache,
                    "HF_HUB_OFFLINE": "1",
                    "TRANSFORMERS_OFFLINE": "1"
                ]) { _, new in new }
                process.standardOutput = FileHandle.nullDevice
                process.standardError = FileHandle.nullDevice
                try process.run()
                process.waitUntilExit()
                return process.terminationStatus == 0 &&
                    missing.allSatisfy { FileManager.default.fileExists(atPath: $0.path) }
            } catch {
                return false
            }
        }
        return await withCheckedContinuation { result in
            workerQueue.async { result.resume(returning: render()) }
        }
    }
}
