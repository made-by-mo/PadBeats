import PadBeatsCore
import SwiftUI

struct ScoreboardView: View {
    @ObservedObject var viewModel: GameViewModel
    @State private var filterDifficulty: Difficulty = .medium
    @State private var filterLayout: LaneLayout = .lanes4

    var body: some View {
        let summary = viewModel.scoreboardSummary(difficulty: filterDifficulty, layout: filterLayout)

        VStack(spacing: 20) {
            // Top bar with filters
            HStack(spacing: 16) {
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

                Text("Scoreboard")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(PadBeatsTheme.textPrimary)

                Spacer()

                // Difficulty filter tabs
                HStack(spacing: 4) {
                    ForEach(Difficulty.allCases) { diff in
                        let active = diff == filterDifficulty
                        Button {
                            filterDifficulty = diff
                        } label: {
                            Text(diff.displayName)
                                .font(.system(size: 12, weight: active ? .bold : .medium))
                                .foregroundStyle(active ? PadBeatsTheme.bgDeep : PadBeatsTheme.textSecondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(active ? PadBeatsTheme.textPrimary : Color.clear, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(PadBeatsTheme.bgSurface, in: Capsule())
                .overlay(Capsule().strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1))

                // Layout pill
                HStack(spacing: 2) {
                    ForEach(LaneLayout.allCases) { layout in
                        let active = layout == filterLayout
                        Button {
                            filterLayout = layout
                        } label: {
                            Text(layout.displayName)
                                .font(.system(size: 11, weight: active ? .bold : .medium))
                                .foregroundStyle(active ? PadBeatsTheme.bgDeep : PadBeatsTheme.textSecondary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(active ? PadBeatsTheme.accent : Color.clear, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(PadBeatsTheme.bgSurface, in: Capsule())
                .overlay(Capsule().strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1))
            }

            // 4-stat summary strip
            HStack(spacing: 14) {
                statCard(label: "Cleared", value: "\(summary.clearedCount)/\(summary.totalTracks)", color: PadBeatsTheme.textPrimary)
                statCard(label: "S Ranks", value: "\(summary.sRankCount)", color: PadBeatsTheme.gold)
                statCard(label: "Best Score", value: summary.bestScore > 0 ? summary.bestScore.formatted() : "—", color: PadBeatsTheme.accent)
                statCard(label: "Max Combo", value: summary.maxCombo > 0 ? "\(summary.maxCombo)" : "—", color: PadBeatsTheme.textPrimary)
            }

            // Track leaderboard rows
            VStack(spacing: 10) {
                ForEach(viewModel.songs) { song in
                    let rec = viewModel.highScore(for: song, difficulty: filterDifficulty, layout: filterLayout)
                    HStack(spacing: 16) {
                        TrackArtworkView(songID: song.id, cornerRadius: 8)
                            .frame(width: 42, height: 42)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(song.title)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(PadBeatsTheme.textPrimary)
                            Text("\(song.subtitle) • \(Int(song.baseBPM)) BPM")
                                .font(.system(size: 11))
                                .foregroundStyle(PadBeatsTheme.textSecondary)
                        }

                        Spacer()

                        rankBadge(rec?.rank)

                        metricColumn(label: "Score", value: rec.map { $0.score.formatted() } ?? "—")
                            .frame(width: 84, alignment: .trailing)
                        metricColumn(label: "Accuracy", value: rec.map { String(format: "%.1f%%", $0.accuracyPercent) } ?? "—")
                            .frame(width: 72, alignment: .trailing)
                        metricColumn(label: "Combo", value: rec.map { "\($0.maxCombo)" } ?? "—")
                            .frame(width: 60, alignment: .trailing)

                        Button("Play") {
                            viewModel.playSongFromScoreboard(song.id, difficulty: filterDifficulty, layout: filterLayout)
                        }
                        .buttonStyle(ArcadeGhostButtonStyle(cornerRadius: 8, verticalPadding: 7, horizontalPadding: 14))
                        .padding(.leading, 8)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(PadBeatsTheme.bgSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1)
                    )
                }
            }

            Spacer(minLength: 0)

            HStack {
                Text("Local Personal Bests • \(filterDifficulty.displayName) • \(filterLayout.displayName)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(PadBeatsTheme.textMuted)
                Spacer()
                KeycapHintBadge(key: "Esc", label: "Home")
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PadBeatsTheme.bgDeep)
        .preferredColorScheme(.dark)
        .onAppear {
            filterDifficulty = viewModel.selectedDifficulty
            filterLayout = viewModel.laneLayout
        }
    }

    private func statCard(label: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(PadBeatsTheme.textSecondary)
            Text(value)
                .font(.system(size: 26, weight: .bold).monospacedDigit())
                .foregroundStyle(color)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PadBeatsTheme.bgSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1)
        )
    }

    private func rankBadge(_ rank: String?) -> some View {
        let label = rank ?? "–"
        let isS = rank == "S"
        let color: Color = isS ? PadBeatsTheme.gold : (rank != nil ? PadBeatsTheme.textPrimary : PadBeatsTheme.textMuted)
        return Text(label)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(color)
            .frame(width: 30, height: 30)
            .background(isS ? PadBeatsTheme.gold.opacity(0.14) : Color.white.opacity(0.04), in: Circle())
            .overlay(Circle().strokeBorder(isS ? PadBeatsTheme.gold.opacity(0.65) : PadBeatsTheme.borderSubtle, lineWidth: 1))
    }

    private func metricColumn(label: String, value: String) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(PadBeatsTheme.textMuted)
            Text(value)
                .font(.system(size: 13, weight: .semibold).monospacedDigit())
                .foregroundStyle(value == "—" ? PadBeatsTheme.textMuted : PadBeatsTheme.textPrimary)
        }
    }
}
