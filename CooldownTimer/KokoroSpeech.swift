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
    private static let workerQueue = DispatchQueue(label: "Artale.Kokoro", qos: .utility)
    private static var cache: URL { directory.appendingPathComponent("clips-v1", isDirectory: true) }
    private static let packEntries = ["ready", "runtime", "python", "models", "installer-cache", "installation.log"]

    static func isInstalled(at root: URL) -> Bool {
        FileManager.default.isExecutableFile(atPath: root.appendingPathComponent("runtime/bin/python3").path) &&
        FileManager.default.fileExists(atPath: root.appendingPathComponent("ready").path)
    }

    static var hasCachedClips: Bool {
        (try? FileManager.default.contentsOfDirectory(at: cache, includingPropertiesForKeys: nil))?
            .contains { $0.pathExtension == "wav" } ?? false
    }

    static func removePack(at root: URL) async throws {
        let entries = packEntries
        try await withCheckedThrowingContinuation { (result: CheckedContinuation<Void, Error>) in
            workerQueue.async {
                do {
                    for entry in entries {
                        let url = root.appendingPathComponent(entry)
                        if FileManager.default.fileExists(atPath: url.path) {
                            try FileManager.default.removeItem(at: url)
                        }
                    }
                    result.resume()
                } catch {
                    result.resume(throwing: error)
                }
            }
        }
    }

    static func clip(for text: String, voice: AlertVoice, speed: VoiceAlertSpeed, at root: URL) -> URL {
        let key = Data("\(voice.rawValue)\u{0}\(speed.rawValue)\u{0}\(text)".utf8)
        let name = SHA256.hash(data: key).map { String(format: "%02x", $0) }.joined()
        return root.appendingPathComponent("clips-v1", isDirectory: true)
            .appendingPathComponent(name).appendingPathExtension("wav")
    }

    static func render(_ texts: [String], voice: AlertVoice, speed: VoiceAlertSpeed, at root: URL, worker: URL?) async -> Bool {
        guard voice != .system, isInstalled(at: root), let worker else {
            return false
        }
        var seen = Set<String>()
        let jobs = texts.compactMap { text -> KokoroClip? in
            guard !text.isEmpty, text.count <= 300, seen.insert(text).inserted else { return nil }
            let path = clip(for: text, voice: voice, speed: speed, at: root).path
            return FileManager.default.fileExists(atPath: path) ? nil : KokoroClip(text: text, path: path)
        }
        guard !jobs.isEmpty else { return true }
        let arguments = [worker.path, voice.rawValue, String(speed.multiplier)]
        let executable = root.appendingPathComponent("runtime/bin/python3")
        let cacheDirectory = root.appendingPathComponent("clips-v1", isDirectory: true)
        let modelCache = root.appendingPathComponent("models").path
        let render: @Sendable () -> Bool = {
            do {
                guard FileManager.default.fileExists(atPath: root.appendingPathComponent("ready").path) else { return false }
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
