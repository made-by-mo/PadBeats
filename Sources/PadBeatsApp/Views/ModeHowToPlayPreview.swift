import PadBeatsCore
import SwiftUI

/// Compact animated visual guide showing how to hit notes in the currently selected Play Mode.
struct ModeHowToPlayPreview: View {
    let playMode: PlayMode

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            if playMode == .directScreen {
                directScreenPreview(phase: t.truncatingRemainder(dividingBy: 2.2) / 2.2)
            } else {
                trackpadGlowPreview(phase: t.truncatingRemainder(dividingBy: 2.8) / 2.8)
            }
        }
        .frame(height: 150)
        .frame(maxWidth: .infinity)
        .background(Color.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1)
        )
    }

    private func directScreenPreview(phase: Double) -> some View {
        ZStack(alignment: .bottom) {
            Canvas { context, size in
                let laneCount = 4
                let marginX: CGFloat = 24
                let highwayW = size.width - marginX * 2
                let laneW = highwayW / CGFloat(laneCount)
                let hitY = size.height * 0.78

                // Subtle lanes
                for i in 0...laneCount {
                    let x = marginX + CGFloat(i) * laneW
                    var p = Path()
                    p.move(to: CGPoint(x: x, y: 12))
                    p.addLine(to: CGPoint(x: x, y: size.height - 8))
                    context.stroke(p, with: .color(Color.white.opacity(i == 0 || i == laneCount ? 0.25 : 0.09)), lineWidth: 1)
                }

                // Bright white Hit Line
                let hitRect = CGRect(x: marginX, y: hitY - 1.5, width: highwayW, height: 3)
                context.fill(Path(hitRect), with: .color(PadBeatsTheme.textPrimary))

                // Falling tile 1 (Ice Cyan, lane 1)
                let p1 = phase
                let y1 = CGFloat(p1) * (hitY + 12)
                if y1 < hitY + 18 {
                    let r1 = CGRect(x: marginX + laneW * 1 + 6, y: y1 - 24, width: laneW - 12, height: 24)
                    context.fill(Path(roundedRect: r1, cornerRadius: 5), with: .color(PadBeatsTheme.accent))
                    context.fill(Path(roundedRect: r1.insetBy(dx: 3, dy: 3), cornerRadius: 3), with: .color(Color.white))
                }

                // Falling tile 2 (Gold Force 2x, lane 2)
                let p2 = (phase + 0.50).truncatingRemainder(dividingBy: 1.0)
                let y2 = CGFloat(p2) * (hitY + 12)
                if y2 < hitY + 18 {
                    let r2 = CGRect(x: marginX + laneW * 2 + 6, y: y2 - 26, width: laneW - 12, height: 26)
                    context.fill(Path(roundedRect: r2, cornerRadius: 5), with: .color(PadBeatsTheme.gold))
                    context.fill(Path(roundedRect: r2.insetBy(dx: 3, dy: 3), cornerRadius: 3), with: .color(Color.white))
                    let bolt = Text("⚡")
                        .font(.system(size: 11, weight: .black))
                        .foregroundColor(Color.black)
                    context.draw(bolt, at: CGPoint(x: r2.midX, y: r2.midY))
                }
            }

            Text("Tap trackpad strips 1–4 on the white line  •  Press firmer on Gold ⚡")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(PadBeatsTheme.textSecondary)
                .padding(.bottom, 8)
        }
    }

    private func trackpadGlowPreview(phase: Double) -> some View {
        // Cycle: Left charges Blue (0..0.28) -> White TAP (0.28..0.44) -> Green OK (0.44..0.50)
        //        Right charges Purple (0.50..0.78) -> White TAP (0.78..0.94) -> Green OK (0.94..1.00)
        let leftSideActive = phase < 0.50
        let local = leftSideActive ? (phase * 2.0) : ((phase - 0.50) * 2.0)

        let leftColor: Color
        let leftAlpha: Double
        let rightColor: Color
        let rightAlpha: Double
        let hint: String

        if leftSideActive {
            rightColor = .clear; rightAlpha = 0
            if local < 0.56 {
                leftColor = PadBeatsTheme.glowLeftBlue
                leftAlpha = 0.22 + (local / 0.56) * 0.72
                hint = "Left Blue builds up → get ready…"
            } else if local < 0.84 {
                leftColor = .white
                leftAlpha = 1.0
                hint = "WHITE FLASH = TAP LEFT NOW!"
            } else {
                leftColor = PadBeatsTheme.glowHitGreen
                leftAlpha = 0.90
                hint = "Green = Hit!"
            }
        } else {
            leftColor = .clear; leftAlpha = 0
            if local < 0.56 {
                rightColor = PadBeatsTheme.glowRightPurple
                rightAlpha = 0.22 + (local / 0.56) * 0.72
                hint = "Right Purple builds up → get ready…"
            } else if local < 0.84 {
                rightColor = .white
                rightAlpha = 1.0
                hint = "WHITE FLASH = TAP RIGHT NOW!"
            } else {
                rightColor = PadBeatsTheme.glowHitGreen
                rightAlpha = 0.90
                hint = "Green = Hit!"
            }
        }

        return VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.black)
                    .frame(width: 210, height: 86)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 1.5)
                    )

                HStack(spacing: 14) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(leftColor.opacity(leftAlpha))
                        .frame(width: 82, height: 64)
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(rightColor.opacity(rightAlpha))
                        .frame(width: 82, height: 64)
                }
            }

            Text(hint)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(local >= 0.56 && local < 0.84 ? PadBeatsTheme.textPrimary : PadBeatsTheme.textSecondary)
        }
    }
}
