import CoreLocation

/// A docked bike-share station (Velospot, PubliBike, nextbike, Donkey,
/// Pick-e-Bike, carvelo2go). Rendered as ONE pin with a live availability count
/// instead of stacking its co-located bikes into an un-expandable cluster — the
/// bikes at a dock are fungible, so the dock, not each anonymous bike, is what
/// the user actually picks.
struct Station: Identifiable, Equatable {
    let id: String              // station_id, e.g. "velospot:1676"
    let providerId: String      // e.g. "velospot"
    let name: String
    let latitude: Double
    let longitude: Double
    let bikesAvailable: Int
    let capacity: Int?
    /// Station deep link that opens the dock in the provider app, when provided.
    let rentalURI: URL?

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
    var brandKey: String { BrandKey.normalize(providerId) }
}
