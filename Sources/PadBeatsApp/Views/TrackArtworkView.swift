import SwiftUI

/// Procedural Retina-sharp monochrome + Electric Ice Cyan track artwork unique to each song.
struct TrackArtworkView: View {
    let songID: String
    var cornerRadius: CGFloat = 12

    var body: some View {
        Group {
            if let nsImage = BlenderAssetLoader.shared.trackArtworkImage(for: songID) {
                Image(nsImage: nsImage)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
            } else {
                proceduralCanvas
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1)
        )
    }

    private var proceduralCanvas: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            let bgGrad = Gradient(colors: [
                Color(red: 0.082, green: 0.094, blue: 0.125),
                Color(red: 0.035, green: 0.043, blue: 0.063)
            ])
            context.fill(
                Path(rect),
                with: .linearGradient(bgGrad, startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height))
            )

            let cx = size.width * 0.5
            let cy = size.height * 0.5
            let m = min(size.width, size.height)
            let accent = PadBeatsTheme.accent
            let white = PadBeatsTheme.textPrimary

            // Subtle ambient radial sheen
            let sheen = Path(ellipseIn: CGRect(x: cx - m * 0.42, y: cy - m * 0.42, width: m * 0.84, height: m * 0.84))
            context.fill(sheen, with: .color(accent.opacity(0.06)))

            switch songID {
            case "deck_the_halls":
                drawPrismStar(context: &context, cx: cx, cy: cy, radius: m * 0.34, accent: accent, white: white)
            case "fur_elise":
                drawPianoWaves(context: &context, size: size, m: m, accent: accent, white: white)
            case "ode_to_joy":
                drawHarmonicRings(context: &context, cx: cx, cy: cy, m: m, accent: accent, white: white)
            case "canon_in_d":
                drawArpeggioLattice(context: &context, cx: cx, cy: cy, m: m, accent: accent, white: white)
            default:
                drawHorizonTunnel(context: &context, cx: cx, cy: cy, size: size, m: m, accent: accent, white: white)
            }
        }
    }

    private func drawPrismStar(context: inout GraphicsContext, cx: CGFloat, cy: CGFloat, radius: CGFloat, accent: Color, white: Color) {
        var outer = Path()
        var inner = Path()
        let pts = 6
        for i in 0..<(pts * 2) {
            let a = CGFloat(i) * .pi / CGFloat(pts) - .pi * 0.5
            let r = i % 2 == 0 ? radius : radius * 0.44
            let p = CGPoint(x: cx + cos(a) * r, y: cy + sin(a) * r)
            if i == 0 { outer.move(to: p) } else { outer.addLine(to: p) }
        }
        outer.closeSubpath()
        context.fill(outer, with: .color(accent.opacity(0.14)))
        context.stroke(outer, with: .color(accent.opacity(0.90)), lineWidth: max(1.2, radius * 0.045))

        for i in 0..<3 {
            let a = CGFloat(i) * (.pi / 3.0) - .pi * 0.5
            let r = radius * 0.62
            inner.move(to: CGPoint(x: cx - cos(a) * r, y: cy - sin(a) * r))
            inner.addLine(to: CGPoint(x: cx + cos(a) * r, y: cy + sin(a) * r))
        }
        context.stroke(inner, with: .color(white.opacity(0.55)), lineWidth: max(1.0, radius * 0.025))

        let coreR = radius * 0.14
        let core = Path(ellipseIn: CGRect(x: cx - coreR, y: cy - coreR, width: coreR * 2, height: coreR * 2))
        context.fill(core, with: .color(PadBeatsTheme.gold))
    }

    private func drawPianoWaves(context: inout GraphicsContext, size: CGSize, m: CGFloat, accent: Color, white: Color) {
        // Minimalist piano key silhouettes along bottom
        let keyCount = 7
        let kw = size.width * 0.72 / CGFloat(keyCount)
        let startX = (size.width - kw * CGFloat(keyCount)) * 0.5
        let baseY = size.height * 0.58
        for i in 0..<keyCount {
            let kh = size.height * 0.24 * (i % 2 == 0 ? 1.0 : 0.74)
            let r = CGRect(x: startX + CGFloat(i) * kw + 1.5, y: baseY - kh * 0.2, width: kw - 3, height: kh)
            context.fill(
                Path(roundedRect: r, cornerRadius: max(1.5, m * 0.015)),
                with: .color(i == 4 ? accent.opacity(0.75) : white.opacity(0.14))
            )
        }

        // Flowing melodic sine ribbons above keys
        for layer in 0..<3 {
            var wave = Path()
            let amp = m * (0.09 - CGFloat(layer) * 0.02)
            let base = size.height * (0.34 + CGFloat(layer) * 0.05)
            let steps = 40
            for s in 0...steps {
                let t = CGFloat(s) / CGFloat(steps)
                let x = t * size.width
                let y = base + sin(t * .pi * 2.5 + CGFloat(layer) * 0.9) * amp
                if s == 0 { wave.move(to: CGPoint(x: x, y: y)) } else { wave.addLine(to: CGPoint(x: x, y: y)) }
            }
            context.stroke(
                wave,
                with: .color(layer == 0 ? accent.opacity(0.88) : white.opacity(0.32 - Double(layer) * 0.08)),
                lineWidth: max(1.1, m * 0.022)
            )
        }
    }

    private func drawHarmonicRings(context: inout GraphicsContext, cx: CGFloat, cy: CGFloat, m: CGFloat, accent: Color, white: Color) {
        let fractions: [CGFloat] = [0.12, 0.22, 0.32, 0.41]
        for (idx, f) in fractions.enumerated() {
            let r = m * f
            let ring = Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
            context.stroke(
                ring,
                with: .color(idx == 2 ? accent.opacity(0.90) : white.opacity(0.22 + Double(3 - idx) * 0.14)),
                lineWidth: max(1.1, m * (idx == 2 ? 0.026 : 0.014))
            )
        }
        let dotR = m * 0.048
        let dot = Path(ellipseIn: CGRect(x: cx - dotR, y: cy - dotR, width: dotR * 2, height: dotR * 2))
        context.fill(dot, with: .color(white))
        let orbR = m * 0.032
        let ox = cx + cos(-.pi * 0.25) * m * 0.32
        let oy = cy + sin(-.pi * 0.25) * m * 0.32
        context.fill(Path(ellipseIn: CGRect(x: ox - orbR, y: oy - orbR, width: orbR * 2, height: orbR * 2)), with: .color(accent))
    }

    private func drawArpeggioLattice(context: inout GraphicsContext, cx: CGFloat, cy: CGFloat, m: CGFloat, accent: Color, white: Color) {
        for i in 0..<4 {
            let scale = 0.14 + CGFloat(i) * 0.08
            let d = m * scale
            var diamond = Path()
            diamond.move(to: CGPoint(x: cx, y: cy - d))
            diamond.addLine(to: CGPoint(x: cx + d, y: cy))
            diamond.addLine(to: CGPoint(x: cx, y: cy + d))
            diamond.addLine(to: CGPoint(x: cx - d, y: cy))
            diamond.closeSubpath()
            context.stroke(
                diamond,
                with: .color(i == 2 ? accent.opacity(0.88) : white.opacity(0.20 + Double(i) * 0.10)),
                lineWidth: max(1.1, m * (i == 2 ? 0.024 : 0.012))
            )
        }
        var cross = Path()
        cross.move(to: CGPoint(x: cx - m * 0.38, y: cy))
        cross.addLine(to: CGPoint(x: cx + m * 0.38, y: cy))
        cross.move(to: CGPoint(x: cx, y: cy - m * 0.38))
        cross.addLine(to: CGPoint(x: cx, y: cy + m * 0.38))
        context.stroke(cross, with: .color(white.opacity(0.18)), lineWidth: max(0.8, m * 0.01))
    }

    private func drawHorizonTunnel(context: inout GraphicsContext, cx: CGFloat, cy: CGFloat, size: CGSize, m: CGFloat, accent: Color, white: Color) {
        // Vanishing perspective rays
        let rays = 6
        var grid = Path()
        for i in 0...rays {
            let bx = size.width * CGFloat(i) / CGFloat(rays)
            grid.move(to: CGPoint(x: cx, y: cy * 0.88))
            grid.addLine(to: CGPoint(x: bx, y: size.height))
        }
        context.stroke(grid, with: .color(accent.opacity(0.35)), lineWidth: max(1.0, m * 0.014))

        // Concentric speed frames
        for i in 1...4 {
            let w = size.width * (0.16 * CGFloat(i) + 0.08)
            let h = size.height * (0.14 * CGFloat(i) + 0.06)
            let frame = CGRect(x: cx - w * 0.5, y: cy - h * 0.5, width: w, height: h)
            context.stroke(
                Path(roundedRect: frame, cornerRadius: max(2, m * 0.02)),
                with: .color(i == 2 ? accent.opacity(0.90) : white.opacity(0.18)),
                lineWidth: max(1.0, m * (i == 2 ? 0.022 : 0.012))
            )
        }

        // Sharp horizon bar
        var horizon = Path()
        horizon.move(to: CGPoint(x: size.width * 0.14, y: cy * 0.88))
        horizon.addLine(to: CGPoint(x: size.width * 0.86, y: cy * 0.88))
        context.stroke(horizon, with: .color(white.opacity(0.75)), lineWidth: max(1.2, m * 0.018))
    }
}
