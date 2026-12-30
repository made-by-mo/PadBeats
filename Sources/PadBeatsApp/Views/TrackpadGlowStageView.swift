import PadBeatsCore
import SwiftUI

struct TrackpadGlowPanelGeometry {
    let leftRect: CGRect
    let rightRect: CGRect
    let bounds: CGRect

    static func compute(
        size: CGSize,
        angle: Double,
        projector: OpticalReflectionProjector
    ) -> TrackpadGlowPanelGeometry {
        let bounds = projector.boundingRect(lidAngleDegrees: angle, screenSizePt: size)
        let topY = max(0, bounds.minY - 14)
        let bottomY = min(size.height * 0.68, bounds.maxY + 24)
        let panelHeight = max(260, bottomY - topY)
        let centerGap = max(130, bounds.width * 0.14)
        let sideMargin = max(24, bounds.minX * 0.45)

        let leftWidth = max(120, size.width * 0.5 - centerGap * 0.5 - sideMargin)
        let rightX = size.width * 0.5 + centerGap * 0.5
        let rightWidth = max(120, size.width * 0.5 - centerGap * 0.5 - sideMargin)

        return TrackpadGlowPanelGeometry(
            leftRect: CGRect(x: sideMargin, y: topY, width: leftWidth, height: panelHeight),
            rightRect: CGRect(x: rightX, y: topY, width: rightWidth, height: panelHeight),
            bounds: bounds
        )
    }
}

struct TrackpadGlowStageView: View {
    @ObservedObject var viewModel: GameViewModel

    private static let approachAmber = Color(red: 1.0, green: 0.600, blue: 0.0) // #FF9900

    var body: some View {
        GeometryReader { geo in
            let angle = viewModel.effectiveProjectionAngle
            let geom = TrackpadGlowPanelGeometry.compute(
                size: geo.size,
                angle: angle,
                projector: viewModel.projector
            )
            let upright = viewModel.isLidUpright
            let overlayPoint = upright
                ? CGPoint(x: geo.size.width * 0.5, y: geo.size.height * 0.5)
                : CGPoint(x: geom.bounds.midX, y: geom.bounds.midY)

            ZStack {
                // 100% pure #000000 background turns off all unused Liquid Retina XDR mini-LED zones.
                Color.black.ignoresSafeArea()

                if viewModel.phase == .playing {
                    // ZERO static borders, ZERO static Hit Line, ZERO ambient lane tint, ZERO HUD glare.
                    Canvas { context, _ in
                        drawGlowPanel(context: &context, rect: geom.leftRect, lane: 0, cue: cue(for: 0))
                        drawGlowPanel(context: &context, rect: geom.rightRect, lane: 1, cue: cue(for: 1))
                    }
                    .ignoresSafeArea()
                }

                if viewModel.phase == .paused {
                    pauseOverlay(upright: upright)
                        .scaleEffect(x: 1, y: upright ? 1 : -1)
                        .position(overlayPoint)
                        .animation(.easeInOut(duration: 0.22), value: upright)
                }

                if viewModel.phase == .results, let summary = viewModel.lastSummary {
                    ResultOverlayView(summary: summary, viewModel: viewModel, showClickableButtons: upright)
                        .scaleEffect(x: 1, y: upright ? 1 : -1)
                        .position(overlayPoint)
                        .animation(.easeInOut(duration: 0.22), value: upright)
                }

                // Always-visible non-mirrored escape pill on Pause & Results
                if viewModel.phase != .playing {
                    VStack {
                        HStack {
                            Spacer()
                            Button {
                                viewModel.exitToLauncher()
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                                        .font(.system(size: 11, weight: .semibold))
                                    Text("Exit Fullscreen (Esc)")
                                        .font(.system(size: 12, weight: .semibold))
                                }
                            }
                            .buttonStyle(ArcadeGhostButtonStyle(cornerRadius: 99, verticalPadding: 7, horizontalPadding: 13))
                            .padding(18)
                        }
                        Spacer()
                    }
                }

                if viewModel.showDiagnosticsHUD {
                    VStack {
                        Spacer()
                        DiagnosticsHUDView(viewModel: viewModel)
                            .padding(16)
                    }
                }
            }
        }
        .background(Color.black)
        .ignoresSafeArea()
    }

    private func cue(for lane: Int) -> GlowLaneCue {
        lane < viewModel.glowCues.count ? viewModel.glowCues[lane] : .off
    }

    private func drawGlowPanel(
        context: inout GraphicsContext,
        rect: CGRect,
        lane: Int,
        cue: GlowLaneCue
    ) {
        let radius: CGFloat = 28

        switch cue.phase {
        case .off:
            return

        case .approaching:
            let fillFraction = 0.55 + 0.45 * max(0.0, min(1.0, cue.approachProgress))
            let h = rect.height * fillFraction
            // Anchored at top/palm edge for maximum frosted-glass reflection separation.
            let chargeRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: h)
            let color: Color
            if cue.isGoldTile {
                color = Self.approachAmber
            } else {
                color = lane == 0 ? PadBeatsTheme.glowLeftBlue : PadBeatsTheme.glowRightPurple
            }
            let path = Path(roundedRect: chargeRect, cornerRadius: radius)
            context.fill(path, with: .color(color.opacity(cue.intensity)))

        case .hitWindow:
            let fullPath = Path(roundedRect: rect, cornerRadius: radius)
            if cue.isGoldTile {
                context.fill(fullPath, with: .color(PadBeatsTheme.gold))
                let insetRect = rect.insetBy(dx: rect.width * 0.14, dy: rect.height * 0.14)
                let corePath = Path(roundedRect: insetRect, cornerRadius: 20)
                context.fill(corePath, with: .color(Color.white))
            } else {
                context.fill(fullPath, with: .color(Color.white))
            }

        case .feedbackHit:
            let fullPath = Path(roundedRect: rect, cornerRadius: radius)
            context.fill(fullPath, with: .color(PadBeatsTheme.glowHitGreen.opacity(cue.intensity)))

        case .feedbackPowerHit:
            let fullPath = Path(roundedRect: rect, cornerRadius: radius)
            context.fill(fullPath, with: .color(PadBeatsTheme.gold.opacity(cue.intensity)))

        case .feedbackMiss:
            let fullPath = Path(roundedRect: rect, cornerRadius: radius)
            context.fill(fullPath, with: .color(PadBeatsTheme.glowMissRed.opacity(cue.intensity)))
        }
    }

    private func pauseOverlay(upright: Bool) -> some View {
        VStack(spacing: 16) {
            Text("PAUSED")
                .font(.system(size: 32, weight: .black))
                .tracking(3)
                .foregroundStyle(PadBeatsTheme.textPrimary)
            if upright {
                HStack(spacing: 10) {
                    Button("Resume") {
                        viewModel.resumeSong()
                    }
                    .buttonStyle(ArcadePrimaryButtonStyle(cornerRadius: 10, verticalPadding: 10, horizontalPadding: 20))

                    Button("Restart") {
                        viewModel.startSong()
                    }
                    .buttonStyle(ArcadeGhostButtonStyle(cornerRadius: 10, verticalPadding: 10, horizontalPadding: 14))

                    Button("Tilt Tour") {
                        viewModel.beginTiltTour()
                    }
                    .buttonStyle(ArcadeGhostButtonStyle(cornerRadius: 10, verticalPadding: 10, horizontalPadding: 14))

                    Button("Songs") {
                        viewModel.exitToLauncher()
                    }
                    .buttonStyle(ArcadeGhostButtonStyle(cornerRadius: 10, verticalPadding: 10, horizontalPadding: 14))
                }
            } else {
                Text("SPACE Resume  •  R Restart  •  T Tilt Tour  •  ESC Songs")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(PadBeatsTheme.textSecondary)
            }
        }
        .padding(28)
        .background(PadBeatsTheme.bgSurface.opacity(0.96), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(PadBeatsTheme.borderStrong, lineWidth: 1.5)
        )
    }
}
