import AVFoundation
import Foundation

public struct GameAudioAssets: Sendable {
    public var pianoRootURL: URL
    public var missThudURL: URL
    public var backingDrums: [DrumVoice: URL]
}

public enum DrumSampleSynthesizer {
    public static let sampleRate: Double = 48_000.0
    public static let pianoRootFrequencyHz: Double = 261.6255653 // Concert C4 (MIDI 60)

    private struct SeededRNG {
        var state: UInt64
        mutating func nextFloat() -> Float {
            var x = state
            x ^= x << 13
            x ^= x >> 7
            x ^= x << 17
            state = x
            return Float(Double(x & 0xFFFF_FFFF) / Double(0x7FFF_FFFF) - 1.0)
        }
    }

    @discardableResult
    public static func ensureGameAudioFiles(
        in baseDirectory: URL,
        drumPreset: DrumKitPreset = .sub808
    ) throws -> GameAudioAssets {
        let pianoDir = baseDirectory.appendingPathComponent("piano_v1", isDirectory: true)
        try FileManager.default.createDirectory(at: pianoDir, withIntermediateDirectories: true)

        // Neutral filename with NO note suffix and NO smpl chunk so AVAudioUnitSampler maps it cleanly to MIDI 60 (C4).
        let pianoURL = pianoDir.appendingPathComponent("piano_root.wav")
        if !FileManager.default.fileExists(atPath: pianoURL.path) {
            try writeMonoPCM16WAV(
                samples: synthesizeElectricGrandC4(),
                sampleRate: Int(sampleRate),
                to: pianoURL
            )
        }

        let missURL = pianoDir.appendingPathComponent("miss_thud.wav")
        if !FileManager.default.fileExists(atPath: missURL.path) {
            try writeMonoPCM16WAV(
                samples: synthesizeMissThud(),
                sampleRate: Int(sampleRate),
                to: missURL
            )
        }

        let drums = try ensureBackingDrumFiles(for: drumPreset, in: baseDirectory)
        return GameAudioAssets(pianoRootURL: pianoURL, missThudURL: missURL, backingDrums: drums)
    }

    @discardableResult
    public static func ensureBackingDrumFiles(
        for preset: DrumKitPreset,
        in baseDirectory: URL
    ) throws -> [DrumVoice: URL] {
        let kitDir = baseDirectory.appendingPathComponent(preset.rawValue, isDirectory: true)
        try FileManager.default.createDirectory(at: kitDir, withIntermediateDirectories: true)

        var urls: [DrumVoice: URL] = [:]
        for voice in DrumVoice.allCases {
            let fileURL = kitDir.appendingPathComponent("drum_\(voice.rawValue).wav")
            if !FileManager.default.fileExists(atPath: fileURL.path) {
                let samples = synthesizeDrum(voice, preset: preset)
                try writeMonoPCM16WAV(samples: samples, sampleRate: Int(sampleRate), to: fileURL)
            }
            urls[voice] = fileURL
        }
        return urls
    }

    public static func writeMonoPCM16WAV(samples: [Float], sampleRate: Int, to url: URL) throws {
        let numSamples = samples.count
        let dataBytes = numSamples * 2
        var data = Data(capacity: 44 + dataBytes)

        func appendASCII(_ str: String) { data.append(contentsOf: str.utf8) }
        func appendU32(_ v: UInt32) {
            var le = v.littleEndian
            Swift.withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }
        func appendU16(_ v: UInt16) {
            var le = v.littleEndian
            Swift.withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }

        appendASCII("RIFF")
        appendU32(UInt32(36 + dataBytes))
        appendASCII("WAVE")
        appendASCII("fmt ")
        appendU32(16)
        appendU16(1) // PCM
        appendU16(1) // mono
        appendU32(UInt32(sampleRate))
        appendU32(UInt32(sampleRate * 2))
        appendU16(2)
        appendU16(16)
        appendASCII("data")
        appendU32(UInt32(dataBytes))

        for sample in samples {
            let safe = sample.isFinite ? max(-0.98, min(0.98, sample)) : 0
            var pcm = Int16((safe * 32767.0).rounded()).littleEndian
            Swift.withUnsafeBytes(of: &pcm) { data.append(contentsOf: $0) }
        }

        try data.write(to: url, options: .atomic)
    }

    /// Warm Electric Grand Piano C4 with strong fundamental so chromatic pitch tracking stays clean across C3–C6.
    private static func synthesizeElectricGrandC4() -> [Float] {
        let duration = 1.15
        let n = Int(sampleRate * duration)
        var out = [Float](repeating: 0, count: n)
        let f0 = pianoRootFrequencyHz

        // Slight unison warmth while keeping strong fundamental dominance.
        let harmonics: [(ratio: Double, amp: Double, tau: Double)] = [
            (1.000, 1.00, 0.58),
            (1.002, 0.14, 0.45),
            (2.000, 0.36, 0.34),
            (3.000, 0.17, 0.22),
            (4.000, 0.09, 0.15),
            (5.000, 0.045, 0.10),
            (6.000, 0.025, 0.08)
        ]

        for i in 0..<n {
            let t = Double(i) / sampleRate
            let attack = 1.0 - exp(-t / 0.0022)
            var tone = 0.0
            for h in harmonics {
                tone += h.amp * exp(-t / h.tau) * sin(2.0 * .pi * f0 * h.ratio * t)
            }
            // Soft felt hammer transient in the first ~3 ms.
            let hammer = 0.14 * exp(-t / 0.0026) * sin(2.0 * .pi * (f0 * 7.2) * t)
            out[i] = Float(tanh((tone * attack + hammer) * 0.72)) * 0.90
        }

        let fade = 256
        for i in 0..<fade {
            let idx = n - 1 - i
            out[idx] *= Float(i) / Float(fade)
        }
        return out
    }

    private static func synthesizeMissThud() -> [Float] {
        let duration = 0.11
        let n = Int(sampleRate * duration)
        var out = [Float](repeating: 0, count: n)
        var phase = 0.0
        for i in 0..<n {
            let t = Double(i) / sampleRate
            let freq = 62.0 + 53.0 * exp(-t / 0.022)
            phase += 2.0 * .pi * freq / sampleRate
            let env = exp(-t / 0.032) * (1.0 - exp(-t / 0.0012))
            out[i] = Float(tanh(sin(phase) * env * 1.3)) * 0.72
        }
        return out
    }

    private static func synthesizeDrum(_ voice: DrumVoice, preset: DrumKitPreset) -> [Float] {
        var rng = SeededRNG(state: 0x9E37_79B9_7F4A_7C15 ^ UInt64(voice.rawValue * 1337 + preset.rawValue.count * 97))
        var raw: [Float]

        switch voice {
        case .kick:
            raw = synthKick(preset: preset)
        case .snare:
            raw = synthSnare(preset: preset, rng: &rng)
        case .closedHat:
            raw = synthHat(preset: preset, rng: &rng)
        case .clap:
            raw = synthClap(preset: preset, rng: &rng)
        }

        var peak: Float = 0.001
        for s in raw { peak = max(peak, abs(s)) }
        let scale = min(1.0, 0.90 / peak)
        if scale < 1.0 {
            for i in 0..<raw.count { raw[i] *= scale }
        }
        return raw
    }

    private static func synthKick(preset: DrumKitPreset) -> [Float] {
        let duration = preset == .sub808 ? 0.42 : 0.30
        let n = Int(sampleRate * duration)
        var out = [Float](repeating: 0, count: n)
        var phase = 0.0
        let startF = preset == .sub808 ? 162.0 : 148.0
        let endF = preset == .sub808 ? 48.0 : 56.0
        let ampTau = preset == .sub808 ? 0.19 : 0.10
        for i in 0..<n {
            let t = Double(i) / sampleRate
            let freq = endF + (startF - endF) * exp(-t / 0.028)
            phase += 2.0 * .pi * freq / sampleRate
            let env = exp(-t / ampTau) * (1.0 - exp(-t / 0.0008))
            let click = sin(2.0 * .pi * 1800.0 * t) * exp(-t / 0.0025) * 0.32
            out[i] = Float(tanh((sin(phase) * env + click) * 1.4)) * 0.92
        }
        return out
    }

    private static func synthSnare(preset: DrumKitPreset, rng: inout SeededRNG) -> [Float] {
        let n = Int(sampleRate * 0.21)
        var out = [Float](repeating: 0, count: n)
        var prevNoise: Float = 0
        var hpState: Float = 0
        var p1 = 0.0
        let f1 = preset == .sub808 ? 185.0 : 205.0
        for i in 0..<n {
            let t = Double(i) / sampleRate
            p1 += 2.0 * .pi * (f1 * (1.0 + 0.3 * exp(-t / 0.014))) / sampleRate
            let tone = sin(p1) * exp(-t / 0.05) * 0.65
            let white = rng.nextFloat()
            hpState = 0.84 * (hpState + white - prevNoise)
            prevNoise = white
            let snap = Double(hpState) * exp(-t / 0.072) * 0.78
            out[i] = Float(tanh((tone + snap) * 1.3)) * 0.86
        }
        return out
    }

    private static func synthHat(preset: DrumKitPreset, rng: inout SeededRNG) -> [Float] {
        let n = Int(sampleRate * 0.062)
        var out = [Float](repeating: 0, count: n)
        let freqs = [205.3, 304.4, 369.6, 522.7, 540.0, 800.0]
        var hp1: Float = 0
        var prev1: Float = 0
        var hp2: Float = 0
        var prev2: Float = 0
        for i in 0..<n {
            let t = Double(i) / sampleRate
            var metal = 0.0
            for f in freqs { metal += sin(2.0 * .pi * f * t) > 0 ? 1.0 : -1.0 }
            let x = Float(metal * 0.14 + Double(rng.nextFloat()) * (preset == .studioAcoustic ? 0.6 : 0.35))
            hp1 = 0.66 * (hp1 + x - prev1); prev1 = x
            hp2 = 0.62 * (hp2 + hp1 - prev2); prev2 = hp1
            let env = Float(exp(-t / 0.016) * (1.0 - exp(-t / 0.0005)))
            out[i] = Float(tanh(Double(hp2 * env) * 1.3)) * 0.76
        }
        return out
    }

    private static func synthClap(preset: DrumKitPreset, rng: inout SeededRNG) -> [Float] {
        let n = Int(sampleRate * 0.22)
        var out = [Float](repeating: 0, count: n)
        let offsets = [0.0, 0.011, 0.022, 0.034]
        var lp: Float = 0
        var hp: Float = 0
        var prev: Float = 0
        for i in 0..<n {
            let t = Double(i) / sampleRate
            var env = 0.0
            for o in offsets where t >= o { env += exp(-(t - o) / 0.008) * 0.65 }
            if t >= 0.034 { env += exp(-(t - 0.034) / 0.078) * 0.85 }
            let white = rng.nextFloat()
            hp = 0.82 * (hp + white - prev); prev = white
            lp += 0.26 * (hp - lp)
            out[i] = Float(tanh(Double(lp) * env * 1.45)) * 0.82
        }
        return out
    }
}
