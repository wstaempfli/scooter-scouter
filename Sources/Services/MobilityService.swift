import Foundation

/// One refresh's worth of map data: free-floating vehicles + docked stations.
struct MobilitySnapshot {
    let vehicles: [Vehicle]
    let stations: [Station]
}

/// Fetches and normalizes Swiss shared-mobility vehicles.
///
/// Strategy (see memory `shared-mobility-api`):
/// 1. Aggregator feed (`sharedmobility.ch`) = all ~22k vehicles, positions,
///    types, per-vehicle deep links — the coverage base.
/// 2. MobiData-BW v3 feeds = live `current_range_meters` for the brands that
///    expose it (Lime/Voi/Bolt/Pick-e-Bike/Carvelo/Velospot). Joined by UUID
///    to add a real battery %.
actor MobilityService {
    static let shared = MobilityService()

    private let aggregatorBase = "https://sharedmobility.ch"
    private let v3Base = "https://api.mobidata-bw.de/sharing/gbfs/v3"

    /// Docked bike-share providers (normalized brand keys). Their inventory lives
    /// at stations, so we render station pins for them and suppress their
    /// free-floating bikes (which would otherwise stack into un-expandable
    /// same-coordinate clusters). NOT bird/voi/dott — those "stations" are parking
    /// zones, and their vehicles are genuinely free-floating.
    private let dockedProviders: Set<String> =
        ["velospot", "publibike", "nextbike", "donkey", "carvelo"]

    /// Providers intentionally hidden from the app (too small to be worth showing).
    private static let excludedBrands: Set<String> = ["quickrent", "liemobil", "pickebike"]

    /// CH systems whose v3 feed exposes `current_range_meters` (battery).
    /// These are MobiData-BW v3 *system slugs* (URL path segments) — intentionally
    /// distinct from aggregator `provider_id`s. The battery join is by UUID, not name.
    private let batterySystems = [
        "lime_zurich", "lime_basel", "lime_uster",
        "voi_ch",
        "bolt_zurich", "bolt_basel",
        "carvelo2go_ch", "velospot_ch",
    ]

    /// Dott publishes its OWN GBFS v2.3 feed with `current_fuel_percent`, and its
    /// per-vehicle UUID *matches* the aggregator's (verified ~99.9% overlap). So we
    /// treat Dott exactly like the v3 systems above — battery enrichment joined by
    /// UUID onto the aggregator's Dott vehicles. CH cities, per MobilityData's
    /// systems.csv (the `<city>` path segments under `dottBase`).
    private let dottBase = "https://gbfs.api.ridedott.com/public/v2"
    private let dottCities = ["zurich", "basel", "st.-gallen", "rorschach", "romanshorn", "winterthur"]

    /// Bird also publishes its own GBFS v2.3 feed with battery — but, unlike Dott,
    /// Bird and the aggregator anonymize `bike_id` with *different* rotating UUIDs
    /// (0% overlap), and a coordinate join is only ~75% reliable (scooters cluster
    /// at parking nests). So Bird can't be UUID-enriched; instead we source Bird
    /// vehicles directly from Bird's feed (battery intrinsic to each vehicle) and
    /// drop the aggregator's Bird copies in `fetchSnapshot`. CH cities per systems.csv.
    private let birdBase = "https://mds.bird.co/gbfs/v2/public"
    private let birdCities = ["zurich", "basel", "schaffhausen", "kloten",
                              "winterthur", "uster", "biel", "grenchen", "bulle"]

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    // vehicle_types & station_information are ~static; fetch once and reuse.
    private var aggregatorTypesCache: [String: AggVehicleType]?
    private var v3MaxRangeBySystem: [String: [String: Double]] = [:]
    private var stationInfoCache: [String: AggStationInfo]?
    private var birdTypesByCity: [String: [String: AggVehicleType]] = [:]

    /// Full refresh: free-floating vehicles + docked stations. Vehicles belonging
    /// to providers we have station coverage for are dropped (the stations
    /// represent them), so docked bikes never double-render.
    func fetchSnapshot() async throws -> MobilitySnapshot {
        async let bikesTask = fetchAggregatorBikes()
        async let batteryTask = fetchBatteryMap()
        async let dottBatteryTask = fetchDottBattery()
        async let birdTask = fetchBirdVehicles()
        async let stationsTask = fetchStations()
        let types = try await aggregatorTypes()
        let bikes = try await bikesTask
        var battery = await batteryTask
        battery.merge(await dottBatteryTask) { _, new in new }   // Dott UUID enrichment
        let birdVehicles = await birdTask
        let stations = await stationsTask.filter { !Self.excludedBrands.contains($0.brandKey) }

        let stationProviders = Set(stations.map(\.brandKey))
        var vehicles = bikes
            .compactMap { normalize($0, types: types, battery: battery) }
            .filter { !stationProviders.contains($0.brandKey) && !Self.excludedBrands.contains($0.brandKey) }
        // Bird is sourced from its own battery-bearing feed; drop the aggregator's
        // Bird copies to avoid double-rendering. Guarded on a non-empty result, so a
        // Bird-feed outage degrades to "Bird without battery" rather than no Bird.
        if !birdVehicles.isEmpty {
            vehicles.removeAll { $0.brandKey == "bird" }
            vehicles += birdVehicles
        }
        return MobilitySnapshot(vehicles: vehicles, stations: stations)
    }

    // MARK: Aggregator

    private func fetchAggregatorBikes() async throws -> [AggBike] {
        let status: AggFreeBikeStatus = try await getJSON("\(aggregatorBase)/free_bike_status.json")
        return status.data.bikes
    }

    private func aggregatorTypes() async throws -> [String: AggVehicleType] {
        if let cached = aggregatorTypesCache { return cached }
        let vt: AggVehicleTypes = try await getJSON("\(aggregatorBase)/vehicle_types.json")
        let map = Dictionary(vt.data.vehicleTypes.map { ($0.vehicleTypeId, $0) },
                             uniquingKeysWith: { first, _ in first })
        aggregatorTypesCache = map
        return map
    }

    // MARK: Stations (docked bike-share)

    /// Joins station_information (name/coords/capacity, cached) with live
    /// station_status (availability), keeping only docked bike-share providers
    /// that currently have ≥1 bike. Tolerant of failure: returns [] so the
    /// docked vehicles fall back to showing individually.
    private func fetchStations() async -> [Station] {
        do {
            let info = try await stationInformation()
            let statusFeed: AggStationStatusFeed = try await getJSON("\(aggregatorBase)/station_status.json")
            var out: [Station] = []
            for s in statusFeed.data.stations {
                guard let count = s.numBikesAvailable, count > 0 else { continue }
                if s.isRenting == false || s.isInstalled == false { continue }
                guard let i = info[s.stationId], let lat = i.lat, let lon = i.lon else { continue }
                let providerId = i.providerId ?? s.providerId
                    ?? String(s.stationId.split(separator: ":").first ?? "")
                guard dockedProviders.contains(BrandKey.normalize(providerId)) else { continue }
                out.append(Station(
                    id: s.stationId,
                    providerId: providerId,
                    name: i.name ?? "Station",
                    latitude: lat,
                    longitude: lon,
                    bikesAvailable: count,
                    capacity: i.capacity,
                    rentalURI: i.rentalUris?.ios.flatMap { URL(string: $0) }
                ))
            }
            return out
        } catch {
            return []
        }
    }

    private func stationInformation() async throws -> [String: AggStationInfo] {
        if let cached = stationInfoCache { return cached }
        let feed: AggStationInformation = try await getJSON("\(aggregatorBase)/station_information.json")
        let map = Dictionary(feed.data.stations.map { ($0.stationId, $0) },
                             uniquingKeysWith: { first, _ in first })
        stationInfoCache = map
        return map
    }

    // MARK: Battery enrichment (v3) — UUID → 0…1 fraction

    private func fetchBatteryMap() async -> [String: Double] {
        await withTaskGroup(of: [String: Double].self) { group in
            for system in batterySystems {
                group.addTask { await self.batteryForSystem(system) }
            }
            var merged: [String: Double] = [:]
            for await partial in group { merged.merge(partial) { _, new in new } }
            return merged
        }
    }

    private func batteryForSystem(_ system: String) async -> [String: Double] {
        do {
            let maxRange = try await v3MaxRange(system)
            let status: V3VehicleStatus = try await getJSON("\(v3Base)/\(system)/vehicle_status")
            var out: [String: Double] = [:]
            for v in status.data.vehicles {
                guard let current = v.currentRangeMeters,
                      let typeId = v.vehicleTypeId,
                      let max = maxRange[typeId], max > 0 else { continue }
                let uuid = Self.joinKey(v.vehicleId)
                guard !uuid.isEmpty else { continue }
                out[uuid] = min(1, Swift.max(0, current / max))
            }
            return out
        } catch {
            return [:]   // tolerate per-system failure; those vehicles show "unknown"
        }
    }

    private func v3MaxRange(_ system: String) async throws -> [String: Double] {
        if let cached = v3MaxRangeBySystem[system] { return cached }
        let vt: V3VehicleTypes = try await getJSON("\(v3Base)/\(system)/vehicle_types")
        var map: [String: Double] = [:]
        for t in vt.data.vehicleTypes { if let r = t.maxRangeMeters { map[t.vehicleTypeId] = r } }
        v3MaxRangeBySystem[system] = map
        return map
    }

    // MARK: Dott battery enrichment (native v2.3 feed) — UUID → 0…1 fraction

    /// Dott's own feed exposes `current_fuel_percent` directly (no range/max math),
    /// and its UUIDs match the aggregator's, so the result merges into the same
    /// battery map the v3 systems feed and joins in `normalize` by UUID.
    private func fetchDottBattery() async -> [String: Double] {
        await withTaskGroup(of: [String: Double].self) { group in
            for city in dottCities {
                group.addTask { await self.nativeFuelMap("\(self.dottBase)/\(city)/free_bike_status.json") }
            }
            var merged: [String: Double] = [:]
            for await partial in group { merged.merge(partial) { _, new in new } }
            return merged
        }
    }

    /// uuid → battery fraction from a native GBFS v2.3 `free_bike_status` feed.
    private func nativeFuelMap(_ url: String) async -> [String: Double] {
        do {
            let status: AggFreeBikeStatus = try await getJSON(url)
            var out: [String: Double] = [:]
            for b in status.data.bikes {
                guard let fuel = b.currentFuelPercent else { continue }
                out[Self.joinKey(b.bikeId)] = min(1, max(0, fuel))
            }
            return out
        } catch {
            return [:]   // tolerate per-city failure; those vehicles show "unknown"
        }
    }

    // MARK: Bird vehicles (native v2.3 feed — own source, not aggregator-enriched)

    /// Builds Bird vehicles straight from Bird's feed (position + type + battery),
    /// because Bird's UUIDs don't match the aggregator's so it can't be enriched.
    private func fetchBirdVehicles() async -> [Vehicle] {
        await withTaskGroup(of: [Vehicle].self) { group in
            for city in birdCities {
                group.addTask { await self.birdVehicles(city: city) }
            }
            var all: [Vehicle] = []
            for await partial in group { all += partial }
            return all
        }
    }

    private func birdVehicles(city: String) async -> [Vehicle] {
        do {
            let types = try await birdTypes(city: city)
            let status: AggFreeBikeStatus = try await getJSON("\(birdBase)/\(city)/free_bike_status.json")
            return status.data.bikes.compactMap { b -> Vehicle? in
                guard let lat = b.lat, let lon = b.lon else { return nil }
                let type = b.vehicleTypeId.flatMap { types[$0] }
                return Vehicle(
                    id: b.bikeId,
                    uuid: Self.joinKey(b.bikeId),
                    providerId: "bird-\(city)",
                    kind: VehicleKind(formFactor: type?.formFactor),
                    latitude: lat,
                    longitude: lon,
                    isReserved: b.isReserved ?? false,
                    isDisabled: b.isDisabled ?? false,
                    batteryFraction: b.currentFuelPercent.map { min(1, max(0, $0)) },
                    maxRangeMeters: type?.maxRangeMeters,
                    lastReported: b.lastReported.map { Date(timeIntervalSince1970: TimeInterval($0)) },
                    rentalURI: b.rentalUris?.ios.flatMap { URL(string: $0) },   // nil — Bird has no per-vehicle link
                    vehicleTypeId: b.vehicleTypeId
                )
            }
        } catch {
            return []   // tolerate per-city failure (see fetchSnapshot's non-empty guard)
        }
    }

    private func birdTypes(city: String) async throws -> [String: AggVehicleType] {
        if let cached = birdTypesByCity[city] { return cached }
        let vt: AggVehicleTypes = try await getJSON("\(birdBase)/\(city)/vehicle_types.json")
        let map = Dictionary(vt.data.vehicleTypes.map { ($0.vehicleTypeId, $0) },
                             uniquingKeysWith: { first, _ in first })
        birdTypesByCity[city] = map
        return map
    }

    // MARK: Normalize

    private func normalize(_ b: AggBike,
                           types: [String: AggVehicleType],
                           battery: [String: Double]) -> Vehicle? {
        // GBFS allows lat/lon to be omitted for station-docked vehicles; skip
        // those rather than letting one bad row fail the entire feed decode.
        guard let lat = b.lat, let lon = b.lon else { return nil }
        let providerId = b.providerId ?? String(b.bikeId.split(separator: ":").first ?? "unknown")
        let uuid = Self.joinKey(b.bikeId)
        let type = b.vehicleTypeId.flatMap { types[$0] }

        return Vehicle(
            id: b.bikeId,
            uuid: uuid,
            providerId: providerId,
            kind: VehicleKind(formFactor: type?.formFactor),
            latitude: lat,
            longitude: lon,
            isReserved: b.isReserved ?? false,
            isDisabled: b.isDisabled ?? false,
            batteryFraction: battery[uuid],
            maxRangeMeters: type?.maxRangeMeters,
            lastReported: nil,
            rentalURI: b.rentalUris?.ios.flatMap { URL(string: $0) },
            vehicleTypeId: b.vehicleTypeId
        )
    }

    /// Join key shared by both feeds: the last `:`-separated component.
    /// Aggregator `lime_zurich:<uuid>` and v3 `LMD:Vehicle:<uuid>` both reduce to
    /// the same `<uuid>`, so battery enrichment joins reliably and symmetrically.
    static func joinKey(_ id: String) -> String {
        String(id.split(separator: ":").last ?? Substring(id))
    }

    static func brandKey(for providerId: String) -> String { BrandKey.normalize(providerId) }

    // MARK: HTTP

    private func getJSON<T: Decodable>(_ urlString: String) async throws -> T {
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 30
        req.setValue("ScooterScouter/0.1 (iOS)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try decoder.decode(T.self, from: data)
    }
}
