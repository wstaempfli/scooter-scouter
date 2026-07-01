import Foundation

// Decoded with JSONDecoder.keyDecodingStrategy = .convertFromSnakeCase,
// so snake_case feed keys map to these camelCase properties automatically.

// MARK: - Swiss aggregator (GBFS v2) — sharedmobility.ch

struct AggFreeBikeStatus: Decodable {
    struct DataField: Decodable { let bikes: [AggBike] }
    let data: DataField
    let lastUpdated: Int?
    let ttl: Int?
}

struct AggBike: Decodable {
    let bikeId: String
    let lat: Double?   // GBFS allows omission for station-docked vehicles
    let lon: Double?
    let isReserved: Bool?
    let isDisabled: Bool?
    let providerId: String?
    let vehicleTypeId: String?
    let rentalUris: RentalUris?
    // Present in operators' OWN GBFS v2.3 feeds (Bird/Dott `free_bike_status`),
    // absent (→ nil) in the sharedmobility.ch aggregator feed. `currentFuelPercent`
    // is the 0…1 battery fraction; `lastReported` is epoch seconds.
    let currentFuelPercent: Double?
    let currentRangeMeters: Double?
    let lastReported: Int?
}

struct RentalUris: Decodable {
    let ios: String?
    let android: String?
}

struct AggVehicleTypes: Decodable {
    struct DataField: Decodable { let vehicleTypes: [AggVehicleType] }
    let data: DataField
}

struct AggVehicleType: Decodable {
    let vehicleTypeId: String
    let formFactor: String?
    let propulsionType: String?
    let maxRangeMeters: Double?
}

// MARK: - Stations (docked bike-share) — sharedmobility.ch

struct AggStationInformation: Decodable {
    struct DataField: Decodable { let stations: [AggStationInfo] }
    let data: DataField
}

struct AggStationInfo: Decodable {
    let stationId: String
    let name: String?
    let lat: Double?
    let lon: Double?
    let providerId: String?
    let capacity: Int?
    let rentalUris: RentalUris?
}

struct AggStationStatusFeed: Decodable {
    struct DataField: Decodable { let stations: [AggStationStatus] }
    let data: DataField
}

struct AggStationStatus: Decodable {
    let stationId: String
    let providerId: String?
    let numBikesAvailable: Int?
    let numDocksAvailable: Int?
    let isRenting: Bool?
    let isInstalled: Bool?
}

// MARK: - MobiData-BW (GBFS v3) — battery enrichment

struct V3VehicleStatus: Decodable {
    struct DataField: Decodable { let vehicles: [V3Vehicle] }
    let data: DataField
}

struct V3Vehicle: Decodable {
    let vehicleId: String
    let currentRangeMeters: Double?
    let lastReported: String?
    let vehicleTypeId: String?
}

struct V3VehicleTypes: Decodable {
    struct DataField: Decodable { let vehicleTypes: [V3VehicleType] }
    let data: DataField
}

struct V3VehicleType: Decodable {
    let vehicleTypeId: String
    let maxRangeMeters: Double?
}
