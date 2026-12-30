import PadBeatsCore
import SwiftUI

struct TitleHomeView: View {
    @ObservedObject var viewModel: GameViewModel

    var body: some View {
        ZStack {
            PadBeatsTheme.bgDeep.ignoresSafeArea()

            // Subtle concentric pulse rings behind the hero emblem
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let pulse = (sin(t * 1.4) + 1.0) * 0.5
                Canvas { context, size in
                    let cx = size.width * 0.5
                    let cy = size.height * 0.43
                    let radii: [CGFloat] = [140, 225, 315]
                    for (i, base) in radii.enumerated() {
                        let r = base + CGFloat(pulse * (8.0 + Double(i) * 4.0))
                        let rect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
                        let alpha = (0.14 - Double(i) * 0.04) * (0.75 + pulse * 0.35)
                        context.stroke(
                            Path(ellipseIn: rect),
                            with: .color(PadBeatsTheme.accent.opacity(alpha)),
                            lineWidth: i == 0 ? 1.4 : 1.0
                        )
                    }
                }
            }
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                // Minimal top bar
                HStack {
                    HStack(spacing: 7) {
                        Circle()
                            .fill(PadBeatsTheme.accent)
                            .frame(width: 6, height: 6)
                        Text("MACOS FORCE TOUCH")
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(1.6)
                            .foregroundStyle(PadBeatsTheme.textMuted)
                    }
                    Spacer()
                }
                .padding(.horizontal, 28)
                .padding(.top, 22)

                if !viewModel.isAccessibilityTrusted {
                    accessibilityPill
                        .padding(.top, 12)
                }

                Spacer()

                // Hero stage
                VStack(spacing: 22) {
                    trackpadEmblem

                    VStack(spacing: 8) {
                        Text("PADBEATS")
                            .font(.system(size: 48, weight: .bold))
                            .tracking(5)
                            .foregroundStyle(PadBeatsTheme.textPrimary)
                        Text("Rhythm on your MacBook trackpad")
                            .font(.system(size: 15, weight: .regular))
                            .foregroundStyle(PadBeatsTheme.textSecondary)
                    }

                    VStack(spacing: 12) {
                        Button {
                            viewModel.openSongSelect()
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 14, weight: .bold))
                                Text("PLAY")
                                    .font(.system(size: 16, weight: .black))
                                    .tracking(2.0)
                                Text("SPACE")
                                    .font(.system(size: 9, weight: .bold))
                                    .tracking(0.8)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .foregroundStyle(PadBeatsTheme.bgDeep.opacity(0.85))
                                    .background(PadBeatsTheme.bgDeep.opacity(0.18), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                            }
                            .frame(minWidth: 230)
                        }
                        .buttonStyle(ArcadePrimaryButtonStyle(cornerRadius: 12, verticalPadding: 15, horizontalPadding: 34))

                        Text("\(viewModel.playMode.shortName) • \(viewModel.laneLayout.displayName)\(viewModel.zenMode ? " • Zen" : (viewModel.suddenDeath ? " • 1-Life" : ""))")
                            .font(.system(size: 12, weight: .medium).monospacedDigit())
                            .foregroundStyle(PadBeatsTheme.textMuted)
                    }
                    .padding(.top, 6)
                }

                Spacer()

                // Minimal bottom navigation rail
                VStack(spacing: 0) {
                    Rectangle().fill(PadBeatsTheme.borderSubtle).frame(height: 1)
                    HStack {
                        HStack(spacing: 10) {
                            Button {
                                viewModel.openScoreboard()
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: "chart.bar.fill")
                                        .font(.system(size: 11))
                                    Text("Scoreboard")
                                }
                            }
                            .buttonStyle(ArcadeGhostButtonStyle(cornerRadius: 8, verticalPadding: 8, horizontalPadding: 14))

                            Button {
                                viewModel.openSettings(from: .launcher)
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: "gearshape")
                                        .font(.system(size: 12))
                                    Text("Settings")
                                }
                            }
                            .buttonStyle(ArcadeGhostButtonStyle(cornerRadius: 8, verticalPadding: 8, horizontalPadding: 14))
                        }

                        Spacer()

                        HStack(spacing: 7) {
                            Circle()
                                .fill(viewModel.lidSensorAvailable ? PadBeatsTheme.success : PadBeatsTheme.gold)
                                .frame(width: 7, height: 7)
                            Text(viewModel.lidSensorAvailable ? "Lid \(Int(viewModel.liveLidAngleDegrees.rounded()))°" : "Lid N/A")
                                .font(.system(size: 12, weight: .medium).monospacedDigit())
                                .foregroundStyle(PadBeatsTheme.textSecondary)
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 16)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var trackpadEmblem: some View {
        let frames = BlenderAssetLoader.shared.heroAnimationFrames()
        if !frames.isEmpty {
            TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { context in
                let idx = Int(context.date.timeIntervalSinceReferenceDate * 24.0) % frames.count
                Image(nsImage: frames[idx])
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 310, height: 194)
            }
            .shadow(color: PadBeatsTheme.accent.opacity(0.18), radius: 22, y: 6)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(PadBeatsTheme.bgSurface)
                    .frame(width: 176, height: 106)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(PadBeatsTheme.borderStrong, lineWidth: 1.5)
                    )

                VStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.white.opacity(0.05))
                        .frame(width: 144, height: 18)

                    ZStack {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(PadBeatsTheme.accent.opacity(0.75), lineWidth: 1.4)
                            .frame(width: 112, height: 50)

                        HStack(spacing: 0) {
                            ForEach(0..<4, id: \.self) { lane in
                                ZStack {
                                    if lane > 0 {
                                        HStack {
                                            Rectangle()
                                                .fill(PadBeatsTheme.accent.opacity(0.28))
                                                .frame(width: 1)
                                            Spacer()
                                        }
                                    }
                                    if lane == 1 {
                                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                                            .fill(PadBeatsTheme.accent.opacity(0.22))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                                    .strokeBorder(PadBeatsTheme.accent, lineWidth: 1.4)
                                            )
                                            .frame(width: 20, height: 22)
                                    }
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                        }
                        .frame(width: 112, height: 50)
                    }
                }
            }
        }
    }

    private var accessibilityPill: some View {
        HStack(spacing: 10) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 12))
                .foregroundStyle(PadBeatsTheme.gold)
            Text("Enable Accessibility for cursor-free play")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(PadBeatsTheme.textPrimary)
            Button("Open Settings") {
                viewModel.grantAccessibilityPermission()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .bold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .foregroundStyle(PadBeatsTheme.bgDeep)
            .background(PadBeatsTheme.gold, in: Capsule())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(PadBeatsTheme.bgSurface, in: Capsule())
        .overlay(
            Capsule().strokeBorder(PadBeatsTheme.gold.opacity(0.35), lineWidth: 1)
        )
    }
}
