import Foundation

public final class HighScoreStore {
    private static let keyPrefix = "com.padbeats.highscore."
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load(songID: String, difficulty: Difficulty, layout: LaneLayout) -> HighScoreRecord? {
        let key = "\(Self.keyPrefix)\(songID).\(difficulty.rawValue).\(layout.rawValue)"
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(HighScoreRecord.self, from: data)
    }

    @discardableResult
    public func saveIfBest(
        songID: String,
        difficulty: Difficulty,
        layout: LaneLayout,
        record: HighScoreRecord
    ) -> (isNewBest: Bool, previousBest: Int) {
        let existing = load(songID: songID, difficulty: difficulty, layout: layout)
        let prevScore = existing?.score ?? 0
        guard record.score > prevScore else {
            return (false, prevScore)
        }
        let key = "\(Self.keyPrefix)\(songID).\(difficulty.rawValue).\(layout.rawValue)"
        if let data = try? JSONEncoder().encode(record) {
            defaults.set(data, forKey: key)
        }
        return (true, prevScore)
    }
}

public final class RhythmGameEngine {
    public struct FrameUpdate: Sendable {
        public var autoMissedTiles: [ActiveTile]
        public var backingDrums: [(DrumVoice, UInt8)]
        public var didCompleteSong: Bool
        public var didFail: Bool
        public var didSpeedUpBPM: Double?
        public var didTriggerQuarterBeat: Bool = false
        public var isQuarterBeatDownbeat: Bool = false

        public init(
            autoMissedTiles: [ActiveTile],
            backingDrums: [(DrumVoice, UInt8)],
            didCompleteSong: Bool,
            didFail: Bool,
            didSpeedUpBPM: Double?,
            didTriggerQuarterBeat: Bool = false,
            isQuarterBeatDownbeat: Bool = false
        ) {
            self.autoMissedTiles = autoMissedTiles
            self.backingDrums = backingDrums
            self.didCompleteSong = didCompleteSong
            self.didFail = didFail
            self.didSpeedUpBPM = didSpeedUpBPM
            self.didTriggerQuarterBeat = didTriggerQuarterBeat
            self.isQuarterBeatDownbeat = isQuarterBeatDownbeat
        }
    }

    public struct TapOutcome: Sendable, Equatable {
        public var judgement: HitJudgement
        public var isPowerBonus: Bool
        public var isEmptyLanePenalty: Bool
        public var midiNote: UInt8?
        public var pointsAwarded: Int
        public var lane: Int
        public var tileID: Int?
    }

    public static let goldForceThresholdGrams: Float = 100.0
    public static let goldVelocityFallback: UInt8 = 98

    public private(set) var song: SongChart = SongLibrary.allSongs[0]
    public private(set) var difficulty: Difficulty = .medium
    public private(set) var layout: LaneLayout = .lanes4
    public private(set) var playMode: PlayMode = .directScreen
    public private(set) var suddenDeath: Bool = false
    public private(set) var zenMode: Bool = false
    public var backingDrumsEnabled: Bool = true

    public private(set) var songTime: Double = 0.0
    public private(set) var currentBPM: Double = 124.0
    public private(set) var tiles: [ActiveTile] = []

    public private(set) var score: Int = 0
    public private(set) var combo: Int = 0
    public private(set) var maxCombo: Int = 0
    public private(set) var hearts: Int = 5
    public private(set) var maxHearts: Int = 5
    public private(set) var perfectCount: Int = 0
    public private(set) var greatCount: Int = 0
    public private(set) var missCount: Int = 0
    public private(set) var powerBonusCount: Int = 0

    public private(set) var isFinished: Bool = false
    public private(set) var isFailed: Bool = false

    private let highScoreStore: HighScoreStore?
    private var lastUpdateSongTime: Double = 0.0
    private var backingBeatPhase: Double = 0.0
    private var lastBackingHalfBeatIndex: Int = -1
    private var lastLeadInBeatIndex: Int = -99
    private var lastSuccessfulHitTime: Double = -10.0
    private var lastAutoMissTime: Double = -10.0
    private var lastEmptyPenaltyTime: Double = -10.0

    // Endless mode generator cursor
    private var endlessPhraseIndex: Int = 0
    private var endlessNextStartTime: Double = 0.0
    private var endlessNextID: Int = 1

    public init(highScoreStore: HighScoreStore? = HighScoreStore()) {
        self.highScoreStore = highScoreStore
    }

    public func start(
        song: SongChart,
        difficulty: Difficulty,
        layout: LaneLayout,
        suddenDeath: Bool,
        zenMode: Bool = false,
        playMode: PlayMode = .directScreen
    ) {
        self.song = song
        self.difficulty = difficulty
        self.layout = layout
        self.playMode = playMode
        self.zenMode = zenMode
        self.suddenDeath = zenMode ? false : suddenDeath
        self.songTime = 0.0
        self.lastUpdateSongTime = 0.0
        let bpmScale = playMode == .trackpadGlow
            ? difficulty.bpmMultiplier * SongLibrary.glowBPMScale(for: difficulty)
            : difficulty.bpmMultiplier
        self.currentBPM = song.baseBPM * bpmScale

        self.score = 0
        self.combo = 0
        self.maxCombo = 0
        self.maxHearts = self.suddenDeath ? 1 : (playMode == .trackpadGlow ? 8 : 5)
        self.hearts = maxHearts
        self.perfectCount = 0
        self.greatCount = 0
        self.missCount = 0
        self.powerBonusCount = 0
        self.isFinished = false
        self.isFailed = false

        self.backingBeatPhase = 0.0
        self.lastBackingHalfBeatIndex = -1
        self.lastLeadInBeatIndex = -99
        self.lastSuccessfulHitTime = -10.0
        self.lastAutoMissTime = -10.0
        self.lastEmptyPenaltyTime = -10.0

        if song.isEndless {
            self.tiles = []
            self.endlessPhraseIndex = 0
            self.endlessNextStartTime = SongLibrary.leadInSeconds
            self.endlessNextID = 1
            appendNextEndlessPhrase()
            appendNextEndlessPhrase()
        } else {
            self.tiles = SongLibrary.buildTimeline(
                for: song,
                difficulty: difficulty,
                layout: layout,
                playMode: playMode
            )
        }
    }

    @discardableResult
    public func advance(to newSongTime: Double) -> FrameUpdate {
        guard !isFinished && !isFailed else {
            return FrameUpdate(autoMissedTiles: [], backingDrums: [], didCompleteSong: false, didFail: false, didSpeedUpBPM: nil)
        }

        let dt = max(0.0, newSongTime - lastUpdateSongTime)
        lastUpdateSongTime = newSongTime
        songTime = newSongTime

        var autoMissed: [ActiveTile] = []
        var didFailNow = false

        // 1. Auto-miss expired tiles past the late Great timing window.
        let window = difficulty.timingWindow(for: playMode)
        let missDeadline = window.lateGreatSec + 0.01
        for i in 0..<tiles.count where tiles[i].state == .upcoming {
            if newSongTime - tiles[i].targetTime > missDeadline {
                tiles[i].state = .missed
                missCount += 1
                combo = 0
                lastAutoMissTime = newSongTime
                autoMissed.append(tiles[i])
                if !zenMode {
                    hearts = max(0, hearts - 1)
                    if hearts == 0 && !isFailed {
                        isFailed = true
                        didFailNow = true
                        break
                    }
                }
            } else if tiles[i].targetTime > newSongTime {
                break
            }
        }

        // 2. Synced backing drum groove & quarter-beat pulse tracking.
        var drumHits: [(DrumVoice, UInt8)] = []
        var didTriggerQuarterBeat = false
        var isQuarterBeatDownbeat = false

        if newSongTime < SongLibrary.leadInSeconds && newSongTime >= 0.05 {
            let spb = 60.0 / max(40.0, currentBPM)
            let leadBeat = Int(floor((newSongTime - SongLibrary.leadInSeconds) / spb))
            if lastLeadInBeatIndex == -99 && newSongTime < 0.08 {
                lastLeadInBeatIndex = leadBeat
            } else if leadBeat > lastLeadInBeatIndex {
                lastLeadInBeatIndex = leadBeat
                didTriggerQuarterBeat = true
                isQuarterBeatDownbeat = (leadBeat % 4 == 0)
                if backingDrumsEnabled {
                    drumHits.append((.closedHat, 58))
                }
            }
        } else if newSongTime >= SongLibrary.leadInSeconds {
            let effectiveDT = min(dt, newSongTime - SongLibrary.leadInSeconds)
            backingBeatPhase += max(0.0, effectiveDT) * (currentBPM / 60.0)
            let halfStep = Int(floor(backingBeatPhase * 2.0))
            if halfStep > lastBackingHalfBeatIndex {
                lastBackingHalfBeatIndex = halfStep
                if halfStep % 2 == 0 {
                    didTriggerQuarterBeat = true
                    isQuarterBeatDownbeat = (halfStep % 8 == 0)
                }
                if backingDrumsEnabled {
                    let stepInBar = halfStep % 8
                    if stepInBar == 0 || stepInBar == 4 {
                        drumHits.append((.kick, 96))
                        drumHits.append((.closedHat, 48))
                    } else if stepInBar == 2 || stepInBar == 6 {
                        drumHits.append((.snare, 72))
                        drumHits.append((.clap, 56))
                        drumHits.append((.closedHat, 54))
                    } else {
                        drumHits.append((.closedHat, 40))
                    }
                }
            }
        }

        // 3. Endless mode lookahead phrase generation & BPM acceleration every 8 bars (2 phrases).
        var speedUpBPM: Double?
        if song.isEndless && !isFailed {
            while endlessNextStartTime - newSongTime < 6.0 {
                let oldBPM = currentBPM
                appendNextEndlessPhrase()
                if currentBPM > oldBPM {
                    speedUpBPM = currentBPM
                }
            }
            // Trim far-behind resolved tiles so memory stays constant on long Endless runs.
            if tiles.count > 180 {
                let cutoff = newSongTime - 4.0
                tiles.removeAll { $0.state != .upcoming && $0.targetTime < cutoff }
            }
        }

        // 4. Completion check for curated charts.
        var didCompleteNow = false
        if !song.isEndless && !isFailed {
            let hasUpcoming = tiles.contains { $0.state == .upcoming }
            let lastTime = tiles.last?.targetTime ?? SongLibrary.leadInSeconds
            if !hasUpcoming && newSongTime >= lastTime + 1.0 {
                isFinished = true
                didCompleteNow = true
            }
        }

        return FrameUpdate(
            autoMissedTiles: autoMissed,
            backingDrums: drumHits,
            didCompleteSong: didCompleteNow,
            didFail: didFailNow,
            didSpeedUpBPM: speedUpBPM,
            didTriggerQuarterBeat: didTriggerQuarterBeat,
            isQuarterBeatDownbeat: isQuarterBeatDownbeat
        )
    }

    @discardableResult
    public func handleLaneTap(_ tap: LaneTapEvent, atSongTime overrideTime: Double? = nil) -> TapOutcome {
        let now = overrideTime ?? songTime
        guard !isFinished && !isFailed else {
            return TapOutcome(judgement: .miss, isPowerBonus: false, isEmptyLanePenalty: false, midiNote: nil, pointsAwarded: 0, lane: tap.lane, tileID: nil)
        }

        let window = difficulty.timingWindow(for: playMode)

        // Find the earliest upcoming tile in `tap.lane` inside the asymmetric Great timing window.
        var bestIndex: Int?
        var bestAbsDelta = Double.greatestFiniteMagnitude
        var bestSignedDelta = 0.0
        for i in 0..<tiles.count where tiles[i].state == .upcoming && tiles[i].lane == tap.lane {
            let signedDelta = now - tiles[i].targetTime
            let absDelta = abs(signedDelta)
            if signedDelta >= -window.earlyGreatSec && signedDelta <= window.lateGreatSec && absDelta < bestAbsDelta {
                bestAbsDelta = absDelta
                bestSignedDelta = signedDelta
                bestIndex = i
            }
            if tiles[i].targetTime - now > window.earlyGreatSec + 0.05 {
                break
            }
        }

        if let idx = bestIndex {
            let tile = tiles[idx]
            let isPerfect = bestSignedDelta >= -window.earlyPerfectSec && bestSignedDelta <= window.latePerfectSec
            let judgement: HitJudgement = isPerfect ? .perfect : .great
            let isPowerBonus = tile.kind == .goldAccent &&
                (tap.peakForceGrams >= Self.goldForceThresholdGrams || tap.velocity >= Self.goldVelocityFallback)

            combo += 1
            maxCombo = max(maxCombo, combo)
            if judgement == .perfect { perfectCount += 1 } else { greatCount += 1 }
            if isPowerBonus { powerBonusCount += 1 }

            let multiplier = min(4, 1 + combo / 10)
            let basePoints = judgement == .perfect ? 300 : 150
            let awarded = basePoints * multiplier * (isPowerBonus ? 2 : 1)
            score += awarded

            tiles[idx].state = .hit(judgement, isPowerBonus)
            lastSuccessfulHitTime = now

            return TapOutcome(
                judgement: judgement,
                isPowerBonus: isPowerBonus,
                isEmptyLanePenalty: false,
                midiNote: tile.midiNote,
                pointsAwarded: awarded,
                lane: tap.lane,
                tileID: tile.id
            )
        }

        // Ignore taps during the count-in before note 1 enters its early hit window.
        if now < SongLibrary.leadInSeconds - window.earlyGreatSec {
            return TapOutcome(judgement: .miss, isPowerBonus: false, isEmptyLanePenalty: false, midiNote: nil, pointsAwarded: 0, lane: tap.lane, tileID: nil)
        }

        // Empty-lane tap penalty with chord bounce grace, anti-double-penalty after auto-miss, & cooldown.
        if (now - lastSuccessfulHitTime) < 0.15 ||
           (now - lastAutoMissTime) < 0.32 ||
           (now - lastEmptyPenaltyTime) < 0.25 {
            return TapOutcome(judgement: .miss, isPowerBonus: false, isEmptyLanePenalty: false, midiNote: nil, pointsAwarded: 0, lane: tap.lane, tileID: nil)
        }

        lastEmptyPenaltyTime = now
        missCount += 1
        combo = 0
        if !zenMode {
            hearts = max(0, hearts - 1)
            if hearts == 0 {
                isFailed = true
            }
        }

        return TapOutcome(
            judgement: .miss,
            isPowerBonus: false,
            isEmptyLanePenalty: true,
            midiNote: nil,
            pointsAwarded: 0,
            lane: tap.lane,
            tileID: nil
        )
    }

    public func accuracyPercent() -> Double {
        let total = perfectCount + greatCount + missCount
        guard total > 0 else { return 100.0 }
        let weighted = Double(perfectCount) + Double(greatCount) * 0.65
        return (weighted / Double(total)) * 100.0
    }

    public func computeRank() -> String {
        let acc = accuracyPercent()
        if !isFailed && missCount == 0 && acc >= 95.0 { return "S" }
        if acc >= 88.0 { return "A" }
        if acc >= 75.0 { return "B" }
        return "C"
    }

    public func buildSummary(persistScore: Bool = true) -> GameRunSummary {
        let acc = accuracyPercent()
        let rank = computeRank()
        var isNewBest = false
        var prevBest = 0

        if persistScore, let store = highScoreStore {
            let rec = HighScoreRecord(score: score, rank: rank, accuracyPercent: acc, maxCombo: maxCombo)
            let result = store.saveIfBest(songID: song.id, difficulty: difficulty, layout: layout, record: rec)
            isNewBest = result.isNewBest
            prevBest = result.previousBest
        }

        return GameRunSummary(
            songTitle: song.title,
            difficulty: difficulty,
            layout: layout,
            score: score,
            maxCombo: maxCombo,
            accuracyPercent: acc,
            rank: rank,
            perfectCount: perfectCount,
            greatCount: greatCount,
            missCount: missCount,
            powerBonusCount: powerBonusCount,
            isFailed: isFailed,
            isNewHighScore: isNewBest,
            previousBestScore: prevBest
        )
    }

    private func appendNextEndlessPhrase() {
        // Ramp BPM +6 every 8 bars (every 2 four-bar phrases), capped at 184 BPM.
        if endlessPhraseIndex > 0 && endlessPhraseIndex % 2 == 0 {
            currentBPM = min(184.0, currentBPM + 6.0)
        }
        let generated = SongLibrary.generateEndlessPhrase(
            phraseIndex: endlessPhraseIndex,
            startTime: endlessNextStartTime,
            bpm: currentBPM,
            layout: layout,
            difficulty: difficulty,
            playMode: playMode,
            nextID: &endlessNextID
        )
        tiles.append(contentsOf: generated.tiles)
        endlessNextStartTime = generated.endTime
        endlessPhraseIndex += 1
    }
}
