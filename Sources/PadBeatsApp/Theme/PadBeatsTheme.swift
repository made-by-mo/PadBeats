import SwiftUI

public enum PadBeatsTheme {
    // Base neutral palette — Deep Obsidian + Elevated Charcoal + Pure White + Cool Silver
    public static let bgDeep = Color(red: 0.027, green: 0.031, blue: 0.043)      // #07080B
    public static let bgSurface = Color(red: 0.067, green: 0.075, blue: 0.098)   // #111319
    public static let bgElevated = Color(red: 0.094, green: 0.106, blue: 0.141)  // #181B24
    public static let borderSubtle = Color.white.opacity(0.08)
    public static let borderStrong = Color.white.opacity(0.18)

    public static let textPrimary = Color(red: 0.961, green: 0.969, blue: 0.980) // #F5F7FA
    public static let textSecondary = Color(red: 0.545, green: 0.573, blue: 0.639) // #8B92A3
    public static let textMuted = Color(red: 0.353, green: 0.380, blue: 0.451)   // #5A6173

    // ONE signature accent
    public static let accent = Color(red: 0.133, green: 0.902, blue: 1.000)      // #22E6FF

    // Strict semantic accents only (never decorative)
    public static let gold = Color(red: 1.000, green: 0.839, blue: 0.039)        // #FFD60A
    public static let danger = Color(red: 1.000, green: 0.231, blue: 0.361)      // #FF3B5C
    public static let success = Color(red: 0.000, green: 0.898, blue: 0.541)     // #00E58A

    // Hardware-required Trackpad Glow Mode optics (used strictly on frosted-glass reflection panels)
    public static let glowLeftBlue = Color(red: 0.000, green: 0.533, blue: 1.000)    // #0088FF
    public static let glowRightPurple = Color(red: 0.831, green: 0.000, blue: 1.000) // #D400FF
    public static let glowHitGreen = Color(red: 0.000, green: 1.000, blue: 0.333)    // #00FF55
    public static let glowMissRed = Color(red: 1.000, green: 0.063, blue: 0.125)     // #FF1020
}

struct ArcadePrimaryButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = 12
    var verticalPadding: CGFloat = 14
    var horizontalPadding: CGFloat = 28

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .black))
            .tracking(1.2)
            .foregroundStyle(PadBeatsTheme.bgDeep)
            .padding(.vertical, verticalPadding)
            .padding(.horizontal, horizontalPadding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(configuration.isPressed ? PadBeatsTheme.accent.opacity(0.82) : PadBeatsTheme.accent)
            )
            .shadow(color: PadBeatsTheme.accent.opacity(configuration.isPressed ? 0.15 : 0.32), radius: 14, y: 4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct ArcadeGhostButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = 10
    var verticalPadding: CGFloat = 8
    var horizontalPadding: CGFloat = 14

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(configuration.isPressed ? PadBeatsTheme.textPrimary : PadBeatsTheme.textPrimary.opacity(0.88))
            .padding(.vertical, verticalPadding)
            .padding(.horizontal, horizontalPadding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.14 : 0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.10), value: configuration.isPressed)
    }
}

struct KeycapHintBadge: View {
    let key: String
    let label: String

    var body: some View {
        HStack(spacing: 5) {
            Text(key)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(PadBeatsTheme.textPrimary.opacity(0.82))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(PadBeatsTheme.borderSubtle, lineWidth: 1)
                )
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(PadBeatsTheme.textMuted)
        }
    }
}
