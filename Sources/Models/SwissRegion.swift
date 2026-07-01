import Foundation
import CoreLocation

/// A coarse geographic bucket for the Explore stats — a Swiss city / agglomeration.
/// The GBFS feed carries no region labels, so we assign each vehicle to the nearest
/// city centre within `radiusMeters`; rural vehicles fall through (nil = "Other").
///
/// Distances use a cheap planar approximation (fine at Swiss latitudes) because this
/// runs across the whole ~20k-vehicle feed on every refresh.
struct SwissRegion: Identifiable, Hashable {
    let id: String
    let name: String
    let center: CLLocationCoordinate2D
    let radiusMeters: Double

    static func == (l: SwissRegion, r: SwissRegion) -> Bool { l.id == r.id }
    func hash(into h: inout Hasher) { h.combine(id) }

    static let all: [SwissRegion] = [
        SwissRegion(id: "zurich",     name: "Zürich",      center: .init(latitude: 47.3769, longitude: 8.5417), radiusMeters: 9_000),
        SwissRegion(id: "geneva",     name: "Geneva",      center: .init(latitude: 46.2044, longitude: 6.1432), radiusMeters: 9_000),
        SwissRegion(id: "basel",      name: "Basel",       center: .init(latitude: 47.5596, longitude: 7.5886), radiusMeters: 8_000),
        SwissRegion(id: "bern",       name: "Bern",        center: .init(latitude: 46.9480, longitude: 7.4474), radiusMeters: 8_000),
        SwissRegion(id: "lausanne",   name: "Lausanne",    center: .init(latitude: 46.5197, longitude: 6.6323), radiusMeters: 8_000),
        SwissRegion(id: "winterthur", name: "Winterthur",  center: .init(latitude: 47.5001, longitude: 8.7241), radiusMeters: 6_000),
        SwissRegion(id: "lucerne",    name: "Lucerne",     center: .init(latitude: 47.0502, longitude: 8.3093), radiusMeters: 7_000),
        SwissRegion(id: "stgallen",   name: "St. Gallen",  center: .init(latitude: 47.4245, longitude: 9.3767), radiusMeters: 7_000),
        SwissRegion(id: "lugano",     name: "Lugano",      center: .init(latitude: 46.0037, longitude: 8.9511), radiusMeters: 7_000),
        SwissRegion(id: "zug",        name: "Zug",         center: .init(latitude: 47.1662, longitude: 8.5155), radiusMeters: 6_000),
        SwissRegion(id: "biel",       name: "Biel/Bienne", center: .init(latitude: 47.1368, longitude: 7.2468), radiusMeters: 6_000),
        SwissRegion(id: "fribourg",   name: "Fribourg",    center: .init(latitude: 46.8065, longitude: 7.1616), radiusMeters: 6_000),
    ]

    /// Fast planar metres between two nearby CH coordinates.
    static func approxMeters(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        let dLat = (a.latitude - b.latitude) * 111_320
        let dLon = (a.longitude - b.longitude) * 111_320 * cos(a.latitude * .pi / 180)
        return (dLat * dLat + dLon * dLon).squareRoot()
    }

    /// The nearest region whose radius contains `coord`, else nil.
    static func assign(_ coord: CLLocationCoordinate2D) -> SwissRegion? {
        var best: (SwissRegion, Double)?
        for r in all {
            let d = approxMeters(coord, r.center)
            if d <= r.radiusMeters, d < (best?.1 ?? .greatestFiniteMagnitude) { best = (r, d) }
        }
        return best?.0
    }

    /// The nearest region name within `maxMeters` (for labelling a hotspot cell), else nil.
    static func nearestName(to coord: CLLocationCoordinate2D, maxMeters: Double = 20_000) -> String? {
        var best: (String, Double)?
        for r in all {
            let d = approxMeters(coord, r.center)
            if d < (best?.1 ?? .greatestFiniteMagnitude) { best = (r.name, d) }
        }
        if let best, best.1 <= maxMeters { return best.0 }
        return nil
    }
}
