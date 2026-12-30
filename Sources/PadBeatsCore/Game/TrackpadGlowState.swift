import Foundation

public enum GlowLaneVisualPhase: String, Sendable, Equatable {
    case off
    case approaching
    case hitWindow
    case feedbackHit
    case feedbackPowerHit
    case feedbackMiss
}

public struct GlowLaneCue: Sendable, Equatable {
    public var phase: GlowLaneVisualPhase
    public var intensity: Double
    public var isGoldTile: Bool
    public var approachProgress: Double

    public static let off = GlowLaneCue(
        phase: .off,
        intensity: 0.0,
        isGoldTile: false,
        approachProgress: 0.0
    )

    public init(
        phase: GlowLaneVisualPhase,
        intensity: Double,
        isGoldTile: Bool,
        approachProgress: Double
    ) {
        self.phase = phase
        self.intensity = intensity
        self.isGoldTile = isGoldTile
        self.approachProgress = approachProgress
    }
}

public struct GlowFeedbackEvent: Sendable, Equatable {
    public var lane: Int
    public var judgement: HitJudgement
    public var isPowerBonus: Bool
    public var timestamp: Double

    public init(
        lane: Int,
        judgement: HitJudgement,
        isPowerBonus: Bool,
        timestamp: Double
    ) {
        self.lane = lane
        self.judgement = judgement
        self.isPowerBonus = isPowerBonus
        self.timestamp = timestamp
    }
}

public enum TrackpadGlowCalculator {
    public static func approachLeadSeconds(for difficulty: Difficulty) -> Double {
        switch difficulty {
        case .easy: return 0.72
        case .medium: return 0.62
        case .hard: return 0.54
        case .insane: return 0.46
        }
    }

    public static func hitWindowLeadSeconds(for difficulty: Difficulty) -> Double {
        0.10
    }

    public static func computeLaneCues(
        tiles: [ActiveTile],
        songTime: Double,
        difficulty: Difficulty,
        recentFeedback: [GlowFeedbackEvent],
        feedbackDurationSeconds: Double = 0.15
    ) -> [GlowLaneCue] {
        let approachLead = approachLeadSeconds(for: difficulty)
        let hitWindowLead = hitWindowLeadSeconds(for: difficulty)
        let window = difficulty.timingWindow(for: .trackpadGlow)
        // Golden Gameplay Invariant: whenever the panel is White, tapping that side is guaranteed to hit.
        let lateWindowEnd = -window.lateGreatSec

        var cues: [GlowLaneCue] = [.off, .off]

        for lane in 0..<2 {
            // Find the earliest upcoming tile for this lane (tiles are sorted by targetTime).
            let nextTile = tiles.first { $0.state == .upcoming && $0.lane == lane }
            let timeUntilHit = nextTile.map { $0.targetTime - songTime }

            // Priority 1: Active Hit Window — overrides any fading post-hit green flash.
            if let tile = nextTile,
               let delta = timeUntilHit,
               delta <= hitWindowLead && delta >= lateWindowEnd {
                cues[lane] = GlowLaneCue(
                    phase: .hitWindow,
                    intensity: 1.0,
                    isGoldTile: tile.kind == .goldAccent,
                    approachProgress: 1.0
                )
                continue
            }

            // Priority 2: Recent Feedback Burst.
            var latestFeedback: GlowFeedbackEvent?
            for event in recentFeedback where event.lane == lane {
                let age = songTime - event.timestamp
                if age >= 0.0 && age <= feedbackDurationSeconds {
                    if let current = latestFeedback {
                        if event.timestamp >= current.timestamp {
                            latestFeedback = event
                        }
                    } else {
                        latestFeedback = event
                    }
                }
            }

            if let event = latestFeedback {
                let age = songTime - event.timestamp
                let fade = max(0.0, 1.0 - (age / max(0.001, feedbackDurationSeconds)))
                if event.judgement == .miss {
                    cues[lane] = GlowLaneCue(
                        phase: .feedbackMiss,
                        intensity: 0.85 * fade,
                        isGoldTile: false,
                        approachProgress: 0.0
                    )
                } else if event.isPowerBonus {
                    cues[lane] = GlowLaneCue(
                        phase: .feedbackPowerHit,
                        intensity: 1.0 * fade,
                        isGoldTile: true,
                        approachProgress: 0.0
                    )
                } else {
                    cues[lane] = GlowLaneCue(
                        phase: .feedbackHit,
                        intensity: 0.95 * fade,
                        isGoldTile: false,
                        approachProgress: 0.0
                    )
                }
                continue
            }

            // Priority 3: Approach Charge.
            if let tile = nextTile,
               let delta = timeUntilHit,
               delta > hitWindowLead && delta <= approachLead {
                let span = max(0.05, approachLead - hitWindowLead)
                let p = max(0.0, min(1.0, 1.0 - (delta - hitWindowLead) / span))
                let intensity = 0.18 + 0.72 * (p * p)
                cues[lane] = GlowLaneCue(
                    phase: .approaching,
                    intensity: intensity,
                    isGoldTile: tile.kind == .goldAccent,
                    approachProgress: p
                )
                continue
            }

            // Priority 4: Idle (#000000 pure black).
            cues[lane] = .off
        }

        return cues
    }
}
