import Foundation

public enum SongLibrary {
    public static let leadInSeconds: Double = 1.80

    public static let allSongs: [SongChart] = [
        deckTheHalls(),
        furElise(),
        odeToJoy(),
        canonInD(),
        neonSprintEndless()
    ]

    public static func glowBPMScale(for difficulty: Difficulty) -> Double {
        switch difficulty {
        case .easy: return 0.76
        case .medium: return 0.80
        case .hard: return 0.88
        case .insane: return 0.96
        }
    }

    public static func glowMinSameSideGap(for difficulty: Difficulty) -> Double {
        switch difficulty {
        case .easy: return 0.56
        case .medium: return 0.46
        case .hard: return 0.36
        case .insane: return 0.28
        }
    }

    public static func glowMinCrossSideGap(for difficulty: Difficulty) -> Double {
        switch difficulty {
        case .easy: return 0.34
        case .medium: return 0.26
        case .hard: return 0.20
        case .insane: return 0.16
        }
    }

    public static func buildTimeline(
        for chart: SongChart,
        difficulty: Difficulty,
        layout: LaneLayout,
        playMode: PlayMode = .directScreen
    ) -> [ActiveTile] {
        let bpmMultiplier = playMode == .trackpadGlow
            ? difficulty.bpmMultiplier * glowBPMScale(for: difficulty)
            : difficulty.bpmMultiplier
        let bpm = chart.baseBPM * bpmMultiplier
        let secondsPerBeat = 60.0 / bpm
        var result: [ActiveTile] = []
        result.reserveCapacity(chart.notes.count + 24)

        var nextID = 1
        var goldCounter = 0

        for note in chart.notes {
            let targetTime = leadInSeconds + note.beat * secondsPerBeat
            let lane = note.resolvedLane(for: layout)
            goldCounter += 1

            let isGold: Bool
            if note.kind == .goldAccent && difficulty.goldAccentFrequency > 0 {
                isGold = true
            } else if difficulty.goldAccentFrequency > 0 && goldCounter % difficulty.goldAccentFrequency == 0 {
                isGold = true
            } else {
                isGold = false
            }

            result.append(
                ActiveTile(
                    id: nextID,
                    lane: lane,
                    midiNote: note.midiNote,
                    targetTime: targetTime,
                    kind: isGold ? .goldAccent : .normal,
                    durationSeconds: max(0.16, note.durationBeats * secondsPerBeat)
                )
            )
            nextID += 1

            // Add tasteful 2-finger chord harmonies on Hard / Insane downbeats.
            if difficulty.allowChords && layout == .lanes4 && playMode == .directScreen {
                let isDownbeat = abs(note.beat.truncatingRemainder(dividingBy: 4.0)) < 0.01
                let isInsaneAccent = difficulty == .insane && abs(note.beat.truncatingRemainder(dividingBy: 2.0)) < 0.01 && note.beat > 0
                if (isDownbeat || isInsaneAccent) && note.beat > 0 {
                    let partnerLane = (lane + 2) % 4
                    result.append(
                        ActiveTile(
                            id: nextID,
                            lane: partnerLane,
                            midiNote: note.midiNote,
                            targetTime: targetTime,
                            kind: .normal,
                            durationSeconds: max(0.16, note.durationBeats * secondsPerBeat)
                        )
                    )
                    nextID += 1
                }
            }
        }

        let sorted = result.sorted {
            if abs($0.targetTime - $1.targetTime) < 1e-4 {
                return $0.lane < $1.lane
            }
            return $0.targetTime < $1.targetTime
        }

        guard playMode == .trackpadGlow else {
            return sorted
        }

        return shapeForTrackpadGlow(sorted, difficulty: difficulty)
    }

    private static func shapeForTrackpadGlow(
        _ sorted: [ActiveTile],
        difficulty: Difficulty
    ) -> [ActiveTile] {
        let minSame = glowMinSameSideGap(for: difficulty)
        let minCross = glowMinCrossSideGap(for: difficulty)

        var shaped: [ActiveTile] = []
        shaped.reserveCapacity(sorted.count)

        var lastTimeByLane: [Double] = [-10.0, -10.0]
        var lastOverallTime: Double = -10.0
        var lastLane: Int = -1
        var consecutiveSameLane: Int = 0

        for var tile in sorted {
            let t = tile.targetTime
            var lane = tile.lane < 1 ? 0 : 1

            // Skip overly rapid ornament notes that violate cross-side minimum gap.
            if t - lastOverallTime < minCross - 1e-4 {
                continue
            }

            let otherLane = 1 - lane
            let sameGap = t - lastTimeByLane[lane]
            let otherGap = t - lastTimeByLane[otherLane]
            let stackedSame = (lane == lastLane && consecutiveSameLane >= 2)

            // Flip to the opposite side if repeating would blur on frosted glass or stack 3+ times.
            if sameGap < minSame - 1e-4 || stackedSame {
                if otherGap >= minSame - 1e-4 {
                    lane = otherLane
                } else if sameGap < minSame - 1e-4 {
                    // Both sides are too close for distinct frosted-glass flashes — drop ornament.
                    continue
                }
            }

            tile.lane = lane
            shaped.append(tile)

            if lane == lastLane {
                consecutiveSameLane += 1
            } else {
                consecutiveSameLane = 1
                lastLane = lane
            }
            lastTimeByLane[lane] = t
            lastOverallTime = t
        }

        return shaped
    }

    public static func generateEndlessPhrase(
        phraseIndex: Int,
        startTime: Double,
        bpm: Double,
        layout: LaneLayout,
        difficulty: Difficulty,
        playMode: PlayMode = .directScreen,
        nextID: inout Int
    ) -> (tiles: [ActiveTile], endTime: Double) {
        let spb = 60.0 / bpm
        // Vibrant A-minor / C-major pentatonic riffs cycling every 4 bars (16 beats).
        let scale: [UInt8] = [57, 60, 62, 64, 67, 69, 72, 74, 76, 79]
        let patterns: [[(beat: Double, lane: Int, deg: Int)]] = [
            [
                (0.0, 0, 2), (0.5, 1, 4), (1.0, 2, 5), (1.5, 3, 6),
                (2.0, 2, 5), (2.5, 1, 4), (3.0, 0, 2), (3.5, 2, 4),
                (4.0, 1, 3), (4.5, 2, 5), (5.0, 3, 7), (5.5, 2, 6),
                (6.0, 1, 5), (6.5, 0, 3), (7.0, 2, 5), (7.5, 3, 8),
                (8.0, 0, 4), (8.5, 2, 6), (9.0, 1, 5), (9.5, 3, 7),
                (10.0, 2, 6), (10.5, 0, 4), (11.0, 1, 3), (11.5, 2, 5),
                (12.0, 3, 8), (12.5, 2, 7), (13.0, 1, 5), (13.5, 0, 4),
                (14.0, 1, 3), (14.5, 2, 4), (15.0, 3, 5), (15.5, 0, 2)
            ],
            [
                (0.0, 0, 0), (0.5, 0, 2), (1.0, 2, 5), (1.5, 1, 4),
                (2.0, 3, 7), (2.5, 2, 6), (3.0, 1, 4), (3.5, 0, 2),
                (4.0, 1, 3), (4.5, 3, 6), (5.0, 2, 5), (5.5, 0, 2),
                (6.0, 2, 4), (6.5, 3, 7), (7.0, 1, 5), (7.5, 2, 6),
                (8.0, 3, 8), (8.5, 1, 5), (9.0, 2, 6), (9.5, 0, 3),
                (10.0, 1, 4), (10.5, 2, 6), (11.0, 3, 8), (11.5, 1, 5),
                (12.0, 0, 2), (12.5, 2, 4), (13.0, 3, 6), (13.5, 2, 5),
                (14.0, 1, 4), (14.5, 0, 2), (15.0, 2, 4), (15.5, 3, 6)
            ]
        ]

        let pat = patterns[phraseIndex % patterns.count]
        var tiles: [ActiveTile] = []
        let densityFilter: (Int, Double) -> Bool = { idx, beat in
            switch difficulty {
            case .easy: return abs(beat.truncatingRemainder(dividingBy: 1.0)) < 0.01
            case .medium: return idx % 4 != 3
            case .hard, .insane: return true
            }
        }

        for (i, step) in pat.enumerated() where densityFilter(i, step.beat) {
            let shiftedDeg = (step.deg + (phraseIndex % 3)) % scale.count
            let lane = layout == .lanes4 ? step.lane : (step.lane < 2 ? 0 : 1)
            let isGold = difficulty.goldAccentFrequency > 0 && (i % (difficulty.goldAccentFrequency * 2) == 0)
            let targetTime = startTime + step.beat * spb
            tiles.append(
                ActiveTile(
                    id: nextID,
                    lane: lane,
                    midiNote: scale[shiftedDeg],
                    targetTime: targetTime,
                    kind: isGold ? .goldAccent : .normal,
                    durationSeconds: max(0.14, 0.40 * spb)
                )
            )
            nextID += 1

            if difficulty.allowChords && layout == .lanes4 && i % 8 == 0 && i > 0 {
                let partner = (lane + 2) % 4
                tiles.append(
                    ActiveTile(
                        id: nextID,
                        lane: partner,
                        midiNote: scale[max(0, shiftedDeg - 2)],
                        targetTime: targetTime,
                        kind: .normal,
                        durationSeconds: max(0.14, 0.40 * spb)
                    )
                )
                nextID += 1
            }
        }

        let finalTiles = playMode == .trackpadGlow
            ? shapeForTrackpadGlow(tiles, difficulty: difficulty)
            : tiles
        return (finalTiles, startTime + 16.0 * spb)
    }

    // MARK: - 1. Deck the Halls (F major — Frost Beat Finger Challenge tribute)
    private static func deckTheHalls() -> SongChart {
        let seq: [(Double, Int, UInt8, TileKind)] = [
            // "Deck the halls with boughs of holly"
            (0.0, 3, 72, .goldAccent), (1.0, 2, 70, .normal), (1.5, 1, 69, .normal), (2.0, 0, 67, .normal),
            (3.0, 0, 65, .normal), (4.0, 1, 67, .normal), (5.0, 2, 69, .normal), (6.0, 0, 65, .normal),
            // "Fa la la la la, la la la la"
            (7.0, 1, 67, .normal), (7.5, 2, 69, .normal), (8.0, 3, 70, .normal), (8.5, 1, 67, .normal),
            (9.0, 2, 69, .goldAccent), (10.0, 1, 67, .normal), (10.5, 0, 65, .normal), (11.0, 0, 64, .normal), (12.0, 1, 65, .normal),

            // Phrase 2 ("'Tis the season to be jolly")
            (14.0, 3, 72, .goldAccent), (15.0, 2, 70, .normal), (15.5, 1, 69, .normal), (16.0, 0, 67, .normal),
            (17.0, 0, 65, .normal), (18.0, 1, 67, .normal), (19.0, 2, 69, .normal), (20.0, 0, 65, .normal),
            (21.0, 1, 67, .normal), (21.5, 2, 69, .normal), (22.0, 3, 70, .normal), (22.5, 1, 67, .normal),
            (23.0, 2, 69, .normal), (24.0, 1, 67, .normal), (24.5, 0, 65, .normal), (25.0, 0, 64, .normal), (26.0, 1, 65, .goldAccent),

            // Bridge ("Don we now our gay apparel")
            (28.0, 0, 67, .normal), (29.0, 1, 69, .normal), (29.5, 2, 70, .normal), (30.0, 0, 67, .normal),
            (31.0, 1, 69, .normal), (32.0, 2, 70, .normal), (32.5, 3, 72, .normal), (33.0, 0, 67, .normal),
            (34.0, 1, 69, .normal), (34.5, 2, 71, .normal), (35.0, 3, 72, .goldAccent),
            (36.0, 2, 74, .normal), (36.5, 3, 76, .normal), (37.0, 3, 77, .normal),
            (38.0, 2, 76, .normal), (38.5, 1, 74, .normal), (39.0, 0, 72, .normal),

            // Finale ("Troll the ancient Yuletide carol")
            (40.0, 3, 72, .goldAccent), (41.0, 2, 70, .normal), (41.5, 1, 69, .normal), (42.0, 0, 67, .normal),
            (43.0, 0, 65, .normal), (44.0, 1, 67, .normal), (45.0, 2, 69, .normal), (46.0, 0, 65, .normal),
            (47.0, 3, 74, .normal), (47.5, 3, 74, .normal), (48.0, 3, 74, .normal), (48.5, 3, 74, .normal),
            (49.0, 2, 72, .goldAccent), (50.0, 1, 70, .normal), (50.5, 1, 69, .normal), (51.0, 0, 67, .normal), (52.0, 0, 65, .goldAccent),

            // Fast Encore Run
            (54.0, 3, 77, .normal), (54.5, 2, 74, .normal), (55.0, 1, 72, .normal), (55.5, 0, 70, .normal),
            (56.0, 1, 69, .normal), (56.5, 2, 70, .normal), (57.0, 3, 72, .normal), (57.5, 2, 74, .normal),
            (58.0, 3, 77, .goldAccent)
        ]
        return makeChart(
            id: "deck_the_halls",
            title: "Deck the Halls",
            subtitle: "Finger Challenge Tribute",
            baseBPM: 124,
            seq: seq
        )
    }

    // MARK: - 2. Für Elise (A minor — alternating finger speed)
    private static func furElise() -> SongChart {
        let seq: [(Double, Int, UInt8, TileKind)] = [
            (0.0, 3, 76, .normal), (0.5, 2, 75, .normal), (1.0, 3, 76, .normal), (1.5, 2, 75, .normal),
            (2.0, 3, 76, .goldAccent), (2.5, 1, 71, .normal), (3.0, 2, 74, .normal), (3.5, 1, 72, .normal),
            (4.0, 0, 69, .normal), (5.0, 0, 60, .normal), (5.5, 1, 64, .normal), (6.0, 2, 69, .normal),
            (6.5, 3, 71, .normal), (7.5, 0, 64, .normal), (8.0, 1, 68, .normal), (8.5, 2, 71, .normal),
            (9.0, 3, 72, .goldAccent),

            // Phrase 2
            (10.5, 0, 64, .normal), (11.0, 3, 76, .normal), (11.5, 2, 75, .normal), (12.0, 3, 76, .normal),
            (12.5, 2, 75, .normal), (13.0, 3, 76, .normal), (13.5, 1, 71, .normal), (14.0, 2, 74, .normal),
            (14.5, 1, 72, .normal), (15.0, 0, 69, .normal), (16.0, 0, 60, .normal), (16.5, 1, 64, .normal),
            (17.0, 2, 69, .normal), (17.5, 3, 71, .normal), (18.5, 1, 64, .normal), (19.0, 2, 72, .normal),
            (19.5, 1, 71, .normal), (20.0, 0, 69, .goldAccent),

            // B Section
            (21.5, 1, 71, .normal), (22.0, 2, 72, .normal), (22.5, 3, 74, .normal), (23.0, 3, 76, .goldAccent),
            (24.0, 0, 67, .normal), (24.5, 3, 77, .normal), (25.0, 2, 76, .normal), (25.5, 1, 74, .normal),
            (26.5, 0, 65, .normal), (27.0, 3, 76, .normal), (27.5, 2, 74, .normal), (28.0, 1, 72, .normal),
            (29.0, 0, 64, .normal), (29.5, 2, 74, .normal), (30.0, 1, 72, .normal), (30.5, 0, 71, .normal),

            // Reprise
            (32.0, 3, 76, .normal), (32.5, 2, 75, .normal), (33.0, 3, 76, .normal), (33.5, 2, 75, .normal),
            (34.0, 3, 76, .goldAccent), (34.5, 1, 71, .normal), (35.0, 2, 74, .normal), (35.5, 1, 72, .normal),
            (36.0, 0, 69, .normal), (37.0, 0, 60, .normal), (37.5, 1, 64, .normal), (38.0, 2, 69, .normal),
            (38.5, 3, 71, .normal), (39.5, 1, 64, .normal), (40.0, 2, 72, .normal), (40.5, 1, 71, .normal),
            (41.0, 0, 69, .goldAccent)
        ]
        return makeChart(
            id: "fur_elise",
            title: "Für Elise",
            subtitle: "Beethoven • Agility",
            baseBPM: 116,
            seq: seq
        )
    }

    // MARK: - 3. Ode to Joy (C major — warm-up & calibration melody)
    private static func odeToJoy() -> SongChart {
        let seq: [(Double, Int, UInt8, TileKind)] = [
            (0.0, 2, 64, .normal), (1.0, 2, 64, .normal), (2.0, 3, 65, .normal), (3.0, 3, 67, .goldAccent),
            (4.0, 3, 67, .normal), (5.0, 2, 65, .normal), (6.0, 1, 64, .normal), (7.0, 0, 62, .normal),
            (8.0, 0, 60, .normal), (9.0, 0, 60, .normal), (10.0, 1, 62, .normal), (11.0, 2, 64, .normal),
            (12.0, 2, 64, .goldAccent), (13.5, 1, 62, .normal), (14.0, 1, 62, .normal),

            (16.0, 2, 64, .normal), (17.0, 2, 64, .normal), (18.0, 3, 65, .normal), (19.0, 3, 67, .normal),
            (20.0, 3, 67, .goldAccent), (21.0, 2, 65, .normal), (22.0, 1, 64, .normal), (23.0, 0, 62, .normal),
            (24.0, 0, 60, .normal), (25.0, 0, 60, .normal), (26.0, 1, 62, .normal), (27.0, 2, 64, .normal),
            (28.0, 1, 62, .normal), (29.5, 0, 60, .normal), (30.0, 0, 60, .goldAccent),

            // Bridge
            (32.0, 1, 62, .normal), (33.0, 1, 62, .normal), (34.0, 2, 64, .normal), (35.0, 0, 60, .normal),
            (36.0, 1, 62, .normal), (37.0, 2, 64, .normal), (37.5, 3, 65, .normal), (38.0, 2, 64, .normal), (39.0, 0, 60, .normal),
            (40.0, 1, 62, .normal), (41.0, 2, 64, .normal), (41.5, 3, 65, .normal), (42.0, 2, 64, .normal), (43.0, 1, 62, .normal),
            (44.0, 0, 60, .normal), (45.0, 1, 62, .normal), (46.0, 3, 67, .goldAccent)
        ]
        return makeChart(
            id: "ode_to_joy",
            title: "Ode to Joy",
            subtitle: "Beethoven • Warm-Up",
            baseBPM: 118,
            seq: seq
        )
    }

    // MARK: - 4. Canon in D (Flowing arpeggios & runs)
    private static func canonInD() -> SongChart {
        let seq: [(Double, Int, UInt8, TileKind)] = [
            // Theme
            (0.0, 3, 78, .goldAccent), (2.0, 2, 76, .normal), (4.0, 1, 74, .normal), (6.0, 0, 73, .normal),
            (8.0, 0, 71, .normal), (10.0, 1, 69, .normal), (12.0, 2, 71, .normal), (14.0, 3, 73, .goldAccent),

            // Arpeggio variation
            (16.0, 3, 74, .normal), (16.5, 2, 69, .normal), (17.0, 1, 66, .normal), (17.5, 2, 69, .normal),
            (18.0, 3, 73, .normal), (18.5, 2, 69, .normal), (19.0, 0, 64, .normal), (19.5, 2, 69, .normal),
            (20.0, 2, 71, .normal), (20.5, 1, 66, .normal), (21.0, 0, 62, .normal), (21.5, 1, 66, .normal),
            (22.0, 1, 69, .normal), (22.5, 0, 61, .normal), (23.0, 2, 64, .normal), (23.5, 3, 69, .goldAccent),

            (24.0, 0, 67, .normal), (24.5, 1, 62, .normal), (25.0, 2, 71, .normal), (25.5, 3, 74, .normal),
            (26.0, 2, 69, .normal), (26.5, 1, 66, .normal), (27.0, 0, 62, .normal), (27.5, 2, 69, .normal),
            (28.0, 1, 67, .normal), (28.5, 2, 71, .normal), (29.0, 3, 74, .normal), (29.5, 2, 71, .normal),
            (30.0, 3, 73, .normal), (30.5, 2, 69, .normal), (31.0, 1, 64, .normal), (31.5, 3, 73, .normal),

            // Finale burst
            (32.0, 3, 78, .goldAccent), (32.5, 2, 76, .normal), (33.0, 1, 74, .normal), (33.5, 2, 76, .normal),
            (34.0, 3, 78, .normal), (34.5, 2, 74, .normal), (35.0, 0, 69, .normal), (35.5, 1, 71, .normal),
            (36.0, 2, 73, .normal), (36.5, 3, 74, .normal), (37.0, 2, 76, .normal), (37.5, 3, 78, .goldAccent),
            (38.5, 2, 74, .goldAccent)
        ]
        return makeChart(
            id: "canon_in_d",
            title: "Canon in D",
            subtitle: "Pachelbel • Arpeggio Flow",
            baseBPM: 108,
            seq: seq
        )
    }

    // MARK: - 5. Neon Finger Sprint (Endless procedural ramp)
    private static func neonSprintEndless() -> SongChart {
        SongChart(
            id: "neon_sprint",
            title: "Neon Finger Sprint",
            subtitle: "Endless • Speed Ramps Every 8 Bars",
            baseBPM: 112,
            totalBeats: 0,
            isEndless: true,
            notes: []
        )
    }

    private static func makeChart(
        id: String,
        title: String,
        subtitle: String,
        baseBPM: Double,
        seq: [(Double, Int, UInt8, TileKind)]
    ) -> SongChart {
        let notes = seq.enumerated().map { idx, item in
            ChartNote(id: idx + 1, beat: item.0, lane4: item.1, midiNote: item.2, kind: item.3)
        }
        let maxBeat = (seq.last?.0 ?? 0) + 4.0
        return SongChart(
            id: id,
            title: title,
            subtitle: subtitle,
            baseBPM: baseBPM,
            totalBeats: maxBeat,
            isEndless: false,
            notes: notes
        )
    }
}
