import Foundation

/// The kind of vehicle, used to choose the marker icon. Maps from the API's
/// `vehicle_type` strings ("E-Scooter", "E-Bike", "Bike", "E-Moped", …).
enum VehicleKind: String, Codable, CaseIterable {
    case scooter
    case bike
    case moped
    case car
    case unknown

    /// Kinds shown by default. `.car`, `.unknown`, and `.moped` are off.
    /// Moped is parked until we integrate an e-moped provider (Go Green City) —
    /// re-add `.moped` here AND in `FilterSheet.kinds` to bring the category back.
    static let defaultEnabled: Set<VehicleKind> = [.scooter, .bike]

    /// SF Symbol drawn inside the marker.
    var symbolName: String {
        switch self {
        case .scooter: return "scooter"
        case .bike:    return "bicycle"
        case .moped:   return "scooter"      // no dedicated moped glyph; scooter reads well
        case .car:     return "car.fill"
        case .unknown: return "circle.fill"   // neutral dot — a "?" pin reads as broken, not informative
        }
    }

    var displayName: String {
        switch self {
        case .scooter: return "E-Scooter"
        case .bike:    return "Bike"
        case .moped:   return "Moped"
        case .car:     return "Car"
        case .unknown: return "Vehicle"
        }
    }

    /// Mapping from a GBFS `form_factor` string (scooter, bicycle, moped, …).
    init(formFactor: String?) {
        switch (formFactor ?? "").lowercased() {
        case "scooter", "scooter_standing": self = .scooter
        case "bicycle", "bike", "cargo_bicycle": self = .bike
        case "moped": self = .moped
        case "car": self = .car
        default: self = .unknown
        }
    }

    /// Best-effort mapping from the API's `vehicle_type` array. A vehicle may
    /// list several; we pick the most "rideable scooter/bike first" match.
    init(apiTypes: [String]) {
        let lower = apiTypes.map { $0.lowercased() }
        func has(_ needle: String) -> Bool { lower.contains { $0.contains(needle) } }

        if has("scooter")      { self = .scooter }
        else if has("moped")   { self = .moped }
        else if has("bike") || has("bicycle") { self = .bike }
        else if has("car")     { self = .car }
        else                   { self = .unknown }
    }
}
