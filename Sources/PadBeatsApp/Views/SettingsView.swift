import PadBeatsCore
import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: GameViewModel

    var body: some View {
        VStack(spacing: 20) {
            // Top bar
            HStack(spacing: 16) {
                Button {
                    viewModel.closeSettings()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.left")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Back")
                    }
                }
                .buttonStyle(ArcadeGhostButtonStyle(cornerRadius: 8, verticalPadding: 7, horizontalPadding: 13))

                Text("Preferences")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(PadBeatsTheme.textPrimary)

                Spacer()
            }

            if let msg = viewModel.statusMessage {
                HStack {
                    Text(msg)
                        .font(.system(size: 12))
                        .foregroundStyle(PadBeatsTheme.textPrimary.opacity(0.9))
                    Spacer()
                    Button("Dismiss") { viewModel.statusMessage = nil }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(PadBeatsTheme.accent)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(PadBeatsTheme.bgSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1))
            }

            HStack(alignment: .top, spacing: 20) {
                gameplayColumn
                    .frame(maxWidth: .infinity)
                audioAndHardwareColumn
                    .frame(maxWidth: .infinity)
            }

            if viewModel.showDiagnosticsHUD {
                DiagnosticsHUDView(viewModel: viewModel)
            }

            Spacer(minLength: 0)

            HStack {
                Text("Preferences auto-saved")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(PadBeatsTheme.textMuted)
                Spacer()
                KeycapHintBadge(key: "Esc", label: "Back")
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PadBeatsTheme.bgDeep)
        .preferredColorScheme(.dark)
    }

    private var gameplayColumn: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Gameplay & Guide")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(PadBeatsTheme.textPrimary)
                Text("Choose how you read notes and how strict scoring runs.")
                    .font(.system(size: 12))
                    .foregroundStyle(PadBeatsTheme.textSecondary)
            }

            // Play Mode switch
            HStack {
                Text("Play Mode")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(PadBeatsTheme.textPrimary)
                Spacer()
                HStack(spacing: 2) {
                    modeButton(.directScreen, label: "Direct Screen")
                    modeButton(.trackpadGlow, label: "Trackpad Glow")
                }
                .padding(3)
                .background(PadBeatsTheme.bgDeep, in: Capsule())
                .overlay(Capsule().strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1))
            }

            // Live animated How-to-Hit guide
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("How to Hit")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(PadBeatsTheme.textPrimary)
                    Spacer()
                    Text(viewModel.playMode == .directScreen ? "\(viewModel.laneLayout.displayName) Highway" : "1×2 Reflection")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(PadBeatsTheme.accent)
                }
                ModeHowToPlayPreview(playMode: viewModel.playMode)
            }

            // Lane layout
            HStack {
                Text("Lane Layout")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(PadBeatsTheme.textPrimary)
                Spacer()
                if viewModel.playMode == .trackpadGlow {
                    Text("1×2 (Locked for Glow)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(PadBeatsTheme.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(PadBeatsTheme.bgDeep, in: Capsule())
                        .overlay(Capsule().strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1))
                } else {
                    HStack(spacing: 2) {
                        ForEach(LaneLayout.allCases) { layout in
                            let active = layout == viewModel.laneLayout
                            Button {
                                viewModel.setLaneLayout(layout)
                            } label: {
                                Text(layout.displayName)
                                    .font(.system(size: 12, weight: active ? .bold : .medium))
                                    .foregroundStyle(active ? PadBeatsTheme.bgDeep : PadBeatsTheme.textSecondary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 6)
                                    .background(active ? PadBeatsTheme.textPrimary : Color.clear, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(PadBeatsTheme.bgDeep, in: Capsule())
                    .overlay(Capsule().strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1))
                }
            }

            // Rule Mode segmented selector
            HStack {
                Text("Rule")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(PadBeatsTheme.textPrimary)
                Spacer()
                HStack(spacing: 2) {
                    ForEach(GameRuleMode.allCases) { rule in
                        let active = viewModel.ruleMode == rule
                        Button {
                            viewModel.ruleMode = rule
                        } label: {
                            Text(rule == .zen ? "Zen (No Fail)" : rule.displayName)
                                .font(.system(size: 11, weight: active ? .bold : .medium))
                                .foregroundStyle(active ? PadBeatsTheme.bgDeep : PadBeatsTheme.textSecondary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(active ? ruleAccent(rule) : Color.clear, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(PadBeatsTheme.bgDeep, in: Capsule())
                .overlay(Capsule().strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1))
            }
        }
        .padding(20)
        .background(PadBeatsTheme.bgSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1))
    }

    private func ruleAccent(_ rule: GameRuleMode) -> Color {
        switch rule {
        case .standard: return PadBeatsTheme.textPrimary
        case .zen: return PadBeatsTheme.accent
        case .suddenDeath: return PadBeatsTheme.danger
        }
    }

    private func modeButton(_ mode: PlayMode, label: String) -> some View {
        let active = viewModel.playMode == mode
        return Button {
            viewModel.setPlayMode(mode)
        } label: {
            Text(label)
                .font(.system(size: 11, weight: active ? .bold : .medium))
                .foregroundStyle(active ? PadBeatsTheme.bgDeep : PadBeatsTheme.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(active ? PadBeatsTheme.accent : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var audioAndHardwareColumn: some View {
        VStack(spacing: 16) {
            // Audio & Haptics card
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Audio & Haptics")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(PadBeatsTheme.textPrimary)
                    Text("Tactile Force Touch feedback and rhythm backing.")
                        .font(.system(size: 12))
                        .foregroundStyle(PadBeatsTheme.textSecondary)
                }

                Toggle("Backing Drum Groove", isOn: Binding(
                    get: { viewModel.backingDrumsEnabled },
                    set: { _ in viewModel.toggleBackingDrums() }
                ))
                .font(.system(size: 13))
                .tint(PadBeatsTheme.accent)

                Toggle("Hit Haptics", isOn: Binding(
                    get: { viewModel.hitHapticsEnabled },
                    set: { viewModel.setHitHapticsEnabled($0) }
                ))
                .font(.system(size: 13))
                .tint(PadBeatsTheme.accent)

                Toggle("Haptic Beat Pulse (Glow Mode)", isOn: $viewModel.hapticBeatPulseEnabled)
                    .font(.system(size: 13))
                    .tint(PadBeatsTheme.accent)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PadBeatsTheme.bgSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1))

            // Hardware card
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Hardware")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(PadBeatsTheme.textPrimary)
                    Text("MacBook Pro sensors and permission status.")
                        .font(.system(size: 12))
                        .foregroundStyle(PadBeatsTheme.textSecondary)
                }

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Lid Angle")
                            .font(.system(size: 11))
                            .foregroundStyle(PadBeatsTheme.textSecondary)
                        Text(viewModel.lidSensorAvailable ? "\(Int(viewModel.liveLidAngleDegrees.rounded()))°" : "N/A")
                            .font(.system(size: 20, weight: .bold).monospacedDigit())
                            .foregroundStyle(PadBeatsTheme.textPrimary)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PadBeatsTheme.bgDeep.opacity(0.75), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1))

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Accessibility")
                            .font(.system(size: 11))
                            .foregroundStyle(PadBeatsTheme.textSecondary)
                        HStack(spacing: 6) {
                            Circle()
                                .fill(viewModel.isAccessibilityTrusted ? PadBeatsTheme.success : PadBeatsTheme.gold)
                                .frame(width: 7, height: 7)
                            Text(viewModel.isAccessibilityTrusted ? "Granted" : "Required")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(viewModel.isAccessibilityTrusted ? PadBeatsTheme.success : PadBeatsTheme.gold)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PadBeatsTheme.bgDeep.opacity(0.75), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1))
                }

                if !viewModel.isAccessibilityTrusted {
                    HStack(spacing: 8) {
                        Button("Open Accessibility Settings") {
                            viewModel.grantAccessibilityPermission()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .foregroundStyle(PadBeatsTheme.bgDeep)
                        .background(PadBeatsTheme.gold, in: RoundedRectangle(cornerRadius: 8))

                        Button("Reveal App") {
                            viewModel.revealAppInFinder()
                        }
                        .buttonStyle(ArcadeGhostButtonStyle(cornerRadius: 8, verticalPadding: 8, horizontalPadding: 12))
                    }
                }

                Toggle("Show Diagnostics HUD", isOn: $viewModel.showDiagnosticsHUD)
                    .font(.system(size: 13))
                    .tint(PadBeatsTheme.accent)

                Button {
                    viewModel.resetTiltTourPreference()
                } label: {
                    Text("Reset Tilt Tour")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(ArcadeGhostButtonStyle(cornerRadius: 10, verticalPadding: 10, horizontalPadding: 16))
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PadBeatsTheme.bgSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1))
        }
    }
}
