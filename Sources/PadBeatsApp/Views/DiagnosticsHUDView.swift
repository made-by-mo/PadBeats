import PadBeatsCore
import SwiftUI

struct DiagnosticsHUDView: View {
    @ObservedObject var viewModel: GameViewModel

    private let mint = Color(red: 0.0, green: 1.0, blue: 0.616)
    private let gold = Color(red: 1.0, green: 0.839, blue: 0.039)
    private let crimson = Color(red: 1.0, green: 0.25, blue: 0.35)

    var body: some View {
        let diag = viewModel.diagnostics

        HStack(spacing: 16) {
            metric("Built-In Display", diag.builtInDisplayFound ? diag.builtInDisplaySizePt : "Fallback", diag.builtInDisplayFound ? mint : gold)
            metric("Lid Angle", diag.liveLidAngleDegrees.map { "\(Int($0.rounded()))°" } ?? "N/A", diag.lidSensorAvailable ? mint : gold)
            metric("Trackpad", diag.connectedDeviceCount > 0 ? "\(diag.connectedDeviceCount) connected" : "None", diag.connectedDeviceCount > 0 ? mint : crimson)
            metric("Force Touch", diag.hasForceTouch ? "Ready" : "Off", diag.hasForceTouch ? mint : gold)
            metric("Actuator", diag.isActuatorOpen ? "Open" : "Fallback", diag.isActuatorOpen ? mint : gold)
            metric("Lock", diag.isTrackpadLocked ? "Locked" : "Free", diag.isTrackpadLocked ? gold : Color.white.opacity(0.65))

            if let primary = viewModel.activeContacts.first {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Finger (X, Y) • g").font(.system(size: 9)).foregroundStyle(Color.white.opacity(0.5))
                    Text(String(format: "(%.2f, %.2f) • %.0fg", primary.normalizedX, primary.normalizedY, primary.forceGrams))
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Color.white)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 1) {
                Text("Touch / Audio Latency").font(.system(size: 9)).foregroundStyle(Color.white.opacity(0.5))
                let tMs = diag.lastProcessingLatencyMs.map { String(format: "%.2f ms", $0) } ?? "—"
                let aMs = String(format: "%.1f ms", diag.audioOutputLatencyMs)
                Text("\(tMs) / \(aMs)")
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(mint)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.90), in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func metric(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.system(size: 9)).foregroundStyle(Color.white.opacity(0.5))
            HStack(spacing: 4) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(value)
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Color.white)
            }
        }
    }
}
