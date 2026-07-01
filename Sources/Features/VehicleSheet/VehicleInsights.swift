import CoreLocation

/// Derives display facts (generation/range-class, distance) and builds the
/// `VehiclePresentation` the bottom sheet renders.
enum VehicleInsights {

    static func distanceMeters(from user: CLLocationCoordinate2D?, to v: Vehicle) -> Double? {
        distanceMeters(from: user, to: v.coordinate)
    }

    static func distanceMeters(from user: CLLocationCoordinate2D?, to coordinate: CLLocationCoordinate2D) -> Double? {
        guard let user else { return nil }
        return CLLocation(latitude: user.latitude, longitude: user.longitude)
            .distance(from: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude))
    }

    static func presentation(for v: Vehicle,
                             userLocation: CLLocationCoordinate2D?,
                             open: @escaping () -> Void) -> VehiclePresentation {
        let brand = ProviderRegistry.brand(for: v.providerId)
        return VehiclePresentation(
            id: v.id,
            providerName: brand.name,
            providerColor: brand.color,
            kind: v.kind,
            batteryFraction: v.batteryFraction,
            distanceMeters: distanceMeters(from: userLocation, to: v),
            isReserved: v.isReserved,
            isDisabled: v.isDisabled,
            openLabel: "Open in \(brand.name)",
            openAction: open
        )
    }
}
