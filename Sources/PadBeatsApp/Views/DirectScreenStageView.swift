import PadBeatsCore
import SwiftUI

struct DirectScreenStageView: View {
    @ObservedObject var viewModel: GameViewModel

    private static let hitLineFraction: CGFloat = 0.84

    var body: some View {
        VStack(spacing: 0) {
            topHUDBar

            ZStack {
                highwayView
                    .opacity(viewModel.phase == .paused ? 0.25 : 1.0)

                if viewModel.phase == .paused {
                    pauseModal
                }

                if viewModel.phase == .results, let summary = viewModel.lastSummary {
                    ResultOverlayView(summary: summary, viewModel: viewModel, showClickableButtons: true)
                }

                if viewModel.showDiagnosticsHUD {
                    VStack {
                        Spacer()
                        DiagnosticsHUDView(viewModel: viewModel)
                            .padding(14)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(PadBeatsTheme.bgDeep)
        .preferredColorScheme(.dark)
    }

    private var topHUDBar: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(viewModel.selectedSong.title)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(PadBeatsTheme.textPrimary)
                    Text(viewModel.selectedDifficulty.displayName)
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .foregroundStyle(PadBeatsTheme.bgDeep)
                        .background(PadBeatsTheme.textPrimary, in: Capsule())
                    Text(viewModel.laneLayout.displayName)
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .foregroundStyle(PadBeatsTheme.textSecondary)
                        .background(Color.white.opacity(0.08), in: Capsule())
                }
                Text("\(Int(viewModel.currentBPM)) BPM")
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(PadBeatsTheme.accent)
            }

            Spacer()

            HStack(spacing: 18) {
                if viewModel.zenMode {
                    HStack(spacing: 5) {
                        Image(systemName: "infinity")
                            .font(.system(size: 12, weight: .bold))
                        Text("ZEN")
                            .font(.system(size: 10, weight: .black))
                            .tracking(0.8)
                    }
                    .foregroundStyle(PadBeatsTheme.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(PadBeatsTheme.accent.opacity(0.12), in: Capsule())
                    .overlay(Capsule().strokeBorder(PadBeatsTheme.accent.opacity(0.45), lineWidth: 1))
                } else {
                    HStack(spacing: 4) {
                        ForEach(0..<viewModel.maxHearts, id: \.self) { i in
                            Image(systemName: i < viewModel.hearts ? "heart.fill" : "heart")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(i < viewModel.hearts ? PadBeatsTheme.danger : Color.white.opacity(0.18))
                        }
                    }
                }

                if viewModel.combo >= 2 {
                    HStack(alignment: .lastTextBaseline, spacing: 5) {
                        Text("\(viewModel.combo)")
                            .font(.system(size: 24, weight: .black).monospacedDigit())
                            .foregroundStyle(PadBeatsTheme.textPrimary)
                        Text("COMBO")
                            .font(.system(size: 9, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(PadBeatsTheme.accent)
                    }
                }
            }

            Spacer()

            HStack(spacing: 10) {
                Text(viewModel.score.formatted())
                    .font(.system(size: 22, weight: .bold).monospacedDigit())
                    .foregroundStyle(PadBeatsTheme.textPrimary)
                    .padding(.trailing, 4)

                Button {
                    if viewModel.phase == .playing {
                        viewModel.pauseSong()
                    } else if viewModel.phase == .paused {
                        viewModel.resumeSong()
                    } else {
                        viewModel.exitToLauncher()
                    }
                } label: {
                    Text(viewModel.phase == .playing ? "Pause" : "Songs")
                }
                .buttonStyle(ArcadeGhostButtonStyle(cornerRadius: 8, verticalPadding: 6, horizontalPadding: 11))

                Button {
                    viewModel.toggleWindowFullscreen()
                } label: {
                    Image(systemName: viewModel.isInFullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(PadBeatsTheme.textSecondary)
                        .padding(7)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .help("Toggle Fullscreen (Cmd+F)")
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 12)
        .background(PadBeatsTheme.bgSurface.opacity(0.92))
        .overlay(alignment: .bottom) {
            Rectangle().fill(PadBeatsTheme.borderSubtle).frame(height: 1)
        }
    }

    private var highwayView: some View {
        let layout = viewModel.laneLayout
        let laneCount = layout.laneCount
        let maxW: CGFloat = layout == .lanes4 ? 600 : 460

        return GeometryReader { outerGeo in
            let highwayW = min(maxW, max(280, outerGeo.size.width - 48))
            let highwayH = outerGeo.size.height
            let laneW = highwayW / CGFloat(laneCount)
            let hitY = highwayH * Self.hitLineFraction

            ZStack {
                // Clickable lane backing for optional mouse/trackpad-click fallback
                HStack(spacing: 0) {
                    ForEach(0..<laneCount, id: \.self) { lane in
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture {
                                viewModel.handleDirectLaneClick(lane)
                            }
                    }
                }
                .frame(width: highwayW, height: highwayH)

                Canvas { context, size in
                    let scrollDur = viewModel.selectedDifficulty.scrollDurationSeconds
                    let songNow = viewModel.currentSongTime
                    let tiles = viewModel.visibleTiles
                    let flashes = viewModel.laneFlashIntensity
                    let contacts = viewModel.activeContacts
                    let popups = viewModel.judgementPopups

                    // 1. Calm obsidian lane columns + subtle Ice Cyan tap illumination beams
                    for lane in 0..<laneCount {
                        let x0 = CGFloat(lane) * laneW
                        let flash = Double(lane < flashes.count ? flashes[lane] : 0)

                        let colRect = CGRect(x: x0, y: 0, width: laneW, height: size.height)
                        context.fill(Path(colRect), with: .color(PadBeatsTheme.bgSurface.opacity(lane % 2 == 0 ? 0.55 : 0.35)))

                        if flash > 0.03 {
                            let beamH = hitY * CGFloat(0.55 * flash)
                            let beamRect = CGRect(x: x0 + 2, y: hitY - beamH, width: laneW - 4, height: beamH)
                            let grad = Gradient(colors: [
                                Color.clear,
                                PadBeatsTheme.accent.opacity(flash * 0.24)
                            ])
                            context.fill(
                                Path(beamRect),
                                with: .linearGradient(grad, startPoint: CGPoint(x: 0, y: hitY - beamH), endPoint: CGPoint(x: 0, y: hitY))
                            )
                        }
                    }

                    // 2. Crisp hairline lane dividers and outer rails
                    for i in 0...laneCount {
                        let x = CGFloat(i) * laneW
                        var line = Path()
                        line.move(to: CGPoint(x: x, y: 0))
                        line.addLine(to: CGPoint(x: x, y: size.height))
                        let isOuter = (i == 0 || i == laneCount)
                        context.stroke(
                            line,
                            with: .color(Color.white.opacity(isOuter ? 0.30 : 0.09)),
                            lineWidth: isOuter ? 1.8 : 1.0
                        )
                    }

                    // 3. Sculpted glowing horizontal Hit Line + receptor pads
                    let hitGlowRect = CGRect(x: 0, y: hitY - 12, width: size.width, height: 24)
                    context.fill(Path(hitGlowRect), with: .color(Color.white.opacity(0.09)))

                    let hitBarRect = CGRect(x: 0, y: hitY - 2, width: size.width, height: 4)
                    context.fill(Path(hitBarRect), with: .color(PadBeatsTheme.textPrimary))

                    for lane in 0..<laneCount {
                        let x0 = CGFloat(lane) * laneW
                        let flash = Double(lane < flashes.count ? flashes[lane] : 0)
                        let padRect = CGRect(x: x0 + 8, y: hitY - 16, width: laneW - 16, height: 32)
                        let padPath = Path(roundedRect: padRect, cornerRadius: 8)
                        context.stroke(
                            padPath,
                            with: .color(flash > 0.15 ? PadBeatsTheme.accent : Color.white.opacity(0.24)),
                            lineWidth: flash > 0.15 ? 2.2 : 1.2
                        )

                        let label = layout == .lanes4 ? "\(lane + 1)" : (lane == 0 ? "LEFT" : "RIGHT")
                        let keyText = Text(label)
                            .font(.system(size: layout == .lanes4 ? 12 : 11, weight: .bold))
                            .foregroundColor(PadBeatsTheme.textSecondary)
                        context.draw(keyText, at: CGPoint(x: x0 + laneW * 0.5, y: hitY + 34))
                    }

                    // 4. Unified Ice Cyan tiles (+ Gold ⚡ Force Touch 2x power tiles)
                    for tile in tiles {
                        guard tile.state == .upcoming else { continue }
                        let timeUntilHit = tile.targetTime - songNow
                        guard timeUntilHit <= scrollDur + 0.10 && timeUntilHit >= -0.18 else { continue }

                        let progress = 1.0 - (timeUntilHit / scrollDur)
                        let leadY = CGFloat(progress) * hitY
                        let tileH = max(56, min(140, CGFloat(tile.durationSeconds / scrollDur) * hitY * 1.15))
                        let trailY = leadY - tileH
                        guard leadY >= 0 && trailY <= size.height else { continue }

                        let padX: CGFloat = 10
                        let x0 = CGFloat(tile.lane) * laneW + padX
                        let w = max(20, laneW - padX * 2)
                        let tileRect = CGRect(x: x0, y: trailY, width: w, height: tileH)
                        let isGold = tile.kind == .goldAccent
                        let outerColor = isGold ? PadBeatsTheme.gold : PadBeatsTheme.accent

                        if isGold {
                            let haloRect = tileRect.insetBy(dx: -5, dy: -5)
                            context.fill(Path(roundedRect: haloRect, cornerRadius: 14), with: .color(PadBeatsTheme.gold.opacity(0.28)))
                        }

                        context.fill(Path(roundedRect: tileRect, cornerRadius: 10), with: .color(outerColor))

                        let coreRect = tileRect.insetBy(dx: 5, dy: 5)
                        if coreRect.width > 6 && coreRect.height > 6 {
                            context.fill(Path(roundedRect: coreRect, cornerRadius: 7), with: .color(PadBeatsTheme.textPrimary))
                        }

                        if isGold {
                            let bolt = Text("⚡ 2x")
                                .font(.system(size: 14, weight: .black))
                                .foregroundColor(PadBeatsTheme.bgDeep)
                            context.draw(bolt, at: CGPoint(x: tileRect.midX, y: tileRect.midY))
                        }
                    }

                    // 5. Live Force Touch finger halos & grams readout on Hit Line
                    for finger in contacts {
                        let px = CGFloat(max(0.0, min(1.0, finger.normalizedX))) * size.width
                        let forceRatio = CGFloat(min(1.0, max(0.0, finger.forceGrams / 220.0)))
                        let r: CGFloat = 14 + forceRatio * 18
                        let isFirm = finger.forceGrams >= 100
                        let haloColor = isFirm ? PadBeatsTheme.gold : PadBeatsTheme.textPrimary
                        let halo = Path(ellipseIn: CGRect(x: px - r, y: hitY - r, width: r * 2, height: r * 2))
                        context.fill(halo, with: .color(haloColor.opacity(0.20 + Double(forceRatio) * 0.28)))
                        context.stroke(halo, with: .color(haloColor), lineWidth: isFirm ? 3.0 : 1.8)

                        if finger.forceGrams >= 10 {
                            let gramsText = Text("\(Int(finger.forceGrams))g")
                                .font(.system(size: 10, weight: .bold).monospacedDigit())
                                .foregroundColor(isFirm ? PadBeatsTheme.gold : PadBeatsTheme.textSecondary)
                            context.draw(gramsText, at: CGPoint(x: px, y: hitY + r + 14))
                        }
                    }

                    // 6. Crisp floating judgement popups
                    for popup in popups {
                        let age = songNow - popup.timestamp
                        let alpha = max(0.0, 1.0 - (age / 0.55))
                        let cx = (CGFloat(popup.lane) + 0.5) * laneW
                        let cy = max(24, hitY - 48 - CGFloat(age * 110.0))
                        let color: Color
                        if popup.isPowerBonus { color = PadBeatsTheme.gold }
                        else if popup.judgement == .perfect { color = PadBeatsTheme.success }
                        else if popup.judgement == .great { color = PadBeatsTheme.accent }
                        else { color = PadBeatsTheme.danger }

                        let text = Text(popup.text)
                            .font(.system(size: popup.isPowerBonus ? 20 : 15, weight: .black))
                            .foregroundColor(color.opacity(alpha))
                        context.draw(text, at: CGPoint(x: cx, y: cy))
                    }
                }
                .frame(width: highwayW, height: highwayH)
                .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var pauseModal: some View {
        VStack(spacing: 18) {
            Text("PAUSED")
                .font(.system(size: 28, weight: .black))
                .tracking(3)
                .foregroundStyle(PadBeatsTheme.textPrimary)

            HStack(spacing: 10) {
                Button("Resume") {
                    viewModel.resumeSong()
                }
                .buttonStyle(ArcadePrimaryButtonStyle(cornerRadius: 10, verticalPadding: 10, horizontalPadding: 20))

                Button("Restart") {
                    viewModel.startSong()
                }
                .buttonStyle(ArcadeGhostButtonStyle(cornerRadius: 10, verticalPadding: 10, horizontalPadding: 16))

                Button("Songs") {
                    viewModel.exitToLauncher()
                }
                .buttonStyle(ArcadeGhostButtonStyle(cornerRadius: 10, verticalPadding: 10, horizontalPadding: 16))
            }

            HStack(spacing: 14) {
                KeycapHintBadge(key: "Space", label: "Resume")
                KeycapHintBadge(key: "R", label: "Restart")
                KeycapHintBadge(key: "Esc", label: "Songs")
            }
        }
        .padding(28)
        .background(PadBeatsTheme.bgSurface.opacity(0.96), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(PadBeatsTheme.borderStrong, lineWidth: 1)
        )
    }
}
