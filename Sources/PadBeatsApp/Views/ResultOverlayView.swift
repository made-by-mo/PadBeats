import PadBeatsCore
import SwiftUI

struct ResultOverlayView: View {
    let summary: GameRunSummary
    @ObservedObject var viewModel: GameViewModel
    var showClickableButtons: Bool = false
    @State private var trophyAppeared: Bool = false

    var body: some View {
        let isS = summary.rank == "S"
        let rankColor: Color = summary.isFailed ? PadBeatsTheme.danger : (isS ? PadBeatsTheme.gold : PadBeatsTheme.textPrimary)

        VStack(spacing: 16) {
            VStack(spacing: 4) {
                Text(summary.isFailed ? "RUN ENDED" : "COMPLETE")
                    .font(.system(size: 12, weight: .bold))
                    .tracking(2.5)
                    .foregroundStyle(summary.isFailed ? PadBeatsTheme.danger : PadBeatsTheme.success)

                if let trophy = BlenderAssetLoader.shared.rankTrophyImage(for: summary.rank) {
                    Image(nsImage: trophy)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 112, height: 112)
                        .shadow(color: (isS ? PadBeatsTheme.gold : PadBeatsTheme.accent).opacity(0.32), radius: 18, y: 4)
                        .scaleEffect(trophyAppeared ? 1.0 : 0.72)
                        .opacity(trophyAppeared ? 1.0 : 0.0)
                        .animation(.spring(response: 0.42, dampingFraction: 0.68), value: trophyAppeared)
                        .onAppear { trophyAppeared = true }
                } else {
                    Text(summary.rank)
                        .font(.system(size: 72, weight: .black))
                        .foregroundStyle(rankColor)
                }

                if summary.isNewHighScore {
                    Text("NEW BEST")
                        .font(.system(size: 10, weight: .black))
                        .tracking(1.2)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .foregroundStyle(PadBeatsTheme.bgDeep)
                        .background(PadBeatsTheme.gold, in: Capsule())
                }
            }

            VStack(spacing: 8) {
                Text(summary.score.formatted())
                    .font(.system(size: 32, weight: .bold).monospacedDigit())
                    .foregroundStyle(PadBeatsTheme.textPrimary)

                // Crisp visual accuracy progress bar
                VStack(spacing: 5) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.08))
                            Capsule()
                                .fill(summary.isFailed ? PadBeatsTheme.danger : (isS ? PadBeatsTheme.gold : PadBeatsTheme.accent))
                                .frame(width: max(4, geo.size.width * CGFloat(min(100.0, max(0.0, summary.accuracyPercent)) / 100.0)))
                        }
                    }
                    .frame(width: 220, height: 6)

                    Text(String(format: "%.1f%% Accuracy  •  Max Combo %d", summary.accuracyPercent, summary.maxCombo))
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(PadBeatsTheme.textSecondary)
                }
            }

            HStack(spacing: 22) {
                stat("Perfect", "\(summary.perfectCount)", PadBeatsTheme.success)
                stat("Great", "\(summary.greatCount)", PadBeatsTheme.accent)
                stat("Power 2×", "\(summary.powerBonusCount)", PadBeatsTheme.gold)
                stat("Miss", "\(summary.missCount)", PadBeatsTheme.danger)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(PadBeatsTheme.bgDeep.opacity(0.65), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1))

            Text("\(summary.songTitle) • \(summary.difficulty.displayName)")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(PadBeatsTheme.textSecondary)

            if showClickableButtons {
                HStack(spacing: 10) {
                    Button("Play Again") {
                        viewModel.startSong()
                    }
                    .buttonStyle(ArcadePrimaryButtonStyle(cornerRadius: 10, verticalPadding: 10, horizontalPadding: 20))

                    Button("Next Track") {
                        viewModel.playNextTrackFromResults()
                    }
                    .buttonStyle(ArcadeGhostButtonStyle(cornerRadius: 10, verticalPadding: 10, horizontalPadding: 14))

                    if viewModel.playMode == .trackpadGlow {
                        Button("Tilt Tour") {
                            viewModel.beginTiltTour()
                        }
                        .buttonStyle(ArcadeGhostButtonStyle(cornerRadius: 10, verticalPadding: 10, horizontalPadding: 14))
                    }

                    Button("Songs") {
                        viewModel.exitToLauncher()
                    }
                    .buttonStyle(ArcadeGhostButtonStyle(cornerRadius: 10, verticalPadding: 10, horizontalPadding: 14))
                }
                .padding(.top, 2)
            } else {
                Text("↑/↓ Song  •  SPACE Retry  •  T Tilt Tour  •  ESC Songs")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PadBeatsTheme.textSecondary)
            }
        }
        .padding(28)
        .background(PadBeatsTheme.bgSurface.opacity(0.96), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(summary.isFailed ? PadBeatsTheme.danger.opacity(0.55) : PadBeatsTheme.borderStrong, lineWidth: 1.5)
        )
    }

    @ViewBuilder
    private func stat(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 17, weight: .bold).monospacedDigit())
                .foregroundStyle(color)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(PadBeatsTheme.textMuted)
        }
    }
}
