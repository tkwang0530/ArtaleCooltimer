import AVFoundation

enum CountdownTone: String, CaseIterable, Identifiable {
    case soft, glass, digital, doubleTap, rising
    var id: String { rawValue }
    var title: String {
        switch self {
        case .soft: "柔和短嗶"
        case .glass: "玻璃輕敲"
        case .digital: "數位短點"
        case .doubleTap: "雙拍提示"
        case .rising: "微升音"
        }
    }

    static let range = 0...10
    static let defaultSeconds = 3
    static let defaultVolume = 1.0
    static let volume: Float = 0.18
    static let underneathVoice: Float = 0.065

    static func playbackVolume(toneLevel: Double, speakingAt voiceLevel: Double? = nil) -> Float {
        let toneLevel = Float(min(1, max(0, toneLevel)))
        guard let voiceLevel, voiceLevel > 0 else { return toneLevel * volume }
        return min(toneLevel, Float(min(1, voiceLevel))) * underneathVoice
    }

    static func shouldPlay(seconds: Int, remaining: Double, previous: Double?) -> Bool {
        guard range.contains(seconds), seconds > 0, remaining > 0 else { return false }
        let epsilon = 0.000001
        let threshold = Double(seconds)
        if let previous {
            let beat = min(threshold, floor(previous - epsilon))
            return beat >= 1 && remaining <= beat + epsilon
        }
        return remaining <= threshold + epsilon
    }

    func wav() -> Data {
        let rate = 24_000
        let duration: Double = self == .doubleTap ? 0.136 : 0.083
        let count = Int(duration * Double(rate))
        var data = Data()
        func literal(_ string: String) { data.append(contentsOf: string.utf8) }
        func append<T: FixedWidthInteger>(_ number: T) {
            var little = number.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        literal("RIFF"); append(UInt32(36 + count * 2)); literal("WAVEfmt ")
        append(UInt32(16)); append(UInt16(1)); append(UInt16(1)); append(UInt32(rate))
        append(UInt32(rate * 2)); append(UInt16(2)); append(UInt16(16))
        literal("data"); append(UInt32(count * 2))
        for index in 0..<count {
            let time = Double(index) / Double(rate)
            let local = self == .doubleTap && time >= 0.075 ? time - 0.075 : time
            let end = self == .doubleTap ? 0.055 : duration
            let envelope = max(0, min(1, local / 0.006)) * pow(max(0, 1 - local / end), 1.5)
            let wave: Double
            switch self {
            case .soft: wave = sin(2 * .pi * 940 * local)
            case .glass: wave = 0.75 * sin(2 * .pi * 1230 * local) + 0.25 * sin(2 * .pi * 2010 * local)
            case .digital: wave = 0.83 * sin(2 * .pi * 1520 * local) + 0.17 * sin(2 * .pi * 3040 * local)
            case .doubleTap: wave = sin(2 * .pi * (time < 0.075 ? 1060 : 1240) * local)
            case .rising: wave = sin(2 * .pi * (980 * local + 2700 * local * local))
            }
            append(Int16(wave * envelope * 18_000))
        }
        return data
    }
}
