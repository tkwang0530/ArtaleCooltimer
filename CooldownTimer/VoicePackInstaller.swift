import CryptoKit
import Foundation

enum VoicePackInstallStep: Int, CaseIterable, Sendable {
    case tools, runtime, dependencies, voices, validation

    var title: String {
        switch self {
        case .tools: "下載安裝工具"
        case .runtime: "準備本機執行環境"
        case .dependencies: "安裝語音引擎"
        case .voices: "下載 Kokoro 語音模型"
        case .validation: "驗證離線合成"
        }
    }
}

enum VoicePackInstaller {
    private enum Failure: Error { case badDownload, commandFailed, missingWorker, unsupportedPlatform }

    static var supportsInstallation: Bool {
        #if arch(arm64)
        if #available(macOS 14, *) { return true }
        #endif
        return false
    }

    private static let uvVersion = "0.14.0"
    #if arch(arm64)
    private static let archiveName = "uv-aarch64-apple-darwin"
    private static let archiveHash = "9f29a3f22aff771cb5695eb5e3f77e359177e6d09ea0278b0aa3928ec6b63fb1"
    #else
    private static let archiveName = "uv-x86_64-apple-darwin"
    private static let archiveHash = "07fdb9ee2c47f75a690aa112499a47795d16f4d4c6003e1fb039d129a7f75f45"
    #endif

    static func install(at root: URL, worker: URL?,
                        progress: @escaping @MainActor @Sendable (VoicePackInstallStep) -> Void) async throws {
        guard supportsInstallation else { throw Failure.unsupportedPlatform }
        guard let worker else { throw Failure.missingWorker }
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: work, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: work) }
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let uvFolder = archiveName
        let hash = archiveHash
        let address = URL(string: "https://github.com/astral-sh/uv/releases/download/\(uvVersion)/\(uvFolder).tar.gz")!
        let python = root.appendingPathComponent("runtime/bin/python3")
        let ready = root.appendingPathComponent("ready")
        let env = [
            "HOME": NSHomeDirectory(),
            "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
            "UV_PYTHON_INSTALL_DIR": root.appendingPathComponent("python").path,
            "UV_CACHE_DIR": root.appendingPathComponent("installer-cache").path,
            "UV_HTTP_TIMEOUT": "120",
            "UV_PYTHON_DOWNLOADS": "automatic",
            "HF_HOME": root.appendingPathComponent("models").path,
            "HF_HUB_DISABLE_XET": "1",
            "HF_HUB_DOWNLOAD_TIMEOUT": "120",
            "HF_HUB_DISABLE_TELEMETRY": "1"
        ]
        let log = root.appendingPathComponent("installation.log")
        try Data().write(to: log, options: .atomic)
        let logHandle = try FileHandle(forWritingTo: log)
        defer { try? logHandle.close() }

        await progress(.tools)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForResource = 180
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let (file, response) = try await session.download(from: address)
        defer { try? fm.removeItem(at: file) }
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              response.url?.scheme == "https" else { throw Failure.badDownload }
        let archive = work.appendingPathComponent("uv.tar.gz")
        try fm.moveItem(at: file, to: archive)
        guard try Self.sha256(archive) == hash else { throw Failure.badDownload }
        try await run(URL(fileURLWithPath: "/usr/bin/tar"),
                      ["-xzf", archive.path, "-C", work.path, "\(uvFolder)/uv"], env, logHandle)
        let uv = work.appendingPathComponent("\(uvFolder)/uv")

        await progress(.runtime)
        try await run(uv, ["--no-config", "venv", "--python", "3.12", "--allow-existing",
                           root.appendingPathComponent("runtime").path], env, logHandle)
        await progress(.dependencies)
        try await run(uv, ["--no-config", "pip", "install", "--python", python.path,
                           "kokoro==0.9.4", "misaki[zh]", "soundfile"], env, logHandle)
        await progress(.voices)
        let manifest = work.appendingPathComponent("samples.json")
        let sample = work.appendingPathComponent("sample.wav")
        try JSONEncoder().encode([["text": "白蛇五秒。", "path": sample.path]]).write(to: manifest)
        let voices = AlertVoice.allCases.filter { $0 != .system }.map(\.rawValue)
        for voice in voices {
            try await run(python, [worker.path, voice, "1", manifest.path], env, logHandle)
            try fm.removeItem(at: sample)
        }
        await progress(.validation)
        var offline = env
        offline["HF_HUB_OFFLINE"] = "1"
        offline["TRANSFORMERS_OFFLINE"] = "1"
        for voice in voices {
            try await run(python, [worker.path, voice, "1", manifest.path], offline, logHandle)
            try fm.removeItem(at: sample)
        }
        try Data().write(to: ready, options: .atomic)
    }

    private static func sha256(_ url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()
        while let data = try handle.read(upToCount: 256 * 1024), !data.isEmpty { hash.update(data: data) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func run(_ executable: URL, _ arguments: [String], _ environment: [String: String],
                            _ log: FileHandle) async throws {
        try await Task.detached(priority: .utility) {
            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            process.environment = environment
            process.standardOutput = log
            process.standardError = log
            process.standardInput = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { throw Failure.commandFailed }
        }.value
    }
}
