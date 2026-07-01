import SwiftUI

/// Everything the bottom sheet needs to render a tapped vehicle, decoupled from
/// the networking model so the UI and data layers can evolve independently.
struct VehiclePresentation: Identifiable {
    let id: String
    let providerName: String
    let providerColor: Color
    let kind: VehicleKind
    /// 0…1, or nil when the provider doesn't expose battery/range.
    let batteryFraction: Double?
    /// Straight-line distance from the user, meters. nil if location unknown.
    let distanceMeters: Double?
    let isReserved: Bool
    let isDisabled: Bool

    /// How the "Open in app" button presents (app name) and what it does.
    let openLabel: String
    let openAction: () -> Void
}
