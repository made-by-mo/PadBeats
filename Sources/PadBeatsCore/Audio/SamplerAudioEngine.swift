import AVFoundation
import AudioToolbox
import Foundation
import os

public final class SamplerAudioEngine {
    public static let neutralRootNote: UInt8 = 60

    public private(set) var isRunning: Bool = false
    public private(set) var isOfflineMode: Bool = false
    public private(set) var audioOutputLatencyMs: Double = 0
    public let assetsDirectory: URL

    private let engine = AVAudioEngine()
    private let pianoSampler = AVAudioUnitSampler()
    private let pianoEQ = AVAudioUnitEQ(numberOfBands: 1)
    private let pianoReverb = AVAudioUnitReverb()
    private let missSampler = AVAudioUnitSampler()
    private let drumSamplers: [AVAudioUnitSampler]

    private var lock = os_unfair_lock_s()
    private var isGraphBuilt = false

    public init(assetsDirectory: URL? = nil) {
        if let assetsDirectory {
            self.assetsDirectory = assetsDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.assetsDirectory = appSupport.appendingPathComponent("PadBeats/AudioAssets", isDirectory: true)
        }
        self.drumSamplers = (0..<DrumVoice.allCases.count).map { _ in AVAudioUnitSampler() }

        let band = pianoEQ.bands[0]
        band.filterType = .lowPass
        band.frequency = 18_000.0
        band.bandwidth = 0.85
        band.bypass = false

        pianoReverb.loadFactoryPreset(.mediumHall)
        pianoReverb.wetDryMix = 14.0
    }

    deinit {
        stop()
    }

    private func buildGraphIfNeeded(format: AVAudioFormat) {
        guard !isGraphBuilt else { return }

        engine.attach(pianoSampler)
        engine.attach(pianoEQ)
        engine.attach(pianoReverb)
        engine.connect(pianoSampler, to: pianoEQ, format: format)
        engine.connect(pianoEQ, to: pianoReverb, format: format)
        engine.connect(pianoReverb, to: engine.mainMixerNode, format: format)

        engine.attach(missSampler)
        engine.connect(missSampler, to: engine.mainMixerNode, format: format)
        missSampler.overallGain = -4.0

        for sampler in drumSamplers {
            engine.attach(sampler)
            engine.connect(sampler, to: engine.mainMixerNode, format: format)
            sampler.overallGain = -6.0
        }

        engine.mainMixerNode.outputVolume = 0.94
        isGraphBuilt = true
    }

    public func startLive(drumPreset: DrumKitPreset = .sub808) throws {
        guard !isRunning else { return }
        isOfflineMode = false
        pianoReverb.wetDryMix = 14.0

        let format = AVAudioFormat(standardFormatWithSampleRate: DrumSampleSynthesizer.sampleRate, channels: 2)!
        buildGraphIfNeeded(format: format)

        // Best-effort request for a low CoreAudio hardware I/O buffer size (128 frames ≈ 2.7 ms at 48 kHz).
        if let outputAU = engine.outputNode.audioUnit {
            var desiredFrames: UInt32 = 128
            _ = AudioUnitSetProperty(
                outputAU,
                kAudioDevicePropertyBufferFrameSize,
                kAudioUnitScope_Global,
                0,
                &desiredFrames,
                UInt32(MemoryLayout<UInt32>.size)
            )
        }

        engine.prepare()
        try engine.start()
        isRunning = true

        let outputLatency = engine.outputNode.presentationLatency
        let sr = engine.outputNode.outputFormat(forBus: 0).sampleRate
        let fallbackDuration = sr > 0 ? (128.0 / sr) : 0.0027
        audioOutputLatencyMs = max(0.0, (outputLatency > 0 ? outputLatency : fallbackDuration) * 1000.0)

        try loadAssets(drumPreset: drumPreset)
    }

    public func startOfflineForTesting(
        sampleRate: Double = DrumSampleSynthesizer.sampleRate,
        maxFrames: AVAudioFrameCount = 512,
        drumPreset: DrumKitPreset = .sub808
    ) throws {
        guard !isRunning else { return }
        isOfflineMode = true
        pianoReverb.wetDryMix = 0.0 // Dry in offline tests so chromatic zero-crossing measurements are exact.

        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        buildGraphIfNeeded(format: format)
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: maxFrames)
        try engine.start()
        isRunning = true
        audioOutputLatencyMs = 0

        try loadAssets(drumPreset: drumPreset)
    }

    public func stop() {
        guard isRunning else { return }
        stopAllNotes()
        engine.stop()
        if isOfflineMode {
            engine.disableManualRenderingMode()
        }
        isRunning = false
    }

    private func loadAssets(drumPreset: DrumKitPreset) throws {
        let assets = try DrumSampleSynthesizer.ensureGameAudioFiles(in: assetsDirectory, drumPreset: drumPreset)
        os_unfair_lock_lock(&lock)
        defer { os_unfair_lock_unlock(&lock) }
        try pianoSampler.loadAudioFiles(at: [assets.pianoRootURL])
        try missSampler.loadAudioFiles(at: [assets.missThudURL])
        for voice in DrumVoice.allCases {
            if let url = assets.backingDrums[voice] {
                try drumSamplers[voice.rawValue].loadAudioFiles(at: [url])
            }
        }
    }

    public func playPianoNote(midiNote: UInt8, velocity: UInt8, isPowerAccent: Bool = false) {
        let clampedVel = max(1, min(127, velocity))
        let note = max(36, min(96, midiNote))
        let velNorm = Float(clampedVel) / 127.0
        let cutoff: Float = isPowerAccent ? 18_000.0 : (2_200.0 + powf(velNorm, 1.25) * 15_800.0)

        os_unfair_lock_lock(&lock)
        pianoEQ.bands[0].frequency = cutoff
        pianoSampler.startNote(note, withVelocity: isPowerAccent ? 127 : clampedVel, onChannel: 0)
        os_unfair_lock_unlock(&lock)
    }

    public func playMissThud() {
        os_unfair_lock_lock(&lock)
        missSampler.stopNote(Self.neutralRootNote, onChannel: 0)
        missSampler.startNote(Self.neutralRootNote, withVelocity: 94, onChannel: 0)
        os_unfair_lock_unlock(&lock)
    }

    public func playBackingDrum(_ voice: DrumVoice, velocity: UInt8) {
        let clampedVel = max(1, min(127, velocity))
        os_unfair_lock_lock(&lock)
        drumSamplers[voice.rawValue].startNote(Self.neutralRootNote, withVelocity: clampedVel, onChannel: 0)
        os_unfair_lock_unlock(&lock)
    }

    public func stopAllNotes() {
        os_unfair_lock_lock(&lock)
        pianoSampler.sendController(120, withValue: 0, onChannel: 0)
        missSampler.sendController(120, withValue: 0, onChannel: 0)
        for sampler in drumSamplers {
            sampler.sendController(120, withValue: 0, onChannel: 0)
        }
        os_unfair_lock_unlock(&lock)
    }

    public var manualRenderingFormat: AVAudioFormat {
        engine.manualRenderingFormat
    }

    public func renderOffline(
        frames: AVAudioFrameCount,
        to buffer: AVAudioPCMBuffer
    ) throws -> AVAudioEngineManualRenderingStatus {
        try engine.renderOffline(frames, to: buffer)
    }
}
