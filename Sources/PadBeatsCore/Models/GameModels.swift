import CMultitouchSupport
import CoreGraphics
import Foundation

public enum PlayMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case trackpadGlow = "glow"
    case directScreen = "direct"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .trackpadGlow: return "Trackpad Glow (1×2)"
        case .directScreen: return "Direct Screen (1×4 / 1×2)"
        }
    }

    public var shortName: String {
        switch self {
        case .trackpadGlow: return "Trackpad Glow"
        case .directScreen: return "Direct Screen"
        }
    }

    public var summaryText: String {
        switch self {
        case .trackpadGlow:
            return "Tilt lid forward (50°–70°). Left Blue / Right Purple → White = Tap!"
        case .directScreen:
            return "Keep lid open normally. Razor-sharp 120 Hz Piano Tiles & Hit Line on screen while tapping trackpad."
        }
    }

    public func toggled() -> PlayMode {
        self == .trackpadGlow ? .directScreen : .trackpadGlow
    }
}

public enum LaneLayout: String, CaseIterable, Codable, Sendable, Identifiable {
    case lanes4 = "1x4"
    case lanes2 = "1x2"

    public var id: String { rawValue }

    public var laneCount: Int {
        switch self {
        case .lanes4: return 4
        case .lanes2: return 2
        }
    }

    public var displayName: String {
        switch self {
        case .lanes4: return "1×4"
        case .lanes2: return "1×2"
        }
    }

    public func toggled() -> LaneLayout {
        self == .lanes4 ? .lanes2 : .lanes4
    }

    /// Saturated high-contrast neon RGB accents designed to reflect cleanly off dark trackpad glass.
    public func laneColorRGB(for lane: Int) -> (r: Double, g: Double, b: Double) {
        switch self {
        case .lanes4:
            switch lane {
            case 0: return (0.000, 0.941, 1.000) // Electric cyan #00F0FF
            case 1: return (1.000, 0.180, 0.576) // Neon magenta #FF2E93
            case 2: return (0.000, 1.000, 0.616) // Hyper mint #00FF9D
            default: return (0.482, 0.380, 1.000) // Electric violet #7B61FF
            }
        case .lanes2:
            return lane == 0
                ? (0.000, 0.941, 1.000) // Cyan #00F0FF
                : (1.000, 0.180, 0.576) // Magenta #FF2E93
        }
    }
}

public enum Difficulty: String, CaseIterable, Codable, Sendable, Identifiable {
    case easy
    case medium
    case hard
    case insane

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .easy: return "Easy"
        case .medium: return "Medium"
        case .hard: return "Hard"
        case .insane: return "Insane"
        }
    }

    public var bpmMultiplier: Double {
        switch self {
        case .easy: return 0.82
        case .medium: return 1.00
        case .hard: return 1.16
        case .insane: return 1.32
        }
    }

    public var scrollDurationSeconds: Double {
        switch self {
        case .easy: return 2.10
        case .medium: return 1.75
        case .hard: return 1.45
        case .insane: return 1.22
        }
    }

    public var allowChords: Bool {
        self == .hard || self == .insane
    }

    /// Interval (in notes) for promoting phrase accents into Gold Accent Force Touch tiles. Zero disables gold tiles.
    public var goldAccentFrequency: Int {
        switch self {
        case .easy: return 0
        case .medium: return 8
        case .hard: return 6
        case .insane: return 4
        }
    }

    public var perfectWindowSec: Double {
        switch self {
        case .easy: return 0.075
        case .medium: return 0.065
        case .hard: return 0.058
        case .insane: return 0.052
        }
    }

    public var greatWindowSec: Double {
        switch self {
        case .easy: return 0.150
        case .medium: return 0.135
        case .hard: return 0.120
        case .insane: return 0.110
        }
    }

    public struct TimingWindow: Sendable, Equatable {
        public var earlyPerfectSec: Double
        public var latePerfectSec: Double
        public var earlyGreatSec: Double
        public var lateGreatSec: Double

        public init(
            earlyPerfectSec: Double,
            latePerfectSec: Double,
            earlyGreatSec: Double,
            lateGreatSec: Double
        ) {
            self.earlyPerfectSec = earlyPerfectSec
            self.latePerfectSec = latePerfectSec
            self.earlyGreatSec = earlyGreatSec
            self.lateGreatSec = lateGreatSec
        }
    }

    public func timingWindow(for playMode: PlayMode) -> TimingWindow {
        switch playMode {
        case .directScreen:
            return TimingWindow(
                earlyPerfectSec: perfectWindowSec,
                latePerfectSec: perfectWindowSec,
                earlyGreatSec: greatWindowSec,
                lateGreatSec: greatWindowSec
            )
        case .trackpadGlow:
            switch self {
            case .easy:
                return TimingWindow(earlyPerfectSec: 0.13, latePerfectSec: 0.20, earlyGreatSec: 0.22, lateGreatSec: 0.38)
            case .medium:
                return TimingWindow(earlyPerfectSec: 0.11, latePerfectSec: 0.17, earlyGreatSec: 0.19, lateGreatSec: 0.32)
            case .hard:
                return TimingWindow(earlyPerfectSec: 0.095, latePerfectSec: 0.145, earlyGreatSec: 0.16, lateGreatSec: 0.26)
            case .insane:
                return TimingWindow(earlyPerfectSec: 0.08, latePerfectSec: 0.12, earlyGreatSec: 0.14, lateGreatSec: 0.21)
            }
        }
    }
}

public enum TileKind: String, Codable, Sendable, Equatable {
    case normal
    case goldAccent
}

public enum HitJudgement: String, Codable, Sendable, Equatable {
    case perfect
    case great
    case miss

    public var displayText: String {
        switch self {
        case .perfect: return "PERFECT"
        case .great: return "GREAT"
        case .miss: return "MISS"
        }
    }
}

public enum TileState: Sendable, Equatable {
    case upcoming
    case hit(HitJudgement, Bool) // (judgement, isPowerBonus)
    case missed
}

public enum DrumVoice: Int, CaseIterable, Codable, Sendable, Identifiable {
    case kick = 0
    case snare = 1
    case closedHat = 2
    case clap = 3

    public var id: Int { rawValue }
}

public enum DrumKitPreset: String, CaseIterable, Codable, Sendable, Identifiable {
    case sub808 = "808_sub"
    case studioAcoustic = "studio_acoustic"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .sub808: return "808 Sub"
        case .studioAcoustic: return "Studio"
        }
    }
}

public enum VelocityCurve: String, CaseIterable, Codable, Sendable, Identifiable {
    case soft
    case linear
    case hard

    public var id: String { rawValue }

    public var exponent: Float {
        switch self {
        case .soft: return 0.65
        case .linear: return 1.0
        case .hard: return 1.45
        }
    }

    public func mapToVelocity(_ normalizedEnergy: Float) -> UInt8 {
        let clamped = max(0.0, min(1.0, normalizedEnergy))
        let curved = powf(clamped, exponent)
        let scaled = 22.0 + curved * 105.0
        return UInt8(max(1, min(127, Int(scaled.rounded()))))
    }
}

public struct ChartNote: Sendable, Equatable {
    public var id: Int
    public var beat: Double
    public var lane4: Int
    public var midiNote: UInt8
    public var kind: TileKind
    public var durationBeats: Double

    public init(
        id: Int,
        beat: Double,
        lane4: Int,
        midiNote: UInt8,
        kind: TileKind = .normal,
        durationBeats: Double = 0.45
    ) {
        self.id = id
        self.beat = beat
        self.lane4 = max(0, min(3, lane4))
        self.midiNote = midiNote
        self.kind = kind
        self.durationBeats = durationBeats
    }

    public func resolvedLane(for layout: LaneLayout) -> Int {
        layout == .lanes4 ? lane4 : (lane4 < 2 ? 0 : 1)
    }
}

public struct SongChart: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let baseBPM: Double
    public let totalBeats: Double
    public let isEndless: Bool
    public let notes: [ChartNote]

    public init(
        id: String,
        title: String,
        subtitle: String,
        baseBPM: Double,
        totalBeats: Double,
        isEndless: Bool = false,
        notes: [ChartNote]
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.baseBPM = baseBPM
        self.totalBeats = totalBeats
        self.isEndless = isEndless
        self.notes = notes
    }
}

public struct ActiveTile: Identifiable, Sendable, Equatable {
    public let id: Int
    public var lane: Int
    public var midiNote: UInt8
    public var targetTime: Double
    public var kind: TileKind
    public var durationSeconds: Double
    public var state: TileState

    public init(
        id: Int,
        lane: Int,
        midiNote: UInt8,
        targetTime: Double,
        kind: TileKind = .normal,
        durationSeconds: Double = 0.22,
        state: TileState = .upcoming
    ) {
        self.id = id
        self.lane = lane
        self.midiNote = midiNote
        self.targetTime = targetTime
        self.kind = kind
        self.durationSeconds = durationSeconds
        self.state = state
    }
}

public struct TouchContactSample: Sendable, Equatable {
    public var fingerKey: Int32
    public var stage: Int32
    public var normalizedX: Float
    public var normalizedY: Float
    public var zTotal: Float
    public var zDensity: Float
    public var majorRadiusMM: Float
    public var minorRadiusMM: Float
    public var forceGrams: Float
    public var timestamp: Double

    public init(
        fingerKey: Int32,
        stage: Int32,
        normalizedX: Float,
        normalizedY: Float,
        zTotal: Float,
        zDensity: Float = 0,
        majorRadiusMM: Float = 5.0,
        minorRadiusMM: Float = 4.0,
        forceGrams: Float = 0,
        timestamp: Double
    ) {
        self.fingerKey = fingerKey
        self.stage = stage
        self.normalizedX = normalizedX
        self.normalizedY = normalizedY
        self.zTotal = zTotal
        self.zDensity = zDensity
        self.majorRadiusMM = majorRadiusMM
        self.minorRadiusMM = minorRadiusMM
        self.forceGrams = forceGrams
        self.timestamp = timestamp
    }

    public init(raw: MTContactRaw, deviceIndex: Int32 = 0, timestampOverride: Double? = nil) {
        self.fingerKey = (deviceIndex << 8) | (raw.pathIndex & 0xFF)
        self.stage = raw.stage
        self.normalizedX = raw.normalizedX
        self.normalizedY = raw.normalizedY
        self.zTotal = raw.zTotal
        self.zDensity = raw.zDensity
        self.majorRadiusMM = raw.majorRadiusMM
        self.minorRadiusMM = raw.minorRadiusMM
        self.forceGrams = raw.forceGrams
        self.timestamp = timestampOverride ?? raw.timestamp
    }
}

public struct LaneTapEvent: Sendable, Equatable {
    public var lane: Int
    public var velocity: UInt8
    public var peakForceGrams: Float
    public var timestamp: Double
    public var processingLatencyMs: Double
    public var isForceRetrigger: Bool

    public init(
        lane: Int,
        velocity: UInt8,
        peakForceGrams: Float,
        timestamp: Double,
        processingLatencyMs: Double = 0,
        isForceRetrigger: Bool = false
    ) {
        self.lane = lane
        self.velocity = velocity
        self.peakForceGrams = peakForceGrams
        self.timestamp = timestamp
        self.processingLatencyMs = processingLatencyMs
        self.isForceRetrigger = isForceRetrigger
    }
}

public struct ActiveFingerVisual: Sendable, Equatable, Identifiable {
    public var id: Int32
    public var normalizedX: Float
    public var normalizedY: Float
    public var forceGrams: Float
    public var zTotal: Float
    public var laneIndex: Int?

    public init(
        id: Int32,
        normalizedX: Float,
        normalizedY: Float,
        forceGrams: Float,
        zTotal: Float,
        laneIndex: Int?
    ) {
        self.id = id
        self.normalizedX = normalizedX
        self.normalizedY = normalizedY
        self.forceGrams = forceGrams
        self.zTotal = zTotal
        self.laneIndex = laneIndex
    }
}

public struct ViewerPosture: Codable, Equatable, Sendable {
    public static let storageKey = "com.padbeats.viewerPosture.v1"
    public static let tourCompletedKey = "com.padbeats.hasCompletedTour.v1"

    public var eyeHeightMM: Double
    public var eyeDistanceMM: Double

    public init(eyeHeightMM: Double = 420.0, eyeDistanceMM: Double = 450.0) {
        self.eyeHeightMM = eyeHeightMM
        self.eyeDistanceMM = eyeDistanceMM
        self = self.clamped()
    }

    public func clamped() -> ViewerPosture {
        ViewerPosture(
            rawHeight: max(300.0, min(580.0, eyeHeightMM)),
            rawDistance: max(320.0, min(620.0, eyeDistanceMM))
        )
    }

    private init(rawHeight: Double, rawDistance: Double) {
        self.eyeHeightMM = rawHeight
        self.eyeDistanceMM = rawDistance
    }

    public static func loadSaved(defaults: UserDefaults = .standard) -> ViewerPosture {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(ViewerPosture.self, from: data) else {
            return ViewerPosture()
        }
        return decoded.clamped()
    }

    public func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self.clamped()) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }

    public static func hasCompletedTour(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: tourCompletedKey)
    }

    public static func setHasCompletedTour(_ completed: Bool, defaults: UserDefaults = .standard) {
        defaults.set(completed, forKey: tourCompletedKey)
    }
}

public enum LidTiltZone: String, Codable, Sendable, Equatable {
    case tooOpen
    case inSweetSpot
    case tooClosed
    case sensorUnavailable
}

public enum GameRuleMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case standard
    case zen
    case suddenDeath

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .standard: return "Standard"
        case .zen: return "Zen"
        case .suddenDeath: return "Sudden Death"
        }
    }

    public var subtitle: String {
        switch self {
        case .standard: return "5–8 hearts"
        case .zen: return "No game over"
        case .suddenDeath: return "1 miss ends run"
        }
    }
}

public enum GamePhase: String, Sendable, Equatable {
    case launcher      // Title / Launch Stage
    case songSelect    // Focused Track Picker
    case scoreboard    // Dedicated Personal Bests & Stats
    case settings      // Dedicated Preferences & How-to-Play
    case tourTilt
    case tourCorners
    case playing
    case paused
    case results
}

public struct JudgementPopup: Identifiable, Sendable, Equatable {
    public let id: UUID
    public var lane: Int
    public var text: String
    public var isPowerBonus: Bool
    public var judgement: HitJudgement
    public var timestamp: Double

    public init(
        id: UUID = UUID(),
        lane: Int,
        text: String,
        isPowerBonus: Bool,
        judgement: HitJudgement,
        timestamp: Double
    ) {
        self.id = id
        self.lane = lane
        self.text = text
        self.isPowerBonus = isPowerBonus
        self.judgement = judgement
        self.timestamp = timestamp
    }
}

public struct HighScoreRecord: Codable, Equatable, Sendable {
    public var score: Int
    public var rank: String
    public var accuracyPercent: Double
    public var maxCombo: Int

    public init(score: Int, rank: String, accuracyPercent: Double, maxCombo: Int) {
        self.score = score
        self.rank = rank
        self.accuracyPercent = accuracyPercent
        self.maxCombo = maxCombo
    }
}

public struct GameRunSummary: Sendable, Equatable {
    public var songTitle: String
    public var difficulty: Difficulty
    public var layout: LaneLayout
    public var score: Int
    public var maxCombo: Int
    public var accuracyPercent: Double
    public var rank: String
    public var perfectCount: Int
    public var greatCount: Int
    public var missCount: Int
    public var powerBonusCount: Int
    public var isFailed: Bool
    public var isNewHighScore: Bool
    public var previousBestScore: Int

    public init(
        songTitle: String,
        difficulty: Difficulty,
        layout: LaneLayout,
        score: Int,
        maxCombo: Int,
        accuracyPercent: Double,
        rank: String,
        perfectCount: Int,
        greatCount: Int,
        missCount: Int,
        powerBonusCount: Int,
        isFailed: Bool,
        isNewHighScore: Bool,
        previousBestScore: Int
    ) {
        self.songTitle = songTitle
        self.difficulty = difficulty
        self.layout = layout
        self.score = score
        self.maxCombo = maxCombo
        self.accuracyPercent = accuracyPercent
        self.rank = rank
        self.perfectCount = perfectCount
        self.greatCount = greatCount
        self.missCount = missCount
        self.powerBonusCount = powerBonusCount
        self.isFailed = isFailed
        self.isNewHighScore = isNewHighScore
        self.previousBestScore = previousBestScore
    }
}

public struct DiagnosticsSnapshot: Codable, Sendable, Equatable {
    public var builtInDisplayFound: Bool
    public var builtInDisplaySizePt: String
    public var lidSensorAvailable: Bool
    public var liveLidAngleDegrees: Double?
    public var isFrameworkAvailable: Bool
    public var connectedDeviceCount: Int
    public var hasForceTouch: Bool
    public var isActuatorOpen: Bool
    public var isAccessibilityTrusted: Bool
    public var isTrackpadLocked: Bool
    public var activeContactCount: Int
    public var lastTapLane: Int?
    public var lastTapForceGrams: Float?
    public var lastProcessingLatencyMs: Double?
    public var audioOutputLatencyMs: Double

    public init(
        builtInDisplayFound: Bool = false,
        builtInDisplaySizePt: String = "0x0",
        lidSensorAvailable: Bool = false,
        liveLidAngleDegrees: Double? = nil,
        isFrameworkAvailable: Bool = false,
        connectedDeviceCount: Int = 0,
        hasForceTouch: Bool = false,
        isActuatorOpen: Bool = false,
        isAccessibilityTrusted: Bool = false,
        isTrackpadLocked: Bool = false,
        activeContactCount: Int = 0,
        lastTapLane: Int? = nil,
        lastTapForceGrams: Float? = nil,
        lastProcessingLatencyMs: Double? = nil,
        audioOutputLatencyMs: Double = 0
    ) {
        self.builtInDisplayFound = builtInDisplayFound
        self.builtInDisplaySizePt = builtInDisplaySizePt
        self.lidSensorAvailable = lidSensorAvailable
        self.liveLidAngleDegrees = liveLidAngleDegrees
        self.isFrameworkAvailable = isFrameworkAvailable
        self.connectedDeviceCount = connectedDeviceCount
        self.hasForceTouch = hasForceTouch
        self.isActuatorOpen = isActuatorOpen
        self.isAccessibilityTrusted = isAccessibilityTrusted
        self.isTrackpadLocked = isTrackpadLocked
        self.activeContactCount = activeContactCount
        self.lastTapLane = lastTapLane
        self.lastTapForceGrams = lastTapForceGrams
        self.lastProcessingLatencyMs = lastProcessingLatencyMs
        self.audioOutputLatencyMs = audioOutputLatencyMs
    }
}
