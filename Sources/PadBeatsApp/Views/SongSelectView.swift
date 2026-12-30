import PadBeatsCore
import SwiftUI

struct SongSelectView: View {
    @ObservedObject var viewModel: GameViewModel
    @State private var showGuidePopover: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            topBar

            HStack(spacing: 24) {
                trackListColumn
                    .frame(maxWidth: .infinity)

                heroTrackColumn
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if viewModel.showDiagnosticsHUD {
                DiagnosticsHUDView(viewModel: viewModel)
                    .padding(.horizontal, 28)
                    .padding(.bottom, 10)
            }

            bottomHintBar
        }
        .background(PadBeatsTheme.bgDeep)
        .preferredColorScheme(.dark)
    }

    private var topBar: some View {
        HStack {
            Button {
                viewModel.openHome()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.left")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Home")
                }
            }
            .buttonStyle(ArcadeGhostButtonStyle(cornerRadius: 8, verticalPadding: 7, horizontalPadding: 13))

            Spacer()

            HStack(spacing: 10) {
                // Clean compact Play Mode pill
                HStack(spacing: 2) {
                    modeSegment(.directScreen, label: "Direct Screen")
                    modeSegment(.trackpadGlow, label: "Trackpad Glow")
                }
                .padding(3)
                .background(PadBeatsTheme.bgSurface, in: Capsule())
                .overlay(
                    Capsule().strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1)
                )

                Button {
                    showGuidePopover.toggle()
                } label: {
                    Image(systemName: "questionmark")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 30, height: 30)
                        .foregroundStyle(PadBeatsTheme.textSecondary)
                        .background(PadBeatsTheme.bgSurface, in: Circle())
                        .overlay(Circle().strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showGuidePopover, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("How to Hit — \(viewModel.playMode.shortName)")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(PadBeatsTheme.textPrimary)
                        ModeHowToPlayPreview(playMode: viewModel.playMode)
                            .frame(width: 300)
                        Text(viewModel.playMode == .directScreen
                             ? "Keep the lid open normally and tap trackpad lanes 1–4 as tiles reach the white line."
                             : "Tilt the lid forward (50°–70°). When Left Blue or Right Purple snaps White, tap that half!")
                            .font(.system(size: 11))
                            .foregroundStyle(PadBeatsTheme.textSecondary)
                            .frame(width: 300, alignment: .leading)
                    }
                    .padding(14)
                    .background(PadBeatsTheme.bgSurface)
                }

                Button {
                    viewModel.openSettings(from: .songSelect)
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 30, height: 30)
                        .foregroundStyle(PadBeatsTheme.textSecondary)
                        .background(PadBeatsTheme.bgSurface, in: Circle())
                        .overlay(Circle().strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .help("Preferences")
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 20)
        .padding(.bottom, 8)
    }

    private func modeSegment(_ mode: PlayMode, label: String) -> some View {
        let active = viewModel.playMode == mode
        return Button {
            viewModel.setPlayMode(mode)
        } label: {
            Text(label)
                .font(.system(size: 12, weight: active ? .bold : .medium))
                .foregroundStyle(active ? PadBeatsTheme.bgDeep : PadBeatsTheme.textSecondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(active ? PadBeatsTheme.accent : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.14), value: active)
    }

    private var trackListColumn: some View {
        VStack(spacing: 10) {
            ForEach(Array(viewModel.songs.enumerated()), id: \.element.id) { index, song in
                let isSelected = index == viewModel.selectedSongIndex
                let best = viewModel.highScore(for: song)
                Button {
                    viewModel.selectSong(at: index, preview: true)
                } label: {
                    HStack(spacing: 14) {
                        TrackArtworkView(songID: song.id, cornerRadius: 8)
                            .frame(width: 46, height: 46)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(song.title)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(PadBeatsTheme.textPrimary)
                            Text(song.subtitle)
                                .font(.system(size: 12))
                                .foregroundStyle(PadBeatsTheme.textSecondary)
                        }

                        Spacer()

                        Text("\(Int(song.baseBPM)) BPM")
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .foregroundStyle(PadBeatsTheme.textMuted)

                        if let best {
                            rankCircle(best.rank)
                        } else {
                            Color.clear.frame(width: 28, height: 28)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(isSelected ? PadBeatsTheme.bgElevated : PadBeatsTheme.bgSurface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(
                                isSelected ? PadBeatsTheme.accent.opacity(0.85) : PadBeatsTheme.borderSubtle,
                                lineWidth: isSelected ? 1.4 : 1
                            )
                    )
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }

    private func rankCircle(_ rank: String) -> some View {
        let isS = rank == "S"
        let color = isS ? PadBeatsTheme.gold : PadBeatsTheme.textSecondary
        return Text(rank)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(color)
            .frame(width: 28, height: 28)
            .background(color.opacity(isS ? 0.14 : 0.10), in: Circle())
            .overlay(Circle().strokeBorder(color.opacity(isS ? 0.70 : 0.35), lineWidth: 1))
    }

    private var heroTrackColumn: some View {
        let song = viewModel.selectedSong
        let best = viewModel.highScore(for: song)
        let activeBPM = viewModel.playMode == .trackpadGlow
            ? Int((song.baseBPM * viewModel.selectedDifficulty.bpmMultiplier * SongLibrary.glowBPMScale(for: viewModel.selectedDifficulty)).rounded())
            : Int((song.baseBPM * viewModel.selectedDifficulty.bpmMultiplier).rounded())

        return VStack(spacing: 22) {
            Spacer(minLength: 8)

            TrackArtworkView(songID: song.id, cornerRadius: 18)
                .frame(width: 196, height: 196)
                .shadow(color: PadBeatsTheme.accent.opacity(0.10), radius: 24, y: 8)

            VStack(spacing: 6) {
                Text(song.title)
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(PadBeatsTheme.textPrimary)
                Text(song.subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(PadBeatsTheme.textSecondary)

                HStack(spacing: 12) {
                    Text("\(activeBPM) BPM")
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(PadBeatsTheme.accent)
                    if let best {
                        Text("•")
                            .foregroundStyle(PadBeatsTheme.textMuted)
                        Text("Rank \(best.rank)  \(best.score.formatted())")
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundStyle(best.rank == "S" ? PadBeatsTheme.gold : PadBeatsTheme.textPrimary)
                    }
                }
                .padding(.top, 2)
            }

            // Clean 4-pill Difficulty selector
            HStack(spacing: 4) {
                ForEach(Difficulty.allCases) { diff in
                    let active = diff == viewModel.selectedDifficulty
                    Button {
                        viewModel.selectedDifficulty = diff
                    } label: {
                        Text(diff.displayName)
                            .font(.system(size: 12, weight: active ? .bold : .medium))
                            .foregroundStyle(active ? PadBeatsTheme.bgDeep : PadBeatsTheme.textSecondary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 7)
                            .background(active ? PadBeatsTheme.textPrimary : Color.clear, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .animation(.easeOut(duration: 0.12), value: active)
                }
            }
            .padding(4)
            .background(PadBeatsTheme.bgDeep.opacity(0.65), in: Capsule())
            .overlay(Capsule().strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1))

            // Subtle rule indicator only when Zen or Sudden Death is active
            if viewModel.ruleMode != .standard {
                Button {
                    viewModel.openSettings(from: .songSelect)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: viewModel.zenMode ? "infinity" : "heart.slash.fill")
                            .font(.system(size: 10, weight: .bold))
                        Text(viewModel.zenMode ? "Zen Mode Active (No Game Over)" : "Sudden Death Active (1 Miss Ends)")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(viewModel.zenMode ? PadBeatsTheme.accent : PadBeatsTheme.danger)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background((viewModel.zenMode ? PadBeatsTheme.accent : PadBeatsTheme.danger).opacity(0.10), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 12) {
                Button {
                    viewModel.enterPlayFlow()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 13, weight: .bold))
                        Text("PLAY")
                            .font(.system(size: 15, weight: .black))
                            .tracking(2.0)
                    }
                    .frame(maxWidth: 260)
                }
                .buttonStyle(ArcadePrimaryButtonStyle(cornerRadius: 12, verticalPadding: 14, horizontalPadding: 34))

                if viewModel.playMode == .trackpadGlow && viewModel.hasCompletedTour {
                    Button("Quick Play") {
                        viewModel.enterFullscreenQuickPlay()
                    }
                    .buttonStyle(ArcadeGhostButtonStyle(cornerRadius: 12, verticalPadding: 14, horizontalPadding: 18))
                }
            }

            Spacer(minLength: 8)
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PadBeatsTheme.bgSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1)
        )
    }

    private var bottomHintBar: some View {
        HStack(spacing: 18) {
            KeycapHintBadge(key: "↑↓", label: "Track")
            KeycapHintBadge(key: "←→", label: "Difficulty")
            KeycapHintBadge(key: "M", label: "Mode")
            KeycapHintBadge(key: "Space", label: "Play")
            KeycapHintBadge(key: "Esc", label: "Home")
            Spacer()
            Button {
                viewModel.previewSelectedSong()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "speaker.wave.2")
                        .font(.system(size: 10))
                    Text("Preview")
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(PadBeatsTheme.textSecondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 16)
    }
}
