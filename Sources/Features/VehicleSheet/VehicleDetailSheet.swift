import SwiftUI

/// Lime/Voi-style bottom card shown when a vehicle is tapped: vehicle summary
/// (battery, walk distance, model/range) and a big provider-colored "Open in app" CTA.
struct VehicleDetailSheet: View {
    let vehicle: VehiclePresentation
    /// Called when the user taps the close (×) button.
    var onDismiss: () -> Void = {}

    var body: some View {
        VStack(spacing: 16) {
            header
            openButton
        }
        .padding(Theme.Pad.sheet)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.sheet, style: .continuous))
        .overlay(alignment: .topTrailing) { closeButton }
        .shadow(color: .black.opacity(0.18), radius: 16, y: -2)
        .padding(.horizontal, 10)
    }

    private var closeButton: some View {
        Button(action: onDismiss) {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.secondary)
        }
        .padding(12)
        .contentShape(Rectangle())
        .accessibilityLabel("Close")
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 14) {
            VehicleMarkerView(
                providerColor: vehicle.providerColor,
                kind: vehicle.kind,
                batteryFraction: vehicle.batteryFraction,
                isSelected: true
            )
            .padding(.top, 6)

            VStack(alignment: .leading, spacing: 3) {
                Text(vehicle.providerName)
                    .font(.headline)
                Text(vehicle.kind.displayName)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                metaLine
            }
            Spacer()
        }
    }

    private var metaLine: some View {
        HStack(spacing: 10) {
            if let f = vehicle.batteryFraction {
                Label("\(Int((f * 100).rounded()))%", systemImage: batterySymbol(f))
                    .foregroundStyle(Theme.batteryColor(f))
            }
            if let d = vehicle.distanceMeters {
                Label(distanceText(d), systemImage: "figure.walk")
                    .foregroundStyle(.secondary)
            }
            if vehicle.isReserved {
                Text("Reserved").foregroundStyle(.orange)
            }
        }
        .font(.footnote.weight(.medium))
        .padding(.top, 2)
    }

    // MARK: CTA

    private var openButton: some View {
        Button(action: vehicle.openAction) {
            HStack {
                Text(vehicle.openLabel)
                    .font(.headline)
                Image(systemName: "arrow.up.forward.app.fill")
            }
            .foregroundStyle(Theme.contrastingColor(on: vehicle.providerColor))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(vehicle.providerColor)
            .clipShape(Capsule())
        }
        .disabled(vehicle.isDisabled)
        .opacity(vehicle.isDisabled ? 0.5 : 1)
    }

    // MARK: Formatting helpers

    private func distanceText(_ meters: Double) -> String {
        if meters < 1000 { return "\(Int(meters.rounded())) m" }
        return String(format: "%.1f km", meters / 1000)
    }

    private func batterySymbol(_ f: Double) -> String {
        switch f {
        case ..<0.15: return "battery.0percent"
        case ..<0.45: return "battery.25percent"
        case ..<0.85: return "battery.75percent"
        default:      return "battery.100percent"
        }
    }

}

#Preview {
    ZStack(alignment: .bottom) {
        Color.gray.opacity(0.3).ignoresSafeArea()
        VehicleDetailSheet(vehicle: .init(
            id: "lime_zurich:1234",
            providerName: "Lime",
            providerColor: Color(hex: "#00D632"),
            kind: .scooter,
            batteryFraction: 0.36,
            distanceMeters: 180,
            isReserved: false,
            isDisabled: false,
            openLabel: "Open in Lime",
            openAction: {}
        ))
    }
}
