import SwiftUI

/// A single vehicle pin: a provider-colored disc with the vehicle-type icon,
/// wrapped in a battery-health ring. This is the Lime/Voi-style marker.
///
/// Designed to work both as a Mapbox `ViewAnnotation` and rendered to a
/// `UIImage` for a `SymbolLayer` when there are many vehicles on screen.
struct VehicleMarkerView: View {
    let providerColor: Color
    let kind: VehicleKind
    /// 0…1 battery health, or `nil` when the provider doesn't expose it.
    let batteryFraction: Double?
    var isSelected: Bool = false
    /// When false, omit the battery / no-data ring (used for docked-station pins).
    var showRing: Bool = true

    private var diameter: CGFloat { isSelected ? 50 : 38 }
    private var ringWidth: CGFloat { isSelected ? 4 : 3 }
    private var iconColor: Color { Theme.contrastingColor(on: providerColor) }

    var body: some View {
        ZStack {
            if showRing { batteryRing }
            disc
            icon
        }
        .frame(width: diameter, height: diameter)
        .shadow(color: .black.opacity(0.28), radius: isSelected ? 9 : 4, y: 2)
        .animation(.spring(response: 0.32, dampingFraction: 0.72), value: isSelected)
        .animation(.spring(response: 0.32, dampingFraction: 0.72), value: diameter)
    }

    // MARK: Layers

    private var batteryRing: some View {
        ZStack {
            // Track
            Circle()
                .stroke(Color.black.opacity(0.12), lineWidth: ringWidth)
            // Health arc, starting at 12 o'clock going clockwise
            if let f = batteryFraction {
                Circle()
                    .trim(from: 0, to: max(0.02, min(1, f)))
                    .stroke(
                        Theme.batteryColor(f),
                        style: StrokeStyle(lineWidth: ringWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
            } else {
                // Unknown battery → neutral full ring (dashed) so it reads as "no data"
                Circle()
                    .stroke(
                        Color.white.opacity(0.6),
                        style: StrokeStyle(lineWidth: ringWidth, lineCap: .round, dash: [2, 4])
                    )
            }
        }
    }

    private var disc: some View {
        Circle()
            .fill(providerColor)
            .overlay(Circle().strokeBorder(.white.opacity(0.92), lineWidth: 1.5))
            .padding(ringWidth + 2)
    }

    private var icon: some View {
        Image(systemName: kind.symbolName)
            .font(.system(size: diameter * 0.42, weight: .bold))
            .foregroundStyle(iconColor)
    }
}

#Preview {
    ZStack {
        Color(red: 0.93, green: 0.93, blue: 0.94).ignoresSafeArea()
        HStack(spacing: 28) {
            VehicleMarkerView(providerColor: Color(hex: "#00D632"), kind: .scooter, batteryFraction: 0.82)
            VehicleMarkerView(providerColor: Color(hex: "#F9644B"), kind: .scooter, batteryFraction: 0.34)
            VehicleMarkerView(providerColor: Color(hex: "#005CA9"), kind: .bike, batteryFraction: 0.12)
            VehicleMarkerView(providerColor: Color(hex: "#00D632"), kind: .scooter, batteryFraction: 0.9, isSelected: true)
            VehicleMarkerView(providerColor: Color(hex: "#1A1A1A"), kind: .car, batteryFraction: nil)
        }
    }
}
