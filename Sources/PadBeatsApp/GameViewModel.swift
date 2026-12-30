import AppKit
import CoreGraphics
import Foundation
import PadBeatsCore
import os

@MainActor
public final class GameViewModel: ObservableObject {
    public let songs: [SongChart] = SongLibrary.allSongs
    public let geometry: MacBookGeometry

    @Published public var playMode: PlayMode = .directScreen
    @Published public var phase: GamePhase = .launcher
    @Published public var isInFullScreen: Bool = false
    @Published public var selectedSongIndex: Int = 0
    @Published public var selectedDifficulty: Difficulty = .medium
    @Published public var laneLayout: LaneLayout = .lanes4
    @Published public var suddenDeath: Bool = false
    @Published public var zenMode: Bool = false
    @Published public var backingDrumsEnabled: Bool = true
    @Published public var hitHapticsEnabled: Bool = true
    @Published public var hapticBeatPulseEnabled: Bool = true
    @Published public var showDiagnosticsHUD: Bool = false

    public var ruleMode: GameRuleMode {
        get {
            if zenMode { return .zen }
            if suddenDeath { return .suddenDeath }
            return .standard
        }
        set {
            switch newValue {
            case .standard:
                zenMode = false
                suddenDeath = false
            case .zen:
                zenMode = true
                suddenDeath = false
            case .suddenDeath:
                zenMode = false
                suddenDeath = true
            }
        }
    }

    @Published public var posture: ViewerPosture
    @Published public var hasCompletedTour: Bool
    @Published public var isAccessibilityTrusted: Bool = false
    @Published public var isTrackpadLocked: Bool = false
    @Published public var statusMessage: String?

    // Hardware lid sensor state
    @Published public var lidSensorAvailable: Bool = false
    @Published public var liveLidAngleDegrees: Double = 60.0
    @Published public var lidTiltZone: LidTiltZone = .sensorUnavailable
    @Published public var isLidUpright: Bool = false
    @Published public var tiltSweetSpotHoldProgress: Double = 0.0
    @Published public var touchedCorners: Set<Int> = [] // 0=TL, 1=TR, 2=BL, 3=BR
    @Published public var verifiedGlowSides: Set<Int> = [] // 0=Left, 1=Right

    // Live gameplay & radar state (polled ONLY during active phases)
    @Published public var frameTick: Int = 0
    @Published public var activeContacts: [ActiveFingerVisual] = []
    @Published public var laneFlashIntensity: [Float] = [0, 0, 0, 0]
    @Published public var glowCues: [GlowLaneCue] = [.off, .off]
    @Published public var judgementPopups: [JudgementPopup] = []
    @Published public var score: Int = 0
    @Published public var combo: Int = 0
    @Published public var hearts: Int = 5
    @Published public var maxHearts: Int = 5
    @Published public var currentBPM: Double = 124.0
    @Published public var lastSummary: GameRunSummary?
    @Published public var diagnostics = DiagnosticsSnapshot()

    public var onRequestEnterFullscreen: (() -> Void)?
    public var onRequestExitFullscreen: (() -> Void)?

    public var projector: OpticalReflectionProjector {
        OpticalReflectionProjector(geometry: geometry, posture: posture)
    }

    public var selectedSong: SongChart {
        songs[max(0, min(songs.count - 1, selectedSongIndex))]
    }

    public var visibleTiles: [ActiveTile] {
        gameEngine.tiles
    }

    public var currentSongTime: Double {
        gameEngine.songTime
    }

    public var effectiveProjectionAngle: Double {
        lidSensorAvailable ? liveLidAngleDegrees : 60.0
    }

    private let displayInfo: BuiltInDisplayInfo
    private let multitouch = MultitouchManager()
    private let haptics = HapticEngine()
    private let audio = SamplerAudioEngine()
    private let lidSensor = LidAngleSensor()
    private let highScores = HighScoreStore()
    private lazy var capture = TrackpadCaptureManager(hapticEngine: haptics)
    private lazy var gameEngine = RhythmGameEngine(highScoreStore: highScores)

    private var preferredDirectLayout: LaneLayout = .lanes4
    private var settingsReturnPhase: GamePhase = .launcher
    private var previewTask: Task<Void, Never>?
    private var glowFeedbackEvents: [GlowFeedbackEvent] = []
    private var glowCheckAutoAdvanceAt: Double? = nil

    private var pendingFullscreenPhase: GamePhase?
    private var previousTiltZone: LidTiltZone = .sensorUnavailable
    private var lastTiltTickTime: Double = 0

    private var runStartMonotonicTime: Double = 0
    private var accumulatedPausedSeconds: Double = 0
    private var pauseStartedAt: Double = 0

    private var tapLock = os_unfair_lock_s()
    private var pendingLaneTaps: [LaneTapEvent] = []
    private var lastTapInfo: LaneTapEvent?

    private var activeTimer: Timer?
    private var idleStatusTimer: Timer?
    private var isStarted = false

    public init() {
        let (_, info) = BuiltInProjectionWindowController.locateBuiltInScreen()
        self.displayInfo = info
        self.geometry = MacBookGeometry.forDisplay(sizeMM: info.screenSizeMM)
        self.posture = ViewerPosture.loadSaved()
        self.hasCompletedTour = ViewerPosture.hasCompletedTour()
    }

    public func start() {
        guard !isStarted else { return }
        isStarted = true

        do {
            try audio.startLive(drumPreset: .sub808)
        } catch {
            statusMessage = "Audio start error: \(error.localizedDescription)"
        }

        lidSensor.start()
        multitouch.setLayout(laneLayout)
        multitouch.setVelocityCurve(.linear)
        multitouch.start()
        _ = haptics.open(actuator: multitouch.primaryActuatorRef)
        haptics.hitHapticsEnabled = hitHapticsEnabled

        capture.onLockStateChanged = { [weak self] locked in
            Task { @MainActor in
                guard let self else { return }
                self.isTrackpadLocked = locked
                if !locked && self.phase == .playing {
                    self.pauseSong()
                }
            }
        }

        multitouch.onLaneTap = { [weak self] tap in
            guard let self else { return }
            os_unfair_lock_lock(&self.tapLock)
            self.pendingLaneTaps.append(tap)
            self.lastTapInfo = tap
            os_unfair_lock_unlock(&self.tapLock)
        }

        isAccessibilityTrusted = capture.isAccessibilityTrusted
        syncLidSensor()
        updateDiagnostics()
        startIdleStatusTimer()
    }

    public func shutdown() {
        cancelSongPreview()
        stopActiveTimer()
        idleStatusTimer?.invalidate()
        idleStatusTimer = nil
        capture.unlockDrumMode()
        audio.stopAllNotes()
        haptics.close()
        multitouch.stop()
        lidSensor.stop()
        audio.stop()
        isStarted = false
    }

    // MARK: - User Journey Navigation

    public func openHome() {
        cancelSongPreview()
        phase = .launcher
    }

    public func openSongSelect() {
        cancelSongPreview()
        phase = .songSelect
    }

    public func openScoreboard() {
        cancelSongPreview()
        phase = .scoreboard
    }

    public func openSettings(from origin: GamePhase? = nil) {
        cancelSongPreview()
        if let origin, origin != .settings {
            settingsReturnPhase = origin
        } else if phase != .settings {
            settingsReturnPhase = phase
        }
        phase = .settings
    }

    public func closeSettings() {
        cancelSongPreview()
        phase = settingsReturnPhase
    }

    public func playSongFromScoreboard(_ songID: String, difficulty: Difficulty, layout: LaneLayout) {
        cancelSongPreview()
        if let idx = songs.firstIndex(where: { $0.id == songID }) {
            selectedSongIndex = idx
        }
        selectedDifficulty = difficulty
        if playMode == .directScreen {
            setLaneLayout(layout)
        }
        enterPlayFlow()
    }

    public func playNextTrackFromResults() {
        cancelSongPreview()
        selectedSongIndex = (selectedSongIndex + 1) % songs.count
        startSong()
    }

    public func setHitHapticsEnabled(_ enabled: Bool) {
        hitHapticsEnabled = enabled
        haptics.hitHapticsEnabled = enabled
    }

    public func resetTiltTourPreference() {
        hasCompletedTour = false
        ViewerPosture.setHasCompletedTour(false)
        statusMessage = "Tilt Tour reset — it will run the next time you play Trackpad Glow Mode."
    }

    // MARK: - 1-Bar Piano Preview

    public func previewSelectedSong() {
        cancelSongPreview()
        guard isStarted else { return }
        let song = selectedSong
        let bpm = max(72.0, min(160.0, song.baseBPM))
        let spb = 60.0 / bpm

        let sequence: [(midi: UInt8, delayBeats: Double)]
        if song.notes.isEmpty {
            // Endless motif preview (A-minor pentatonic)
            sequence = [(64, 0.0), (67, 0.5), (69, 1.0), (72, 1.5), (76, 2.0)]
        } else {
            let first = Array(song.notes.prefix(5))
            let baseBeat = first.first?.beat ?? 0.0
            sequence = first.map { ($0.midiNote, max(0.0, $0.beat - baseBeat)) }
        }

        previewTask = Task { [weak self] in
            var prevDelay = 0.0
            for item in sequence {
                if Task.isCancelled { return }
                let delta = max(0.0, item.delayBeats - prevDelay) * spb
                prevDelay = item.delayBeats
                if delta > 0.005 {
                    let ns = UInt64(delta * 1_000_000_000)
                    try? await Task.sleep(nanoseconds: ns)
                    if Task.isCancelled { return }
                }
                guard let self, self.phase == .songSelect else { return }
                self.audio.playPianoNote(midiNote: item.midi, velocity: 72, isPowerAccent: false)
            }
        }
    }

    public func cancelSongPreview() {
        previewTask?.cancel()
        previewTask = nil
    }

    // MARK: - Window & Fullscreen Lifecycle

    public func enterPlayFlow() {
        cancelSongPreview()
        if playMode == .trackpadGlow {
            enterFullscreenAndStartTour()
        } else {
            startSong()
        }
    }

    public func toggleWindowFullscreen() {
        if isInFullScreen {
            onRequestExitFullscreen?()
        } else {
            onRequestEnterFullscreen?()
        }
    }

    public func enterFullscreenAndStartTour() {
        if isInFullScreen {
            beginTiltTour()
        } else {
            pendingFullscreenPhase = .tourTilt
            onRequestEnterFullscreen?()
        }
    }

    public func enterFullscreenQuickPlay() {
        if isInFullScreen {
            startSong()
        } else {
            pendingFullscreenPhase = .playing
            onRequestEnterFullscreen?()
        }
    }

    public func exitToLauncher() {
        cancelSongPreview()
        pendingFullscreenPhase = nil
        glowCheckAutoAdvanceAt = nil
        stopActiveTimer()
        capture.unlockDrumMode()
        audio.stopAllNotes()
        activeContacts = []
        judgementPopups = []
        glowFeedbackEvents = []
        glowCues = [.off, .off]
        isTrackpadLocked = false
        phase = .songSelect
        if isInFullScreen && playMode == .trackpadGlow {
            onRequestExitFullscreen?()
        }
    }

    public func handleWindowFullScreenChanged(_ fullScreen: Bool) {
        isInFullScreen = fullScreen
        if fullScreen {
            if let next = pendingFullscreenPhase {
                pendingFullscreenPhase = nil
                if next == .playing {
                    startSong()
                } else {
                    beginTiltTour()
                }
            }
        } else {
            pendingFullscreenPhase = nil
            if playMode == .trackpadGlow && (phase == .playing || phase == .paused || phase == .results || phase == .tourTilt || phase == .tourCorners) {
                glowCheckAutoAdvanceAt = nil
                stopActiveTimer()
                capture.unlockDrumMode()
                audio.stopAllNotes()
                activeContacts = []
                judgementPopups = []
                glowFeedbackEvents = []
                glowCues = [.off, .off]
                isTrackpadLocked = false
                phase = .songSelect
            } else if playMode == .directScreen && phase == .playing {
                pauseSong()
            }
        }
    }

    // MARK: - Navigation & Settings

    public func setPlayMode(_ newMode: PlayMode) {
        guard playMode != newMode else { return }
        if playMode == .directScreen {
            preferredDirectLayout = laneLayout
        }
        playMode = newMode
        if newMode == .trackpadGlow {
            laneLayout = .lanes2
            multitouch.setLayout(.lanes2)
            laneFlashIntensity = [0, 0, 0, 0]
            glowCues = [.off, .off]
        } else {
            laneLayout = preferredDirectLayout
            multitouch.setLayout(preferredDirectLayout)
            laneFlashIntensity = [0, 0, 0, 0]
        }
    }

    public func togglePlayMode() {
        setPlayMode(playMode.toggled())
    }

    public func selectSong(at index: Int, preview: Bool = true) {
        let clamped = max(0, min(songs.count - 1, index))
        let changed = clamped != selectedSongIndex
        selectedSongIndex = clamped
        if preview && phase == .songSelect && changed {
            previewSelectedSong()
        }
    }

    public func selectNextSong() {
        selectedSongIndex = (selectedSongIndex + 1) % songs.count
        if phase == .songSelect { previewSelectedSong() }
    }

    public func selectPreviousSong() {
        selectedSongIndex = (selectedSongIndex - 1 + songs.count) % songs.count
        if phase == .songSelect { previewSelectedSong() }
    }

    public func cycleDifficulty(forward: Bool) {
        let all = Difficulty.allCases
        guard let idx = all.firstIndex(of: selectedDifficulty) else { return }
        let next = (idx + (forward ? 1 : -1) + all.count) % all.count
        selectedDifficulty = all[next]
    }

    public func toggleLaneLayout() {
        setLaneLayout(laneLayout.toggled())
    }

    public func setLaneLayout(_ newLayout: LaneLayout) {
        if playMode == .trackpadGlow {
            if laneLayout != .lanes2 {
                laneLayout = .lanes2
                multitouch.setLayout(.lanes2)
                laneFlashIntensity = [0, 0, 0, 0]
            }
            return
        }
        guard laneLayout != newLayout else { return }
        laneLayout = newLayout
        preferredDirectLayout = newLayout
        multitouch.setLayout(laneLayout)
        laneFlashIntensity = [0, 0, 0, 0]
    }

    public func toggleZenMode() {
        zenMode.toggle()
        if zenMode {
            suddenDeath = false
        }
    }

    public func toggleSuddenDeath() {
        suddenDeath.toggle()
        if suddenDeath {
            zenMode = false
        }
    }

    public func toggleBackingDrums() {
        backingDrumsEnabled.toggle()
        gameEngine.backingDrumsEnabled = backingDrumsEnabled
    }

    public func highScore(for song: SongChart) -> HighScoreRecord? {
        highScores.load(songID: song.id, difficulty: selectedDifficulty, layout: laneLayout)
    }

    public func highScore(for song: SongChart, difficulty: Difficulty, layout: LaneLayout) -> HighScoreRecord? {
        highScores.load(songID: song.id, difficulty: difficulty, layout: layout)
    }

    public struct ScoreboardSummary: Sendable, Equatable {
        public var clearedCount: Int
        public var totalTracks: Int
        public var sRankCount: Int
        public var bestScore: Int
        public var maxCombo: Int
    }

    public func scoreboardSummary(difficulty: Difficulty, layout: LaneLayout) -> ScoreboardSummary {
        var cleared = 0
        var sRanks = 0
        var best = 0
        var comboMax = 0
        for song in songs {
            if let rec = highScores.load(songID: song.id, difficulty: difficulty, layout: layout) {
                cleared += 1
                if rec.rank == "S" { sRanks += 1 }
                best = max(best, rec.score)
                comboMax = max(comboMax, rec.maxCombo)
            }
        }
        return ScoreboardSummary(
            clearedCount: cleared,
            totalTracks: songs.count,
            sRankCount: sRanks,
            bestScore: best,
            maxCombo: comboMax
        )
    }

    public func grantAccessibilityPermission() {
        // Exit fullscreen first so System Settings always opens clearly in front!
        if isInFullScreen {
            exitToLauncher()
        }
        capture.promptForAccessibilityPermission()
        statusMessage = "Opened System Settings → Privacy & Security → Accessibility. Toggle PadBeats ON."
        isAccessibilityTrusted = capture.isAccessibilityTrusted
    }

    public func revealAppInFinder() {
        capture.revealAppInFinder()
    }

    // MARK: - Guided Setup Tour

    public func beginTiltTour() {
        capture.unlockDrumMode()
        audio.stopAllNotes()
        tiltSweetSpotHoldProgress = 0.0
        previousTiltZone = lidTiltZone
        lastTiltTickTime = CFAbsoluteTimeGetCurrent()
        phase = .tourTilt
        startActiveTimer(hz: 30.0)
    }

    public func advanceToCornerCheck() {
        haptics.fireTileHit(velocity: 112, judgement: .perfect, isPowerBonus: true)
        touchedCorners = []
        verifiedGlowSides = []
        glowCheckAutoAdvanceAt = nil
        glowCues = [.off, .off]
        glowFeedbackEvents = []
        activeContacts = []
        multitouch.resetTriggers()
        drainPendingTaps()
        phase = .tourCorners
        startActiveTimer(hz: 60.0)
    }

    public func adjustPosture(dHeightMM: Double = 0, dDistanceMM: Double = 0) {
        var next = posture
        next.eyeHeightMM += dHeightMM
        next.eyeDistanceMM += dDistanceMM
        posture = next.clamped()
        posture.save()
    }

    public func resetPosture() {
        posture = ViewerPosture()
        posture.save()
    }

    public func finishTourAndPlay() {
        posture.save()
        hasCompletedTour = true
        ViewerPosture.setHasCompletedTour(true)
        startSong()
    }

    // MARK: - Gameplay Lifecycle

    public func startSong() {
        cancelSongPreview()
        lastSummary = nil
        judgementPopups = []
        glowFeedbackEvents = []
        glowCues = [.off, .off]
        laneFlashIntensity = [0, 0, 0, 0]
        activeContacts = []
        glowCheckAutoAdvanceAt = nil

        gameEngine.backingDrumsEnabled = backingDrumsEnabled
        gameEngine.start(
            song: selectedSong,
            difficulty: selectedDifficulty,
            layout: laneLayout,
            suddenDeath: suddenDeath,
            zenMode: zenMode,
            playMode: playMode
        )

        score = 0
        combo = 0
        hearts = gameEngine.hearts
        maxHearts = gameEngine.maxHearts
        currentBPM = gameEngine.currentBPM

        runStartMonotonicTime = CFAbsoluteTimeGetCurrent()
        accumulatedPausedSeconds = 0
        drainPendingTaps()
        multitouch.resetTriggers()

        phase = .playing
        capture.lockDrumMode()
        isTrackpadLocked = capture.isLocked
        startActiveTimer(hz: 120.0)
    }

    public func pauseSong() {
        guard phase == .playing else { return }
        pauseStartedAt = CFAbsoluteTimeGetCurrent()
        phase = .paused
        stopActiveTimer()
        capture.unlockDrumMode()
        audio.stopAllNotes()
        isTrackpadLocked = false
    }

    public func resumeSong() {
        guard phase == .paused else { return }
        accumulatedPausedSeconds += max(0.0, CFAbsoluteTimeGetCurrent() - pauseStartedAt)
        drainPendingTaps()
        multitouch.resetTriggers()
        phase = .playing
        capture.lockDrumMode()
        isTrackpadLocked = capture.isLocked
        startActiveTimer(hz: 120.0)
    }

    public func handleDirectLaneClick(_ lane: Int) {
        guard phase == .playing else { return }
        let tap = LaneTapEvent(lane: lane, velocity: 98, peakForceGrams: 0, timestamp: currentSongTime)
        processGameplayTap(tap, songNow: currentSongTime)
    }

    // MARK: - Keyboard Routing

    public func handleKeyDown(keyCode: UInt16, characters: String?) -> Bool {
        let ch = characters?.lowercased() ?? ""

        if ch == "d" && phase != .playing {
            showDiagnosticsHUD.toggle()
            if showDiagnosticsHUD { updateDiagnostics() }
            return true
        }
        if ch == "b" {
            toggleBackingDrums()
            return true
        }

        switch phase {
        case .launcher:
            switch keyCode {
            case 49, 36, 76: openSongSelect(); return true
            default: break
            }
            if ch == "l" { openScoreboard(); return true }
            if ch == "," { openSettings(from: .launcher); return true }
            return false

        case .songSelect:
            switch keyCode {
            case 126: selectPreviousSong(); return true
            case 125: selectNextSong(); return true
            case 123: cycleDifficulty(forward: false); return true
            case 124: cycleDifficulty(forward: true); return true
            case 49, 36, 76: enterPlayFlow(); return true
            case 53: openHome(); return true
            default: break
            }
            if ch == "m" { togglePlayMode(); return true }
            if ch == "g" { toggleLaneLayout(); return true }
            if ch == "z" { toggleZenMode(); return true }
            if ch == "s" { toggleSuddenDeath(); return true }
            if ch == "l" { openScoreboard(); return true }
            if ch == "," { openSettings(from: .songSelect); return true }
            return false

        case .scoreboard:
            if keyCode == 53 { openHome(); return true }
            if ch == "," { openSettings(from: .scoreboard); return true }
            return false

        case .settings:
            if keyCode == 53 { closeSettings(); return true }
            if ch == "m" { togglePlayMode(); return true }
            if ch == "g" { toggleLaneLayout(); return true }
            if ch == "z" { toggleZenMode(); return true }
            if ch == "s" { toggleSuddenDeath(); return true }
            return false

        case .tourTilt:
            switch keyCode {
            case 49, 36, 76: advanceToCornerCheck(); return true
            case 53: exitToLauncher(); return true
            default: return false
            }

        case .tourCorners:
            switch keyCode {
            case 126: adjustPosture(dHeightMM: 20.0); return true
            case 125: adjustPosture(dHeightMM: -20.0); return true
            case 123: adjustPosture(dDistanceMM: -25.0); return true
            case 124: adjustPosture(dDistanceMM: 25.0); return true
            case 49, 36, 76: finishTourAndPlay(); return true
            case 53: exitToLauncher(); return true
            default: break
            }
            if ch == "g" { toggleLaneLayout(); return true }
            if ch == "r" { resetPosture(); return true }
            return false

        case .playing:
            if keyCode == 53 {
                pauseSong()
                return true
            }
            if ch == "1" { handleDirectLaneClick(0); return true }
            if ch == "2" { handleDirectLaneClick(1); return true }
            if ch == "3" && laneLayout == .lanes4 { handleDirectLaneClick(2); return true }
            if ch == "4" && laneLayout == .lanes4 { handleDirectLaneClick(3); return true }
            return false

        case .paused:
            switch keyCode {
            case 49, 36, 76: resumeSong(); return true
            case 53: exitToLauncher(); return true
            default: break
            }
            if ch == "r" { startSong(); return true }
            if ch == "t" && playMode == .trackpadGlow { beginTiltTour(); return true }
            if ch == "g" { toggleLaneLayout(); return true }
            return false

        case .results:
            switch keyCode {
            case 49, 36, 76: startSong(); return true
            case 126: selectPreviousSong(); return true
            case 125: selectNextSong(); return true
            case 53: exitToLauncher(); return true
            default: break
            }
            if ch == "t" && playMode == .trackpadGlow { beginTiltTour(); return true }
            return false
        }
    }

    // MARK: - Timers & Loops

    private func startActiveTimer(hz: Double) {
        stopActiveTimer()
        let timer = Timer(timeInterval: 1.0 / hz, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.activeTick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        activeTimer = timer
    }

    private func stopActiveTimer() {
        activeTimer?.invalidate()
        activeTimer = nil
    }

    private var idleTickCount: Int = 0

    private func startIdleStatusTimer() {
        idleStatusTimer?.invalidate()
        idleTickCount = 0
        let timer = Timer(timeInterval: 0.15, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.idleTickCount &+= 1
                if self.idleTickCount % 4 == 0 {
                    let trusted = self.capture.isAccessibilityTrusted
                    if trusted != self.isAccessibilityTrusted {
                        self.isAccessibilityTrusted = trusted
                        if trusted {
                            self.capture.upgradeTapIfTrustedWhileLocked()
                            self.statusMessage = nil
                        }
                    }
                    if self.showDiagnosticsHUD {
                        self.updateDiagnostics()
                    }
                }
                if self.phase != .playing && self.phase != .tourTilt && self.phase != .tourCorners {
                    self.syncLidSensor()
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        idleStatusTimer = timer
    }

    private func syncLidSensor() {
        let snap = lidSensor.snapshot()
        if snap.available != lidSensorAvailable {
            lidSensorAvailable = snap.available
        }
        if let smoothed = snap.smoothedAngle, abs(smoothed - liveLidAngleDegrees) > 0.25 {
            liveLidAngleDegrees = smoothed
        }
        if snap.zone != lidTiltZone {
            lidTiltZone = snap.zone
        }
        let nextUpright = LidTiltClassifier.isLidUprightForDirectReading(
            angle: snap.available ? snap.smoothedAngle : nil,
            previousUpright: isLidUpright
        )
        if nextUpright != isLidUpright {
            isLidUpright = nextUpright
        }
    }

    private func activeTick() {
        syncLidSensor()

        if phase == .tourTilt {
            let now = CFAbsoluteTimeGetCurrent()
            let dt = max(0.0, min(0.1, now - lastTiltTickTime))
            lastTiltTickTime = now

            if lidTiltZone == .inSweetSpot {
                if previousTiltZone != .inSweetSpot {
                    haptics.fireTileHit(velocity: 88, judgement: .perfect, isPowerBonus: false)
                }
                tiltSweetSpotHoldProgress = min(1.0, tiltSweetSpotHoldProgress + dt / 0.80)
                if tiltSweetSpotHoldProgress >= 1.0 {
                    advanceToCornerCheck()
                    return
                }
            } else {
                tiltSweetSpotHoldProgress = max(0.0, tiltSweetSpotHoldProgress - dt * 2.0)
            }
            previousTiltZone = lidTiltZone
            if showDiagnosticsHUD { updateDiagnostics() }
            return
        }

        let contacts = multitouch.snapshotActiveContacts()
        if contacts != activeContacts {
            activeContacts = contacts
        }

        if phase == .tourCorners {
            if playMode == .trackpadGlow {
                let taps = drainPendingTaps()
                for tap in taps {
                    let side = (tap.lane == 0 || tap.lane == 1) ? tap.lane : (tap.lane < 2 ? 0 : 1)
                    if !verifiedGlowSides.contains(side) {
                        verifiedGlowSides.insert(side)
                    }
                    audio.playPianoNote(midiNote: side == 0 ? 60 : 67, velocity: max(84, tap.velocity))
                    haptics.fireTileHit(velocity: max(90, tap.velocity), judgement: .perfect, isPowerBonus: false)
                    if side < laneFlashIntensity.count {
                        laneFlashIntensity[side] = 1.0
                    }
                }
                if verifiedGlowSides.count == 2 && glowCheckAutoAdvanceAt == nil {
                    glowCheckAutoAdvanceAt = CFAbsoluteTimeGetCurrent() + 0.45
                }
                if let deadline = glowCheckAutoAdvanceAt, CFAbsoluteTimeGetCurrent() >= deadline {
                    glowCheckAutoAdvanceAt = nil
                    finishTourAndPlay()
                    return
                }
                decayLaneFlashes()
                frameTick &+= 1
                if showDiagnosticsHUD { updateDiagnostics() }
                return
            }

            for finger in contacts {
                let isLeft = finger.normalizedX < 0.30
                let isRight = finger.normalizedX > 0.70
                let isHingeTop = finger.normalizedY > 0.70
                let isPalmBottom = finger.normalizedY < 0.30

                var cornerID: Int?
                if isLeft && isHingeTop { cornerID = 0 }
                else if isRight && isHingeTop { cornerID = 1 }
                else if isLeft && isPalmBottom { cornerID = 2 }
                else if isRight && isPalmBottom { cornerID = 3 }

                if let c = cornerID, !touchedCorners.contains(c) {
                    touchedCorners.insert(c)
                    haptics.fireTileHit(velocity: 108, judgement: .perfect, isPowerBonus: false)
                }
            }

            let taps = drainPendingTaps()
            for tap in taps {
                if tap.lane >= 0 && tap.lane < laneFlashIntensity.count {
                    laneFlashIntensity[tap.lane] = 0.85
                }
            }
            decayLaneFlashes()
            frameTick &+= 1
            if showDiagnosticsHUD { updateDiagnostics() }
            return
        }

        guard phase == .playing else { return }

        let songNow = max(0.0, CFAbsoluteTimeGetCurrent() - runStartMonotonicTime - accumulatedPausedSeconds)

        let taps = drainPendingTaps()
        for tap in taps {
            processGameplayTap(tap, songNow: songNow)
        }

        let update = gameEngine.advance(to: songNow)
        for missed in update.autoMissedTiles {
            audio.playMissThud()
            haptics.fireMissThud()
            glowFeedbackEvents.append(
                GlowFeedbackEvent(lane: missed.lane, judgement: .miss, isPowerBonus: false, timestamp: songNow)
            )
            pushJudgement(lane: missed.lane, text: "MISS", isPowerBonus: false, judgement: .miss, now: songNow)
        }
        for (drumVoice, vel) in update.backingDrums {
            audio.playBackingDrum(drumVoice, velocity: vel)
        }
        if update.didTriggerQuarterBeat && playMode == .trackpadGlow && hapticBeatPulseEnabled {
            haptics.fireSubtleBeatPulse(isDownbeat: update.isQuarterBeatDownbeat)
        }
        if let newBPM = update.didSpeedUpBPM {
            currentBPM = newBPM
            pushJudgement(lane: laneLayout.laneCount / 2, text: "\(Int(newBPM)) BPM!", isPowerBonus: true, judgement: .perfect, now: songNow)
        }

        glowFeedbackEvents.removeAll { songNow - $0.timestamp > 0.30 }
        if playMode == .trackpadGlow {
            let nextCues = TrackpadGlowCalculator.computeLaneCues(
                tiles: gameEngine.tiles,
                songTime: songNow,
                difficulty: selectedDifficulty,
                recentFeedback: glowFeedbackEvents,
                feedbackDurationSeconds: 0.15
            )
            if nextCues != glowCues {
                glowCues = nextCues
            }
        }

        if score != gameEngine.score { score = gameEngine.score }
        if combo != gameEngine.combo { combo = gameEngine.combo }
        if hearts != gameEngine.hearts { hearts = gameEngine.hearts }
        if currentBPM != gameEngine.currentBPM { currentBPM = gameEngine.currentBPM }
        decayLaneFlashes()
        judgementPopups.removeAll { songNow - $0.timestamp > 0.55 }
        frameTick &+= 1

        if showDiagnosticsHUD && (frameTick % 4 == 0) {
            updateDiagnostics()
        }

        if update.didFail || update.didCompleteSong || gameEngine.isFailed || gameEngine.isFinished {
            stopActiveTimer()
            capture.unlockDrumMode()
            isTrackpadLocked = false
            lastSummary = gameEngine.buildSummary(persistScore: true)
            phase = .results
        }
    }

    private func processGameplayTap(_ tap: LaneTapEvent, songNow: Double) {
        if tap.lane >= 0 && tap.lane < laneFlashIntensity.count {
            laneFlashIntensity[tap.lane] = max(laneFlashIntensity[tap.lane], 0.55 + Float(tap.velocity) / 280.0)
        }

        let outcome = gameEngine.handleLaneTap(tap, atSongTime: songNow)
        if let midiNote = outcome.midiNote {
            audio.playPianoNote(midiNote: midiNote, velocity: tap.velocity, isPowerAccent: outcome.isPowerBonus)
            haptics.fireTileHit(velocity: tap.velocity, judgement: outcome.judgement, isPowerBonus: outcome.isPowerBonus)
            glowFeedbackEvents.append(
                GlowFeedbackEvent(lane: outcome.lane, judgement: outcome.judgement, isPowerBonus: outcome.isPowerBonus, timestamp: songNow)
            )
            let label = outcome.isPowerBonus ? "POWER 2x!" : outcome.judgement.displayText
            pushJudgement(lane: outcome.lane, text: label, isPowerBonus: outcome.isPowerBonus, judgement: outcome.judgement, now: songNow)
        } else if outcome.isEmptyLanePenalty {
            audio.playMissThud()
            haptics.fireMissThud()
            glowFeedbackEvents.append(
                GlowFeedbackEvent(lane: outcome.lane, judgement: .miss, isPowerBonus: false, timestamp: songNow)
            )
            pushJudgement(lane: outcome.lane, text: "MISS", isPowerBonus: false, judgement: .miss, now: songNow)
        }
    }

    private func pushJudgement(lane: Int, text: String, isPowerBonus: Bool, judgement: HitJudgement, now: Double) {
        judgementPopups.append(
            JudgementPopup(lane: lane, text: text, isPowerBonus: isPowerBonus, judgement: judgement, timestamp: now)
        )
        if judgementPopups.count > 8 {
            judgementPopups.removeFirst(judgementPopups.count - 8)
        }
    }

    private func decayLaneFlashes() {
        let decay: Float = 0.85
        for i in 0..<laneFlashIntensity.count where laneFlashIntensity[i] > 0 {
            let next = laneFlashIntensity[i] * decay
            laneFlashIntensity[i] = next < 0.01 ? 0 : next
        }
    }

    @discardableResult
    private func drainPendingTaps() -> [LaneTapEvent] {
        os_unfair_lock_lock(&tapLock)
        if pendingLaneTaps.isEmpty {
            os_unfair_lock_unlock(&tapLock)
            return []
        }
        let copy = pendingLaneTaps
        pendingLaneTaps.removeAll(keepingCapacity: true)
        os_unfair_lock_unlock(&tapLock)
        return copy
    }

    private func updateDiagnostics() {
        os_unfair_lock_lock(&tapLock)
        let lastTap = lastTapInfo
        os_unfair_lock_unlock(&tapLock)

        diagnostics = DiagnosticsSnapshot(
            builtInDisplayFound: displayInfo.found,
            builtInDisplaySizePt: "\(Int(displayInfo.screenSizePt.width))×\(Int(displayInfo.screenSizePt.height))",
            lidSensorAvailable: lidSensorAvailable,
            liveLidAngleDegrees: lidSensorAvailable ? liveLidAngleDegrees : nil,
            isFrameworkAvailable: multitouch.isFrameworkAvailable,
            connectedDeviceCount: multitouch.connectedDeviceCount,
            hasForceTouch: multitouch.hasForceTouch,
            isActuatorOpen: haptics.isActuatorOpen,
            isAccessibilityTrusted: capture.isAccessibilityTrusted,
            isTrackpadLocked: capture.isLocked,
            activeContactCount: activeContacts.count,
            lastTapLane: lastTap?.lane,
            lastTapForceGrams: lastTap?.peakForceGrams,
            lastProcessingLatencyMs: lastTap?.processingLatencyMs,
            audioOutputLatencyMs: audio.audioOutputLatencyMs
        )
    }

    /// Headless hardware initialization check invoked via `--smoke-test`.
    public static func runSmokeTest() -> Int32 {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("padbeats-smoketest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let (_, dispInfo) = BuiltInProjectionWindowController.locateBuiltInScreen()
        let lidAngle = LidAngleSensor.readCurrentAngleDegreesOnce()
        let mt = MultitouchManager()
        let haptics = HapticEngine()
        let audio = SamplerAudioEngine(assetsDirectory: tempDir)

        var exitCode: Int32 = 0
        do {
            try audio.startLive(drumPreset: .sub808)
        } catch {
            fputs("Smoke test audio error: \(error)\n", stderr)
            exitCode = 1
        }

        mt.start()
        _ = haptics.open(actuator: mt.primaryActuatorRef)

        let snap = DiagnosticsSnapshot(
            builtInDisplayFound: dispInfo.found,
            builtInDisplaySizePt: "\(Int(dispInfo.screenSizePt.width))×\(Int(dispInfo.screenSizePt.height))",
            lidSensorAvailable: lidAngle != nil,
            liveLidAngleDegrees: lidAngle,
            isFrameworkAvailable: mt.isFrameworkAvailable,
            connectedDeviceCount: mt.connectedDeviceCount,
            hasForceTouch: mt.hasForceTouch,
            isActuatorOpen: haptics.isActuatorOpen,
            isAccessibilityTrusted: SystemEventTapAdapter().isAccessibilityTrusted,
            isTrackpadLocked: false,
            activeContactCount: mt.snapshotActiveContacts().count,
            lastTapLane: nil,
            lastTapForceGrams: nil,
            lastProcessingLatencyMs: nil,
            audioOutputLatencyMs: audio.audioOutputLatencyMs
        )

        haptics.setSystemForceClickSuppressed(false)
        haptics.close()
        mt.stop()
        audio.stop()

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(snap), let text = String(data: data, encoding: .utf8) {
            print(text)
        } else {
            fputs("Failed to encode DiagnosticsSnapshot\n", stderr)
            return 1
        }
        return exitCode
    }
}
