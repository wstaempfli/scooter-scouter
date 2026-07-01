import CoreLocation

/// Normalized, UI-ready vehicle, merged from the aggregator feed (position,
/// type, deep link) and the v3 battery feeds (live range → battery %).
struct Vehicle: Identifiable, Equatable {
    let id: String              // aggregator bike_id, e.g. "lime_zurich:<uuid>"
    let uuid: String            // trailing UUID / code (join key to battery feeds)
    let providerId: String      // full provider id, e.g. "lime_zurich"
    let kind: VehicleKind
    let latitude: Double
    let longitude: Double
    let isReserved: Bool
    let isDisabled: Bool
    /// 0…1 live battery health, or nil when the provider doesn't expose it.
    let batteryFraction: Double?
    /// Model's spec max range (the hardware-generation signal).
    let maxRangeMeters: Double?
    let lastReported: Date?
    /// Per-vehicle deep link that opens the exact vehicle (nil for Lime/Bird).
    let rentalURI: URL?
    let vehicleTypeId: String?

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
    var brandKey: String { BrandKey.normalize(providerId) }
    var isAvailable: Bool { !isReserved && !isDisabled }
    var hasExactDeepLink: Bool { rentalURI != nil }
}
