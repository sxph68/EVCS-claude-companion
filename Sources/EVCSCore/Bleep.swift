import Foundation

/// A short robot chirp played when a robot needs you, finishes, or hits an error.
public enum Bleep: Equatable, Sendable {
    case needsYou, done, error

    public static let sampleRate = 44_100

    /// The bleep to play when a robot's mood changes, or nil to stay quiet.
    /// Plays only on a change into a loud mood, so repeated events don't repeat the sound.
    public static func forChange(from old: Mood?, to new: Mood) -> Bleep? {
        guard old != new else { return nil }
        switch new {
        case .needsYou: return .needsYou
        case .done: return .done
        case .error: return .error
        case .idle, .working, .smallFail: return nil
        }
    }

    /// The notes as (frequency in Hz, length in seconds).
    private var notes: [(Double, Double)] {
        switch self {
        case .needsYou: [(988, 0.08), (1319, 0.08), (988, 0.08), (1319, 0.12)]  // urgent up-down chirp
        case .done: [(784, 0.07), (1047, 0.07), (1568, 0.16)]                    // happy rising trill
        case .error: [(523, 0.10), (392, 0.10), (262, 0.22)]                     // sad falling bloop
        }
    }

    /// Mono samples in -1...1. Each note fades in and out so there are no clicks.
    public func samples() -> [Float] {
        let rate = Double(Self.sampleRate)
        let fade = 0.006
        var out: [Float] = []
        for (freq, length) in notes {
            let count = Int(length * rate)
            for i in 0..<count {
                let t = Double(i) / rate
                let env = min(1, t / fade, (length - t) / fade)
                // A sine plus a little third harmonic gives a buzzy robot tone.
                let wave = sin(2 * .pi * freq * t) + 0.3 * sin(2 * .pi * freq * 3 * t)
                out.append(Float(max(0, env) * wave / 1.3 * 0.5))
            }
        }
        return out
    }

    /// A 16-bit mono WAV file of this bleep, ready for NSSound.
    public func wavData() -> Data {
        let pcm = samples().map { Int16(($0 * Float(Int16.max)).rounded()) }
        let dataSize = UInt32(pcm.count * 2)
        var d = Data()
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8)); put(UInt32(36) + dataSize)
        d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8)); put(UInt32(16)); put(UInt16(1)); put(UInt16(1))
        put(UInt32(Self.sampleRate)); put(UInt32(Self.sampleRate * 2)); put(UInt16(2)); put(UInt16(16))
        d.append(contentsOf: Array("data".utf8)); put(dataSize)
        for s in pcm { put(s) }
        return d
    }
}
