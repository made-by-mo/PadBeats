import PadBeatsCore
import SwiftUI

struct GuidedTourOverlayView: View {
    @ObservedObject var viewModel: GameViewModel

    private let orange = Color(red: 1.0, green: 0.584, blue: 0.0) // #FF9500
    private let green = PadBeatsTheme.success
    private let electricBlue = PadBeatsTheme.glowLeftBlue
    private let vividPurple = PadBeatsTheme.glowRightPurple
    private let neonGreen = PadBeatsTheme.glowHitGreen

    var body: some View {
        GeometryReader { geo in
            let angle = viewModel.effectiveProjectionAngle
            let projector = viewModel.projector
            let bounds = projector.boundingRect(lidAngleDegrees: angle, screenSizePt: geo.size)

            ZStack {
                Color.black.ignoresSafeArea()

                if viewModel.phase == .tourTilt {
                    tiltStep(size: geo.size, angle: angle, projector: projector, bounds: bounds)
                } else {
                    cornerCheckStep(size: geo.size, angle: angle, projector: projector, bounds: bounds)
                }

                // Always-visible non-mirrored escape pill in top-right corner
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
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .foregroundStyle(Color.white)
                            .background(Color.white.opacity(0.16), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .padding(18)
                    }
                    Spacer()
                }
            }
        }
        .background(Color.black)
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func tiltStep(
        size: CGSize,
        angle: Double,
        projector: OpticalReflectionProjector,
        bounds: CGRect
    ) -> some View {
        let inSpot = viewModel.lidTiltZone == .inSweetSpot
        let boxColor = inSpot ? green : orange

        ZStack {
            // Projected glowing Orange -> Green box
            Canvas { context, _ in
                let quad = projector.projectQuad(u0: 0, u1: 1, v0: 0, v1: 1, lidAngleDegrees: angle, screenSizePt: size)
                let path = quadPath(quad)
                context.fill(path, with: .color(boxColor.opacity(inSpot ? 0.34 : 0.24)))
                context.stroke(path, with: .color(boxColor), lineWidth: 9.0)
                context.stroke(path, with: .color(Color.white), lineWidth: 2.5)
            }

            // Reflected readout inside the projected box (readable right-side up on the glass!)
            VStack(spacing: 8) {
                Text(viewModel.lidSensorAvailable ? "\(Int(viewModel.liveLidAngleDegrees.rounded()))°" : "—°")
                    .font(.system(size: 56, weight: .black).monospacedDigit())
                    .foregroundStyle(boxColor)
                Text(tiltPromptText)
                    .font(.system(size: 18, weight: .black))
                    .foregroundStyle(Color.white)
                    .multilineTextAlignment(.center)
                if inSpot {
                    ProgressView(value: viewModel.tiltSweetSpotHoldProgress)
                        .tint(green)
                        .frame(width: 180)
                }
            }
            .padding(20)
            .scaleEffect(x: 1, y: viewModel.isLidUpright ? 1 : -1)
            .position(x: bounds.midX, y: bounds.midY)
            .animation(.easeInOut(duration: 0.22), value: viewModel.isLidUpright)

            // Upright direct-view helper near bottom of screen while user begins tilting the lid down
            VStack {
                Spacer()
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(boxColor)
                            .frame(width: 12, height: 12)
                        Text("Step 1 of 2: Tilt Your Screen Forward")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Color.white)
                    }

                    // Simple visual tilt meter showing the generous 50°–70° sweet spot
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.14)).frame(width: 320, height: 10)
                        // Sweet-spot band mapped from 30°..120°
                        let bandStart = CGFloat((50.0 - 30.0) / 90.0) * 320.0
                        let bandWidth = CGFloat((70.0 - 50.0) / 90.0) * 320.0
                        Capsule()
                            .fill(green.opacity(0.65))
                            .frame(width: bandWidth, height: 10)
                            .offset(x: bandStart)
                        let clamped = max(30.0, min(120.0, viewModel.liveLidAngleDegrees))
                        let markerX = CGFloat((clamped - 30.0) / 90.0) * 320.0 - 6.0
                        Circle()
                            .fill(boxColor)
                            .frame(width: 14, height: 14)
                            .offset(x: markerX)
                    }
                    .frame(width: 320, height: 14)

                    Text("\(tiltPromptText)  •  Current: \(viewModel.lidSensorAvailable ? "\(Int(viewModel.liveLidAngleDegrees.rounded()))°" : "No sensor")  •  Sweet spot: 50°–70°")
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(Color.white.opacity(0.80))

                    Text("Advances automatically when GREEN  •  SPACE to skip  •  ESC to exit fullscreen")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.55))
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
                .background(PadBeatsTheme.bgSurface.opacity(0.90), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1))
                .padding(.bottom, 32)
            }
        }
    }

    @ViewBuilder
    private func cornerCheckStep(
        size: CGSize,
        angle: Double,
        projector: OpticalReflectionProjector,
        bounds: CGRect
    ) -> some View {
        let geom = TrackpadGlowPanelGeometry.compute(size: size, angle: angle, projector: projector)
        let leftDone = viewModel.verifiedGlowSides.contains(0)
        let rightDone = viewModel.verifiedGlowSides.contains(1)

        ZStack {
            // Pure #000000 background with the two exact Left (Blue) and Right (Red) glow panels.
            Canvas { context, _ in
                let leftFlash = Double(viewModel.laneFlashIntensity.count > 0 ? viewModel.laneFlashIntensity[0] : 0)
                let rightFlash = Double(viewModel.laneFlashIntensity.count > 1 ? viewModel.laneFlashIntensity[1] : 0)

                let leftColor = leftDone ? neonGreen : electricBlue
                let rightColor = rightDone ? neonGreen : vividPurple

                let leftPath = Path(roundedRect: geom.leftRect, cornerRadius: 28)
                let rightPath = Path(roundedRect: geom.rightRect, cornerRadius: 28)

                context.fill(leftPath, with: .color(leftColor.opacity(min(1.0, (leftDone ? 0.90 : 0.72) + leftFlash * 0.25))))
                context.fill(rightPath, with: .color(rightColor.opacity(min(1.0, (rightDone ? 0.90 : 0.72) + rightFlash * 0.25))))

                if leftDone {
                    let mark = Text("✓")
                        .font(.system(size: 84, weight: .black))
                        .foregroundColor(Color.black)
                    context.draw(mark, at: CGPoint(x: geom.leftRect.midX, y: geom.leftRect.midY))
                }
                if rightDone {
                    let mark = Text("✓")
                        .font(.system(size: 84, weight: .black))
                        .foregroundColor(Color.black)
                    context.draw(mark, at: CGPoint(x: geom.rightRect.midX, y: geom.rightRect.midY))
                }
            }
            .ignoresSafeArea()

            // Reflected center status label (right-side up on trackpad glass)
            VStack(spacing: 6) {
                Text(viewModel.verifiedGlowSides.count == 2 ? "2/2 READY!" : "TAP LEFT (BLUE) & RIGHT (PURPLE)")
                    .font(.system(size: 18, weight: .black))
                    .foregroundStyle(viewModel.verifiedGlowSides.count == 2 ? neonGreen : Color.white)
                Text("\(viewModel.verifiedGlowSides.count)/2 Verified")
                    .font(.system(size: 14, weight: .bold).monospacedDigit())
                    .foregroundStyle(Color.white.opacity(0.82))
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(Color.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 12))
            .scaleEffect(x: 1, y: viewModel.isLidUpright ? 1 : -1)
            .position(x: geom.bounds.midX, y: geom.bounds.midY)
            .animation(.easeInOut(duration: 0.22), value: viewModel.isLidUpright)

            // Upright bottom helper pill
            VStack {
                Spacer()
                HStack(spacing: 14) {
                    Text("Step 2 of 2: Tap Left half (Blue) and Right half (Purple) on your trackpad to test — starts automatically!")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.88))

                    Button("Start Now (Space)") {
                        viewModel.finishTourAndPlay()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .foregroundStyle(Color.black)
                    .background(green, in: Capsule())
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(PadBeatsTheme.bgSurface.opacity(0.90), in: Capsule())
                .overlay(Capsule().strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1))
                .padding(.bottom, 26)
            }
        }
    }

    private var tiltPromptText: String {
        switch viewModel.lidTiltZone {
        case .tooOpen: return "Tilt screen slowly toward you"
        case .tooClosed: return "Open screen slightly wider"
        case .inSweetSpot: return "Perfect Tilt! Hold steady…"
        case .sensorUnavailable: return "Tilt screen forward ~60°, press SPACE"
        }
    }
}
