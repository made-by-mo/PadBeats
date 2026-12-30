import AVFoundation
import CMultitouchSupport
import CoreGraphics
import Foundation
import XCTest
@testable import PadBeatsCore

private final class MockHapticActuator: HapticActuating {
    var isActuatorOpen: Bool = true
    var hitHapticsEnabled: Bool = true
    var systemForceClickSuppressed: Bool = false

    func firePadHit(velocity: UInt8) {}
    func fireMetronomeBeat(isDownbeat: Bool) {}
    func setSystemForceClickSuppressed(_ suppressed: Bool) {
        systemForceClickSuppressed = suppressed
    }
}

private final class MockEventTapController: EventTapControlling {
    var isAccessibilityTrusted: Bool = true
    var isTapActive: Bool = false
    var mouseCursorAssociated: Bool = true
    var capturedOnEscPanic: (() -> Void)?
    var capturedIsWatchdogExpired: (() -> Bool)?

    func promptForAccessibility() {}

    func enableTap(
        onEscPanic: @escaping () -> Void,
        isWatchdogExpired: @escaping () -> Bool
    ) -> Bool {
        capturedOnEscPanic = onEscPanic
        capturedIsWatchdogExpired = isWatchdogExpired
        isTapActive = true
        return true
    }

    func disableTap() {
        isTapActive = false
        capturedOnEscPanic = nil
        capturedIsWatchdogExpired = nil
    }

    func setMouseCursorAssociated(_ associated: Bool) {
        mouseCursorAssociated = associated
    }
}

final class PadBeatsTests: XCTestCase {

    // MARK: 1. Multitouch ABI & Verified Coordinate Offsets
    func testMultitouchABIAndOffsets() {
        XCTAssertEqual(MemoryLayout<MTContactRaw>.size, 96)
        XCTAssertEqual(MemoryLayout<MTContactRaw>.stride, 96)
        XCTAssertEqual(MemoryLayout<MTContactRaw>.offset(of: \.timestamp), 0x08)
        XCTAssertEqual(MemoryLayout<MTContactRaw>.offset(of: \.stage), 0x14)
        XCTAssertEqual(MemoryLayout<MTContactRaw>.offset(of: \.normalizedX), 0x20)
        XCTAssertEqual(MemoryLayout<MTContactRaw>.offset(of: \.normalizedY), 0x24)
        XCTAssertEqual(MemoryLayout<MTContactRaw>.offset(of: \.zTotal), 0x30)
        XCTAssertEqual(MemoryLayout<MTContactRaw>.offset(of: \.majorRadiusMM), 0x3C)
        XCTAssertEqual(MemoryLayout<MTContactRaw>.offset(of: \.minorRadiusMM), 0x40)
        XCTAssertEqual(MemoryLayout<MTContactRaw>.offset(of: \.posMM_X), 0x44)
        XCTAssertEqual(MemoryLayout<MTContactRaw>.offset(of: \.posMM_Y), 0x48)
        XCTAssertEqual(MemoryLayout<MTContactRaw>.offset(of: \.forceGrams), 0x5C)
        XCTAssertTrue(pb_mt_is_available(), "MultitouchSupport.framework must load cleanly via dlopen")

        var raw = MTContactRaw()
        raw.normalizedX = 0.62
        raw.normalizedY = 0.18
        raw.posMM_X = -50.0
        raw.posMM_Y = 75.0
        raw.forceGrams = 142.5
        let sample = TouchContactSample(raw: raw)
        XCTAssertEqual(sample.normalizedX, 0.62)
        XCTAssertEqual(sample.normalizedY, 0.18)
        XCTAssertEqual(sample.forceGrams, 142.5)
    }

    // MARK: 2. LaneGridMapper 1x4 and 1x2 Equal Division
    func testLaneGridMapper1x4And1x2() {
        let mapper = LaneGridMapper(gutterMargin: 0.015, hysteresisMargin: 0.030)

        // 1x4 equal horizontal strips regardless of vertical Y
        XCTAssertEqual(mapper.map(x: 0.10, layout: .lanes4), 0)
        XCTAssertEqual(mapper.map(x: 0.37, layout: .lanes4), 1)
        XCTAssertEqual(mapper.map(x: 0.63, layout: .lanes4), 2)
        XCTAssertEqual(mapper.map(x: 0.90, layout: .lanes4), 3)

        // Unlatched 1.5% border guard
        XCTAssertNil(mapper.map(x: 0.25, layout: .lanes4, latchedLane: nil))
        XCTAssertNil(mapper.map(x: 0.50, layout: .lanes4, latchedLane: nil))
        XCTAssertNil(mapper.map(x: 0.75, layout: .lanes4, latchedLane: nil))

        // Active-finger lane latching
        XCTAssertEqual(mapper.map(x: 0.265, layout: .lanes4, latchedLane: 0), 0)
        XCTAssertEqual(mapper.map(x: 0.40, layout: .lanes4, latchedLane: 0), 1)

        // 1x2 equal halves
        XCTAssertEqual(mapper.map(x: 0.20, layout: .lanes2), 0)
        XCTAssertEqual(mapper.map(x: 0.80, layout: .lanes2), 1)
        XCTAssertNil(mapper.map(x: 0.50, layout: .lanes2, latchedLane: nil))
    }

    // MARK: 3. Fast Lane Trigger Engine (~6 ms Onset, Chords, Force Grams)
    func testFastLaneTriggerEnginePolyphonyAndForce() {
        var engine = HybridTriggerEngine()

        // Light tap vs firm Gold Accent press
        let light0 = TouchContactSample(fingerKey: 1, stage: 3, normalizedX: 0.12, normalizedY: 0.3, zTotal: 0.35, forceGrams: 20, timestamp: 1.000)
        XCTAssertTrue(engine.processFrame(contacts: [light0], timestamp: 1.000, layout: .lanes4, curve: .linear).isEmpty)

        let light1 = TouchContactSample(fingerKey: 1, stage: 4, normalizedX: 0.12, normalizedY: 0.3, zTotal: 0.42, forceGrams: 30, timestamp: 1.006)
        let lightHits = engine.processFrame(contacts: [light1], timestamp: 1.006, layout: .lanes4, curve: .linear)
        XCTAssertEqual(lightHits.count, 1)
        XCTAssertEqual(lightHits[0].lane, 0)
        XCTAssertEqual(lightHits[0].peakForceGrams, 30, accuracy: 0.1)

        // Lift finger 1, then simultaneous 2-finger chord on lanes 0 & 3 (one firm 160g!)
        _ = engine.processFrame(contacts: [], timestamp: 1.040, layout: .lanes4, curve: .linear)

        let c0 = [
            TouchContactSample(fingerKey: 2, stage: 3, normalizedX: 0.12, normalizedY: 0.5, zTotal: 0.6, forceGrams: 40, timestamp: 1.100),
            TouchContactSample(fingerKey: 3, stage: 3, normalizedX: 0.88, normalizedY: 0.5, zTotal: 1.5, forceGrams: 160, timestamp: 1.100)
        ]
        XCTAssertTrue(engine.processFrame(contacts: c0, timestamp: 1.100, layout: .lanes4, curve: .linear).isEmpty)

        let c1 = [
            TouchContactSample(fingerKey: 2, stage: 4, normalizedX: 0.12, normalizedY: 0.5, zTotal: 0.65, forceGrams: 45, timestamp: 1.106),
            TouchContactSample(fingerKey: 3, stage: 4, normalizedX: 0.88, normalizedY: 0.5, zTotal: 1.65, forceGrams: 175, timestamp: 1.106)
        ]
        let chordTaps = engine.processFrame(contacts: c1, timestamp: 1.106, layout: .lanes4, curve: .linear)
        XCTAssertEqual(chordTaps.count, 2)
        XCTAssertEqual(Set(chordTaps.map(\.lane)), Set([0, 3]))
        let lane3Tap = chordTaps.first { $0.lane == 3 }!
        XCTAssertGreaterThanOrEqual(lane3Tap.peakForceGrams, 160)
        XCTAssertGreaterThan(lane3Tap.velocity, lightHits[0].velocity)
    }

    // MARK: 4. RhythmGameEngine Scoring, Gold 2x Bonus, Lives, Sudden Death & Endless Ramp
    func testRhythmGameEngineScoringGoldBonusLivesAndEndless() {
        let suiteName = "com.padbeats.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = HighScoreStore(defaults: defaults)
        let engine = RhythmGameEngine(highScoreStore: store)

        let customSong = SongChart(
            id: "test_chart",
            title: "Test Song",
            subtitle: "Unit",
            baseBPM: 120,
            totalBeats: 8,
            notes: [
                ChartNote(id: 1, beat: 0.0, lane4: 0, midiNote: 60, kind: .goldAccent),
                ChartNote(id: 2, beat: 1.0, lane4: 1, midiNote: 64, kind: .goldAccent),
                ChartNote(id: 3, beat: 2.0, lane4: 2, midiNote: 67, kind: .normal)
            ]
        )

        engine.start(song: customSong, difficulty: .medium, layout: .lanes4, suddenDeath: false)
        XCTAssertEqual(engine.hearts, 5)
        let t0 = engine.tiles[0].targetTime
        let t1 = engine.tiles[1].targetTime
        let t2 = engine.tiles[2].targetTime

        // Gold tile hit firmly (150g >= 100g) -> PERFECT + POWER 2x! (300 * 1 * 2 = 600)
        let firmGold = engine.handleLaneTap(LaneTapEvent(lane: 0, velocity: 115, peakForceGrams: 150, timestamp: t0), atSongTime: t0)
        XCTAssertEqual(firmGold.judgement, .perfect)
        XCTAssertTrue(firmGold.isPowerBonus)
        XCTAssertEqual(firmGold.pointsAwarded, 600)

        // Gold tile hit lightly (35g, vel 55) -> safe normal PERFECT without 2x bonus (300)
        let lightGold = engine.handleLaneTap(LaneTapEvent(lane: 1, velocity: 55, peakForceGrams: 35, timestamp: t1 + 0.02), atSongTime: t1 + 0.02)
        XCTAssertEqual(lightGold.judgement, .perfect)
        XCTAssertFalse(lightGold.isPowerBonus)
        XCTAssertEqual(lightGold.pointsAwarded, 300)

        // Empty-lane tap penalty after grace window costs 1 heart & resets combo
        let empty = engine.handleLaneTap(LaneTapEvent(lane: 3, velocity: 70, peakForceGrams: 40, timestamp: t1 + 0.25), atSongTime: t1 + 0.25)
        XCTAssertTrue(empty.isEmptyLanePenalty)
        XCTAssertEqual(engine.hearts, 4)
        XCTAssertEqual(engine.combo, 0)

        // Auto-miss note 3 past Great window
        let missUpdate = engine.advance(to: t2 + 0.30)
        XCTAssertEqual(missUpdate.autoMissedTiles.count, 1)
        XCTAssertEqual(engine.hearts, 3)

        let summary = engine.buildSummary(persistScore: true)
        XCTAssertTrue(summary.isNewHighScore)
        XCTAssertEqual(summary.powerBonusCount, 1)
        XCTAssertNotNil(store.load(songID: "test_chart", difficulty: .medium, layout: .lanes4))

        // Sudden Death ends on first miss
        engine.start(song: customSong, difficulty: .medium, layout: .lanes4, suddenDeath: true)
        XCTAssertEqual(engine.hearts, 1)
        let sdFail = engine.advance(to: t0 + 0.40)
        XCTAssertTrue(sdFail.didFail)
        XCTAssertTrue(engine.isFailed)

        // Endless mode generates new phrases and ramps BPM upward every 8 bars (play tiles so run stays alive)
        let endlessSong = SongLibrary.allSongs.first { $0.isEndless }!
        engine.start(song: endlessSong, difficulty: .medium, layout: .lanes4, suddenDeath: false)
        let initialBPM = engine.currentBPM
        var sawSpeedUp = false
        var t = 0.0
        while t < 24.0 {
            t += 0.05
            for tile in engine.tiles where tile.state == .upcoming && abs(tile.targetTime - t) <= 0.04 {
                _ = engine.handleLaneTap(
                    LaneTapEvent(lane: tile.lane, velocity: 90, peakForceGrams: 70, timestamp: t),
                    atSongTime: t
                )
            }
            let u = engine.advance(to: t)
            if u.didSpeedUpBPM != nil { sawSpeedUp = true }
            if engine.isFailed { break }
        }
        XCTAssertFalse(engine.isFailed)
        XCTAssertTrue(sawSpeedUp || engine.currentBPM > initialBPM, "Endless mode must ramp BPM upward over time")

        // Verify all 5 built-in songs build clean timelines in both 1x4 and 1x2
        XCTAssertEqual(SongLibrary.allSongs.count, 5)
        for song in SongLibrary.allSongs where !song.isEndless {
            XCTAssertGreaterThan(SongLibrary.buildTimeline(for: song, difficulty: .medium, layout: .lanes4).count, 10)
            XCTAssertGreaterThan(SongLibrary.buildTimeline(for: song, difficulty: .medium, layout: .lanes2).count, 10)
        }
    }

    // MARK: 5. Chromatic Piano Pitch Tracking, Velocity Scaling & Backing Drums
    func testChromaticPianoAndBackingDrumsAudio() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("padbeats-piano-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let audio = SamplerAudioEngine(assetsDirectory: tempDir)
        try audio.startOfflineForTesting(sampleRate: 48_000, maxFrames: 512, drumPreset: .sub808)
        defer { audio.stop() }

        let buf = AVAudioPCMBuffer(pcmFormat: audio.manualRenderingFormat, frameCapacity: 512)!

        func measure(blocks: Int, skipFirstBlock: Bool = false) throws -> (rms: Float, peak: Float, hz: Double) {
            if skipFirstBlock { _ = try audio.renderOffline(frames: 512, to: buf) }
            var sumSq = 0.0; var peak: Float = 0; var total = 0; var zc = 0; var prev: Float = 0
            for _ in 0..<blocks {
                XCTAssertEqual(try audio.renderOffline(frames: 512, to: buf), .success)
                let ch = buf.floatChannelData![0]
                let n = Int(buf.frameLength)
                for i in 0..<n {
                    let s = ch[i]
                    XCTAssertTrue(s.isFinite)
                    if prev <= 0 && s > 0 { zc += 1 }
                    prev = s
                    sumSq += Double(s * s)
                    peak = max(peak, abs(s))
                    total += 1
                }
            }
            let hz = Double(zc) / (Double(total) / 48_000.0)
            return (Float(sqrt(sumSq / Double(max(1, total)))), peak, hz)
        }

        // Concert pitch tracking across C4, E4, G4, C5
        let targets: [(UInt8, Double)] = [(60, 261.6), (64, 329.6), (67, 392.0), (72, 523.3)]
        for (midi, expectedHz) in targets {
            audio.playPianoNote(midiNote: midi, velocity: 110)
            let stats = try measure(blocks: 10, skipFirstBlock: true)
            XCTAssertGreaterThan(stats.rms, 0.02)
            XCTAssertLessThanOrEqual(stats.peak, 1.0)
            XCTAssertEqual(stats.hz, expectedHz, accuracy: 25.0, "MIDI \(midi) should track \(expectedHz) Hz")
            audio.stopAllNotes()
            _ = try measure(blocks: 4)
        }

        // Monotonic velocity RMS
        audio.playPianoNote(midiNote: 60, velocity: 30)
        let rLow = try measure(blocks: 8).rms
        audio.stopAllNotes(); _ = try measure(blocks: 4)

        audio.playPianoNote(midiNote: 60, velocity: 85)
        let rMid = try measure(blocks: 8).rms
        audio.stopAllNotes(); _ = try measure(blocks: 4)

        audio.playPianoNote(midiNote: 60, velocity: 127)
        let rHigh = try measure(blocks: 8).rms
        audio.stopAllNotes(); _ = try measure(blocks: 4)

        XCTAssertLessThan(rLow, rMid)
        XCTAssertLessThan(rMid, rHigh)

        // Backing drums & miss thud produce finite non-zero audio
        for voice in DrumVoice.allCases {
            audio.playBackingDrum(voice, velocity: 105)
            let s = try measure(blocks: 6)
            XCTAssertGreaterThan(s.rms, 0.001)
            XCTAssertLessThanOrEqual(s.peak, 1.0)
            audio.stopAllNotes(); _ = try measure(blocks: 4)
        }

        audio.playMissThud()
        let missStats = try measure(blocks: 6)
        XCTAssertGreaterThan(missStats.rms, 0.005)
        XCTAssertLessThanOrEqual(missStats.peak, 1.0)
    }

    // MARK: 6. 3D Optical Reflection Projector, Lid Sensor Hysteresis & 4-Path Trackpad Lock Safety
    func testOpticalReflectionProjectorAndLidHysteresis() {
        let screenSize = CGSize(width: 1728, height: 1117)
        let projector = OpticalReflectionProjector(
            geometry: MacBookGeometry(),
            posture: ViewerPosture(eyeHeightMM: 420.0, eyeDistanceMM: 450.0)
        )

        for angle in [52.0, 58.0, 65.0, 70.0] {
            let quad = projector.projectQuad(u0: 0, u1: 1, v0: 0, v1: 1, lidAngleDegrees: angle, screenSizePt: screenSize)
            let tl = quad[0] // hinge-left (u=0, v=0)
            let tr = quad[1] // hinge-right (u=1, v=0)
            let br = quad[2] // palm-right (u=1, v=1)
            let bl = quad[3] // palm-left (u=0, v=1)

            // Exact horizontal symmetry around center of built-in display
            XCTAssertEqual(tl.x + tr.x, 1728.0, accuracy: 0.2)
            XCTAssertEqual(bl.x + br.x, 1728.0, accuracy: 0.2)

            // Vertical mirror reflection: palm-side (v=1) projects higher on screen (smaller y) than hinge-side (v=0)
            XCTAssertLessThan(bl.y, tl.y)
            XCTAssertLessThan(br.y, tr.y)

            // True trapezoidal flare: palm-side top-of-screen width > hinge-side lower width
            let palmWidth = br.x - bl.x
            let hingeWidth = tr.x - tl.x
            XCTAssertGreaterThan(palmWidth, hingeWidth)

            // Stays cleanly inside visible display bounds
            for p in quad {
                XCTAssertGreaterThanOrEqual(p.y, 14.0)
                XCTAssertLessThanOrEqual(p.y, 1117.0)
            }
        }

        // ViewerPosture clamping & persistence round-trip
        let suiteName = "com.padbeats.posture.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let clamped = ViewerPosture(eyeHeightMM: 900, eyeDistanceMM: 100)
        XCTAssertEqual(clamped.eyeHeightMM, 580.0)
        XCTAssertEqual(clamped.eyeDistanceMM, 320.0)
        clamped.save(to: defaults)
        XCTAssertEqual(ViewerPosture.loadSaved(defaults: defaults), clamped)

        // LidTiltClassifier hysteresis (50..70 enter, 47..73 hold)
        XCTAssertEqual(LidTiltClassifier.classify(angle: 85.0, previous: .tooOpen), .tooOpen)
        XCTAssertEqual(LidTiltClassifier.classify(angle: 60.0, previous: .tooOpen), .inSweetSpot)
        XCTAssertEqual(LidTiltClassifier.classify(angle: 48.0, previous: .inSweetSpot), .inSweetSpot)
        XCTAssertEqual(LidTiltClassifier.classify(angle: 72.0, previous: .inSweetSpot), .inSweetSpot)
        XCTAssertEqual(LidTiltClassifier.classify(angle: 46.0, previous: .inSweetSpot), .tooClosed)
        XCTAssertEqual(LidTiltClassifier.classify(angle: 74.0, previous: .inSweetSpot), .tooOpen)
        XCTAssertEqual(LidTiltClassifier.classify(angle: nil, previous: .tooOpen), .sensorUnavailable)

        // Upright direct-reading classifier hysteresis (80 enter, 74 hold)
        XCTAssertFalse(LidTiltClassifier.isLidUprightForDirectReading(angle: 65.0, previousUpright: false))
        XCTAssertFalse(LidTiltClassifier.isLidUprightForDirectReading(angle: 79.0, previousUpright: false))
        XCTAssertTrue(LidTiltClassifier.isLidUprightForDirectReading(angle: 80.0, previousUpright: false))
        XCTAssertTrue(LidTiltClassifier.isLidUprightForDirectReading(angle: 74.0, previousUpright: true))
        XCTAssertFalse(LidTiltClassifier.isLidUprightForDirectReading(angle: 73.9, previousUpright: true))
        XCTAssertFalse(LidTiltClassifier.isLidUprightForDirectReading(angle: nil, previousUpright: true))

        // Live hardware lid sensor probe on MacBook Pro
        if let angle = LidAngleSensor.readCurrentAngleDegreesOnce() {
            XCTAssertGreaterThanOrEqual(angle, 0.0)
            XCTAssertLessThanOrEqual(angle, 145.0)
        }

        // 4-path Trackpad Lock restoration invariant
        let mockHaptics = MockHapticActuator()
        let mockTap = MockEventTapController()
        let nc = NotificationCenter()
        var clock = 100.0
        let manager = TrackpadCaptureManager(
            hapticEngine: mockHaptics,
            eventTap: mockTap,
            notificationCenter: nc,
            nowProvider: { clock }
        )

        manager.lockDrumMode()
        XCTAssertTrue(manager.isLocked)
        XCTAssertTrue(mockHaptics.systemForceClickSuppressed)
        XCTAssertFalse(mockTap.mouseCursorAssociated)
        manager.unlockDrumMode()
        XCTAssertFalse(manager.isLocked)
        XCTAssertFalse(mockHaptics.systemForceClickSuppressed)
        XCTAssertTrue(mockTap.mouseCursorAssociated)

        manager.lockDrumMode()
        mockTap.capturedOnEscPanic?()
        XCTAssertFalse(manager.isLocked)
        XCTAssertFalse(mockHaptics.systemForceClickSuppressed)
        XCTAssertTrue(mockTap.mouseCursorAssociated)

        manager.lockDrumMode()
        nc.post(name: NSApplication.willResignActiveNotification, object: nil)
        XCTAssertFalse(manager.isLocked)
        XCTAssertFalse(mockHaptics.systemForceClickSuppressed)
        XCTAssertTrue(mockTap.mouseCursorAssociated)

        manager.lockDrumMode()
        XCTAssertFalse(mockTap.capturedIsWatchdogExpired?() ?? true)
        clock += 2.5
        XCTAssertTrue(mockTap.capturedIsWatchdogExpired?() ?? false)
        manager.unlockDrumMode()
        XCTAssertFalse(mockHaptics.systemForceClickSuppressed)
        XCTAssertTrue(mockTap.mouseCursorAssociated)
    }

    // MARK: 7. Trackpad Glow 1x2 Pure-Black Cue State Transitions
    func testTrackpadGlowCueStateTransitions() {
        let diff: Difficulty = .medium // approachLead = 0.62s, hitWindowLead = 0.10s, lateGreatSec = 0.32s, feedback = 0.15s
        let tLeft = 2.00
        let tRight = 2.00
        let tLeftRapid = 2.22

        let tiles: [ActiveTile] = [
            ActiveTile(id: 1, lane: 0, midiNote: 60, targetTime: tLeft, kind: .normal),
            ActiveTile(id: 2, lane: 1, midiNote: 67, targetTime: tRight, kind: .goldAccent),
            ActiveTile(id: 3, lane: 0, midiNote: 64, targetTime: tLeftRapid, kind: .normal)
        ]

        // 1. Idle: pure #000000 off when no notes are within approach window.
        let idle = TrackpadGlowCalculator.computeLaneCues(
            tiles: tiles,
            songTime: 1.00,
            difficulty: diff,
            recentFeedback: []
        )
        XCTAssertEqual(idle[0], .off)
        XCTAssertEqual(idle[1], .off)
        XCTAssertEqual(idle[0].intensity, 0.0)

        // 2. Approach Charge: Left & Right ramp monotonically from 0.18 -> 0.90.
        let approachEarly = TrackpadGlowCalculator.computeLaneCues(
            tiles: tiles,
            songTime: 1.44,
            difficulty: diff,
            recentFeedback: []
        )
        let approachLate = TrackpadGlowCalculator.computeLaneCues(
            tiles: tiles,
            songTime: 1.85,
            difficulty: diff,
            recentFeedback: []
        )
        XCTAssertEqual(approachEarly[0].phase, .approaching)
        XCTAssertEqual(approachEarly[1].phase, .approaching)
        XCTAssertFalse(approachEarly[0].isGoldTile)
        XCTAssertTrue(approachEarly[1].isGoldTile)
        XCTAssertGreaterThan(approachEarly[0].intensity, 0.17)
        XCTAssertLessThan(approachLate[0].intensity, 0.91)
        XCTAssertGreaterThan(approachLate[0].intensity, approachEarly[0].intensity)
        XCTAssertGreaterThan(approachLate[1].intensity, approachEarly[1].intensity)

        // 3. Simultaneous Left+Right Chord Hit Window -> blinding 1.0 intensity, Gold preserved.
        let hitChord = TrackpadGlowCalculator.computeLaneCues(
            tiles: tiles,
            songTime: 1.94,
            difficulty: diff,
            recentFeedback: []
        )
        XCTAssertEqual(hitChord[0].phase, .hitWindow)
        XCTAssertEqual(hitChord[0].intensity, 1.0)
        XCTAssertFalse(hitChord[0].isGoldTile)
        XCTAssertEqual(hitChord[1].phase, .hitWindow)
        XCTAssertEqual(hitChord[1].intensity, 1.0)
        XCTAssertTrue(hitChord[1].isGoldTile)

        // Stays white through the late reactive window (target + 0.25 <= lateGreatSec 0.32).
        let lateWhite = TrackpadGlowCalculator.computeLaneCues(
            tiles: tiles,
            songTime: 2.25,
            difficulty: diff,
            recentFeedback: []
        )
        XCTAssertEqual(lateWhite[1].phase, .hitWindow)
        XCTAssertEqual(lateWhite[1].intensity, 1.0)

        // 4. Post-hit feedback bursts (Green hit, Gold power hit, Red miss) fading cleanly back to .off.
        var afterHitTiles = tiles
        afterHitTiles[0].state = .hit(.perfect, false)
        afterHitTiles[1].state = .hit(.perfect, true)
        let feedback: [GlowFeedbackEvent] = [
            GlowFeedbackEvent(lane: 0, judgement: .perfect, isPowerBonus: false, timestamp: 2.00),
            GlowFeedbackEvent(lane: 1, judgement: .perfect, isPowerBonus: true, timestamp: 2.00)
        ]
        let midBurst = TrackpadGlowCalculator.computeLaneCues(
            tiles: afterHitTiles,
            songTime: 2.05,
            difficulty: diff,
            recentFeedback: feedback
        )
        XCTAssertEqual(midBurst[0].phase, .feedbackHit)
        XCTAssertGreaterThan(midBurst[0].intensity, 0.4)
        XCTAssertEqual(midBurst[1].phase, .feedbackPowerHit)
        XCTAssertGreaterThan(midBurst[1].intensity, 0.4)

        // Miss burst on lane 1 fades cleanly to .off after 0.15s.
        let missFeedback = [
            GlowFeedbackEvent(lane: 1, judgement: .miss, isPowerBonus: false, timestamp: 2.00)
        ]
        let missMid = TrackpadGlowCalculator.computeLaneCues(
            tiles: afterHitTiles,
            songTime: 2.06,
            difficulty: diff,
            recentFeedback: missFeedback
        )
        XCTAssertEqual(missMid[1].phase, .feedbackMiss)
        XCTAssertGreaterThan(missMid[1].intensity, 0.3)

        let afterFade = TrackpadGlowCalculator.computeLaneCues(
            tiles: afterHitTiles,
            songTime: 2.18,
            difficulty: diff,
            recentFeedback: missFeedback
        )
        XCTAssertEqual(afterFade[1], .off)

        // 5. Priority invariant: rapid next note entering hitWindow overrides fading feedbackHit.
        let rapidOverride = TrackpadGlowCalculator.computeLaneCues(
            tiles: afterHitTiles,
            songTime: 2.13, // within 0.10s of tLeftRapid (2.22), and within 0.15s of feedback (2.00)
            difficulty: diff,
            recentFeedback: feedback
        )
        XCTAssertEqual(rapidOverride[0].phase, .hitWindow)
        XCTAssertEqual(rapidOverride[0].intensity, 1.0)
    }

    // MARK: 8. Hover Suppression, No Phantom Force-Retrigger, Anti-Double-Penalty & Glow Spacing
    func testTouchHoverSuppressionNoForceRetriggerAndGlowReactionWindow() {
        var trigger = HybridTriggerEngine()

        // 1. Hover frames (StartInRange / HoverInRange) with zTotal = 0.4 must emit 0 taps.
        let h0 = TouchContactSample(fingerKey: 1, stage: Int32(PBMTStageStartInRange.rawValue), normalizedX: 0.25, normalizedY: 0.5, zTotal: 0.4, forceGrams: 0, timestamp: 1.000)
        let h1 = TouchContactSample(fingerKey: 1, stage: Int32(PBMTStageHoverInRange.rawValue), normalizedX: 0.25, normalizedY: 0.5, zTotal: 0.45, forceGrams: 0, timestamp: 1.010)
        XCTAssertTrue(trigger.processFrame(contacts: [h0], timestamp: 1.000, layout: .lanes2, curve: .linear).isEmpty)
        XCTAssertTrue(trigger.processFrame(contacts: [h1], timestamp: 1.010, layout: .lanes2, curve: .linear).isEmpty)

        // 2. Single firm tap ramping 30g at 6ms -> 180g at 35ms emits EXACTLY 1 tap (no force retrigger).
        let f0 = TouchContactSample(fingerKey: 2, stage: Int32(PBMTStageMakeTouch.rawValue), normalizedX: 0.25, normalizedY: 0.5, zTotal: 0.5, forceGrams: 20, timestamp: 1.100)
        let f1 = TouchContactSample(fingerKey: 2, stage: Int32(PBMTStageTouching.rawValue), normalizedX: 0.25, normalizedY: 0.5, zTotal: 0.7, forceGrams: 30, timestamp: 1.106)
        let f2 = TouchContactSample(fingerKey: 2, stage: Int32(PBMTStageTouching.rawValue), normalizedX: 0.25, normalizedY: 0.5, zTotal: 1.2, forceGrams: 180, timestamp: 1.135)
        let f3 = TouchContactSample(fingerKey: 2, stage: Int32(PBMTStageTouching.rawValue), normalizedX: 0.25, normalizedY: 0.5, zTotal: 1.3, forceGrams: 200, timestamp: 1.145)
        var emittedCount = 0
        emittedCount += trigger.processFrame(contacts: [f0], timestamp: 1.100, layout: .lanes2, curve: .linear).count
        emittedCount += trigger.processFrame(contacts: [f1], timestamp: 1.106, layout: .lanes2, curve: .linear).count
        emittedCount += trigger.processFrame(contacts: [f2], timestamp: 1.135, layout: .lanes2, curve: .linear).count
        emittedCount += trigger.processFrame(contacts: [f3], timestamp: 1.145, layout: .lanes2, curve: .linear).count
        XCTAssertEqual(emittedCount, 1, "One touch-down ramping to 200g must emit strictly 1 tap")

        // Release finger 2
        _ = trigger.processFrame(contacts: [], timestamp: 1.150, layout: .lanes2, curve: .linear)

        // 3. Bounce tap 40ms later (< 75ms debounce) is rejected; real tap 85ms later emits cleanly.
        let b0 = TouchContactSample(fingerKey: 3, stage: Int32(PBMTStageMakeTouch.rawValue), normalizedX: 0.25, normalizedY: 0.5, zTotal: 0.5, forceGrams: 30, timestamp: 1.140)
        let b1 = TouchContactSample(fingerKey: 3, stage: Int32(PBMTStageTouching.rawValue), normalizedX: 0.25, normalizedY: 0.5, zTotal: 0.6, forceGrams: 40, timestamp: 1.146)
        _ = trigger.processFrame(contacts: [b0], timestamp: 1.140, layout: .lanes2, curve: .linear)
        XCTAssertTrue(trigger.processFrame(contacts: [b1], timestamp: 1.146, layout: .lanes2, curve: .linear).isEmpty)
        _ = trigger.processFrame(contacts: [], timestamp: 1.155, layout: .lanes2, curve: .linear)

        let r0 = TouchContactSample(fingerKey: 4, stage: Int32(PBMTStageMakeTouch.rawValue), normalizedX: 0.25, normalizedY: 0.5, zTotal: 0.5, forceGrams: 30, timestamp: 1.190)
        let r1 = TouchContactSample(fingerKey: 4, stage: Int32(PBMTStageTouching.rawValue), normalizedX: 0.25, normalizedY: 0.5, zTotal: 0.6, forceGrams: 40, timestamp: 1.196)
        _ = trigger.processFrame(contacts: [r0], timestamp: 1.190, layout: .lanes2, curve: .linear)
        XCTAssertEqual(trigger.processFrame(contacts: [r1], timestamp: 1.196, layout: .lanes2, curve: .linear).count, 1)

        // 4. Glow reactive timing window, lead-in ignore, and anti-double-penalty after auto-miss.
        let engine = RhythmGameEngine(highScoreStore: nil)
        let chart = SongChart(
            id: "glow_test",
            title: "Glow Test",
            subtitle: "Unit",
            baseBPM: 120,
            totalBeats: 8,
            notes: [
                ChartNote(id: 1, beat: 0.0, lane4: 0, midiNote: 60),
                ChartNote(id: 2, beat: 2.0, lane4: 3, midiNote: 67)
            ]
        )
        engine.start(song: chart, difficulty: .medium, layout: .lanes2, suddenDeath: false, playMode: .trackpadGlow)
        XCTAssertEqual(engine.hearts, 8)

        // Lead-in tap (t = 0.50s) does NOT deduct a heart.
        let leadTap = engine.handleLaneTap(LaneTapEvent(lane: 0, velocity: 90, peakForceGrams: 40, timestamp: 0.50), atSongTime: 0.50)
        XCTAssertFalse(leadTap.isEmptyLanePenalty)
        XCTAssertEqual(engine.hearts, 8)

        // Tapping 280ms after White Flash onset (target + 0.18s) hits as GREAT!
        let t0 = engine.tiles[0].targetTime
        let reactiveHit = engine.handleLaneTap(LaneTapEvent(lane: 0, velocity: 90, peakForceGrams: 50, timestamp: t0 + 0.18), atSongTime: t0 + 0.18)
        XCTAssertEqual(reactiveHit.judgement, .great)
        XCTAssertNotNil(reactiveHit.midiNote)

        // Auto-miss note 2, then tap 50ms later -> NO second empty-lane heart penalty!
        let t1 = engine.tiles[1].targetTime
        let missUpdate = engine.advance(to: t1 + 0.40)
        XCTAssertEqual(missUpdate.autoMissedTiles.count, 1)
        XCTAssertEqual(engine.hearts, 7)

        let lateAfterMiss = engine.handleLaneTap(LaneTapEvent(lane: 1, velocity: 90, peakForceGrams: 50, timestamp: t1 + 0.45), atSongTime: t1 + 0.45)
        XCTAssertFalse(lateAfterMiss.isEmptyLanePenalty)
        XCTAssertEqual(engine.hearts, 7)

        // 5. Trackpad Glow timeline shaping enforces readable inter-note separation on all built-in songs.
        let minCross = SongLibrary.glowMinCrossSideGap(for: .medium)
        let minSame = SongLibrary.glowMinSameSideGap(for: .medium)
        for song in SongLibrary.allSongs where !song.isEndless {
            let timeline = SongLibrary.buildTimeline(for: song, difficulty: .medium, layout: .lanes2, playMode: .trackpadGlow)
            XCTAssertGreaterThan(timeline.count, 8)
            var lastByLane = [-10.0, -10.0]
            var lastAny = -10.0
            for tile in timeline {
                XCTAssertGreaterThanOrEqual(tile.targetTime - lastAny, minCross - 1e-3, "\(song.id) violated minCrossSideGap")
                XCTAssertGreaterThanOrEqual(tile.targetTime - lastByLane[tile.lane], minSame - 1e-3, "\(song.id) violated minSameSideGap")
                lastAny = tile.targetTime
                lastByLane[tile.lane] = tile.targetTime
            }
        }
    }

    // MARK: 9. Zen Mode Never Fails on Repeated Misses
    func testZenModeNeverFailsOnRepeatedMisses() {
        let notes = (0..<10).map { i in
            ChartNote(id: i + 1, beat: Double(i), lane4: i % 4, midiNote: UInt8(60 + (i % 7)))
        }
        let chart = SongChart(
            id: "zen_test",
            title: "Zen Test",
            subtitle: "Unit",
            baseBPM: 120,
            totalBeats: 12,
            notes: notes
        )

        let engine = RhythmGameEngine(highScoreStore: nil)
        // Passing suddenDeath: true alongside zenMode: true must keep Zen Mode active.
        engine.start(song: chart, difficulty: .medium, layout: .lanes4, suddenDeath: true, zenMode: true, playMode: .directScreen)
        XCTAssertTrue(engine.zenMode)
        XCTAssertFalse(engine.suddenDeath)

        let startHearts = engine.hearts
        let lastTarget = engine.tiles.last!.targetTime
        var sawComplete = false
        var t = 0.0
        while t <= lastTarget + 1.5 {
            t += 0.1
            let u = engine.advance(to: t)
            XCTAssertFalse(u.didFail, "Zen Mode must never fail on auto-miss")
            if u.didCompleteSong { sawComplete = true }

            // Fire extra empty-lane taps well after the final note auto-misses to confirm penalties don't fail Zen Mode.
            if abs(t - (lastTarget + 0.55)) < 0.05 || abs(t - (lastTarget + 0.90)) < 0.05 {
                _ = engine.handleLaneTap(LaneTapEvent(lane: 3, velocity: 80, peakForceGrams: 40, timestamp: t), atSongTime: t)
            }
        }

        XCTAssertFalse(engine.isFailed)
        XCTAssertTrue(engine.isFinished)
        XCTAssertTrue(sawComplete)
        XCTAssertGreaterThanOrEqual(engine.missCount, 12)
        XCTAssertEqual(engine.hearts, startHearts)
    }

    // MARK: 10. GameRuleMode & Multi-Song Scoreboard Persistence
    func testGameRuleModeAndScoreboardAggregation() {
        XCTAssertEqual(GameRuleMode.allCases, [.standard, .zen, .suddenDeath])
        XCTAssertEqual(GameRuleMode.zen.subtitle, "No game over")
        XCTAssertEqual(GameRuleMode.suddenDeath.displayName, "Sudden Death")

        let suiteName = "com.padbeats.scoreboard.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = HighScoreStore(defaults: defaults)

        store.saveIfBest(
            songID: "deck_the_halls",
            difficulty: .hard,
            layout: .lanes4,
            record: HighScoreRecord(score: 28450, rank: "S", accuracyPercent: 98.6, maxCombo: 64)
        )
        store.saveIfBest(
            songID: "fur_elise",
            difficulty: .hard,
            layout: .lanes4,
            record: HighScoreRecord(score: 19200, rank: "A", accuracyPercent: 93.4, maxCombo: 41)
        )
        // Worse score must not overwrite personal best
        let rejected = store.saveIfBest(
            songID: "deck_the_halls",
            difficulty: .hard,
            layout: .lanes4,
            record: HighScoreRecord(score: 10000, rank: "C", accuracyPercent: 70.0, maxCombo: 12)
        )
        XCTAssertFalse(rejected.isNewBest)
        XCTAssertEqual(store.load(songID: "deck_the_halls", difficulty: .hard, layout: .lanes4)?.score, 28450)
        XCTAssertEqual(store.load(songID: "fur_elise", difficulty: .hard, layout: .lanes4)?.rank, "A")
        XCTAssertNil(store.load(songID: "canon_in_d", difficulty: .hard, layout: .lanes4))
        XCTAssertNil(store.load(songID: "deck_the_halls", difficulty: .easy, layout: .lanes2))
    }
}
