import SwiftUI

/// Bottom card shown when a docked station is tapped: provider, dock name, live
/// availability, and an "Open in <provider>" CTA (deep-links to the dock).
struct StationDetailSheet: View {
    let station: Station
    var distanceMeters: Double?
    var onOpen: () -> Void = {}
    var onDismiss: () -> Void = {}

    private var brand: Brand { ProviderRegistry.brand(for: station.providerId) }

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

    private var header: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(brand.color)
                    .overlay(Circle().strokeBorder(.white.opacity(0.92), lineWidth: 1.5))
                Image(systemName: "parkingsign")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Theme.contrastingColor(on: brand.color))
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 3) {
                Text(brand.name).font(.headline)
                Text(station.name).font(.subheadline).foregroundStyle(.secondary)
                    .lineLimit(1)
                metaLine
            }
            Spacer()
        }
    }

    private var metaLine: some View {
        HStack(spacing: 10) {
            Label(availabilityText, systemImage: "bicycle")
            if let d = distanceMeters {
                Label(distanceText(d), systemImage: "figure.walk").foregroundStyle(.secondary)
            }
        }
        .font(.footnote.weight(.medium))
        .padding(.top, 2)
    }

    private var availabilityText: String {
        let bikes = "\(station.bikesAvailable) bike\(station.bikesAvailable == 1 ? "" : "s") available"
        if let cap = station.capacity, cap > 0 { return "\(bikes) · \(cap) docks" }
        return bikes
    }

    private var openButton: some View {
        Button(action: onOpen) {
            HStack {
                Text("Open in \(brand.name)").font(.headline)
                Image(systemName: "arrow.up.forward.app.fill")
            }
            .foregroundStyle(Theme.contrastingColor(on: brand.color))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(brand.color)
            .clipShape(Capsule())
        }
        .disabled(station.bikesAvailable == 0)
        .opacity(station.bikesAvailable == 0 ? 0.5 : 1)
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

    private func distanceText(_ meters: Double) -> String {
        if meters < 1000 { return "\(Int(meters.rounded())) m" }
        return String(format: "%.1f km", meters / 1000)
    }
}
