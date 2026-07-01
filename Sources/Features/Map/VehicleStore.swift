import SwiftUI
import CoreLocation

/// Owns the live vehicle snapshot, filters, selection, the "best ride near me"
/// ranking, and the Explore dashboard stats. Refreshes from `MobilityService` on
/// a 60-second loop.
@MainActor
final class VehicleStore: ObservableObject {
    @Published private(set) var allVehicles: [Vehicle] = []
    @Published private(set) var allStations: [Station] = []
    @Published private(set) var isLoading = false
    /// True while the map is moving and markers are catching up — drives the "Updating…" chip.
    @Published var isSyncingMarkers = false
    @Published private(set) var lastUpdated: Date?
    @Published var lastError: String?

    // Filters (recompute the cached display list when any changes)
    @Published var enabledKinds: Set<VehicleKind> = VehicleKind.defaultEnabled { didSet { recomputeDisplay() } }
    @Published var enabledBrands: Set<String> = [] { didSet { recomputeDisplay() } }   // empty = all brands
    @Published var hideLowBattery = false { didSet { recomputeDisplay() } }

    /// Cached filtered list the map renders. Recomputed only on data/filter change
    /// (never on pan/zoom), so map interaction stays smooth.
    @Published private(set) var displayVehicles: [Vehicle] = []
    @Published private(set) var displayStations: [Station] = []

    /// Whether the full-screen Explore page is showing.
    @Published var showNearbyPanel = false

    /// Explore live snapshot for the SELECTED scope (a region, or all Switzerland when
    /// `exploreRegion == nil`). Recomputed on data refresh, scope change, and location
    /// change. Filter-independent — Explore shows the full live picture, not the map's
    /// filtered lists.
    @Published private(set) var liveStats = LiveStats()

    /// The Explore scope: a Swiss city/region, or nil for all Switzerland.
    @Published var exploreRegion: SwissRegion? { didSet { recomputeScopedStats() } }
    /// Rides per region across all of Switzerland (drives the scope picker). Scope-independent.
    @Published private(set) var regionMenu: [RegionCount] = []
    /// Per-provider footprint across all of Switzerland — fleet, mix, charge, cities.
    /// Scope-independent (recomputed on data refresh only). Powers the provider drill-down.
    @Published private(set) var providerFootprints: [ProviderFootprint] = []
    /// National "superlative" awards (biggest fleet, most cities, …). Scope-independent.
    @Published private(set) var awards: [Award] = []

    /// Scoped total captured at the previous data refresh, to show a live trend arrow.
    private var trendBaseline: (scope: String, total: Int)?

    // Map state
    @Published var selected: Vehicle?
    @Published var selectedStation: Station?
    @Published var userLocation: CLLocationCoordinate2D? { didSet { recomputeScopedStats() } }

    private let service = MobilityService.shared
    private var loopTask: Task<Void, Never>?

    // MARK: Lifecycle

    func start() {
        guard loopTask == nil else { return }
        loopTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(nanoseconds: 60 * 1_000_000_000)
            }
        }
    }

    func stop() {
        loopTask?.cancel()
        loopTask = nil
    }

    func refresh() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let snapshot = try await service.fetchSnapshot()
            allVehicles = snapshot.vehicles
            allStations = snapshot.stations
            recomputeDisplay()
            recomputeStats()
            lastUpdated = Date()
            lastError = nil
            if let sel = selected { selected = snapshot.vehicles.first { $0.id == sel.id } }
            if let sel = selectedStation { selectedStation = snapshot.stations.first { $0.id == sel.id } }
        } catch {
            lastError = error.localizedDescription
        }
    }

    // MARK: Selection

    func select(_ vehicle: Vehicle) {
        selectedStation = nil
        selected = vehicle
    }

    func selectStation(_ station: Station) {
        selected = nil
        selectedStation = station
    }

    func clearSelection() {
        selected = nil
        selectedStation = nil
    }

    // MARK: Filtering

    /// Brands present in the current snapshot (free-floating vehicles + station
    /// bikes), most common first. Includes docked providers, which live only as
    /// stations — so they still appear in the provider filter.
    var availableBrands: [String] {
        var counts = Dictionary(grouping: allVehicles, by: \.brandKey).mapValues(\.count)
        for s in allStations { counts[s.brandKey, default: 0] += s.bikesAvailable }
        return counts.keys.sorted { (counts[$0] ?? 0) > (counts[$1] ?? 0) }
    }

    /// Total rentable rides currently shown: free-floating vehicles + station bikes.
    var displayRideCount: Int {
        displayVehicles.count + displayStations.reduce(0) { $0 + $1.bikesAvailable }
    }

    func filtered() -> [Vehicle] {
        allVehicles.filter { v in
            guard v.isAvailable, enabledKinds.contains(v.kind) else { return false }
            if !enabledBrands.isEmpty && !enabledBrands.contains(v.brandKey) { return false }
            if hideLowBattery, let b = v.batteryFraction, b < 0.20 { return false }
            return true
        }
    }

    /// Docked stations hold bikes, so they show only when bikes are enabled and
    /// the provider isn't filtered out. (No battery data → hideLowBattery N/A.)
    func filteredStations() -> [Station] {
        guard enabledKinds.contains(.bike) else { return [] }
        return allStations.filter { enabledBrands.isEmpty || enabledBrands.contains($0.brandKey) }
    }

    func recomputeDisplay() {
        displayVehicles = filtered()
        displayStations = filteredStations()
    }

    // MARK: Live stats (Explore dashboard)

    private static let rideableKinds: Set<VehicleKind> = [.scooter, .bike, .moped]

    /// Snapshot for one scope (a region, or all Switzerland). Filter-independent.
    struct LiveStats {
        var regionName = "Switzerland"
        var total = 0
        var providerCount = 0
        var scooters = 0
        var bikes = 0
        var mopeds = 0
        var providers: [ProviderSlice] = []
        var batteryReportingCount = 0
        var avgBattery: Double?        // 0…1 mean over reporting vehicles, nil if none
        var nearest: NearestRide?      // nil until we have a location fix
        var withinWalkCount: Int?      // rides within a 10-min walk, nil without location
        var trend: Int?                // Δ rides since the previous refresh (same scope)
        var hottest: Hotspot?          // busiest ~1 km² cell in scope
        static let walkMeters = 800.0

        struct NearestRide {
            let name: String
            let color: Color
            let kind: VehicleKind
            let meters: Double
        }
        struct Hotspot {
            let count: Int
            let placeName: String?
        }
    }

    /// One region's live ride count (for the scope picker).
    struct RegionCount: Identifiable {
        let id: String
        let name: String
        let count: Int
    }

    /// A provider's presence in one city.
    struct CityCount: Identifiable {
        let id: String
        let name: String
        let count: Int
    }

    /// A provider's full-Switzerland footprint, for the drill-down sheet.
    struct ProviderFootprint: Identifiable {
        let brandKey: String
        let name: String
        let color: Color
        let total: Int
        let scooters: Int
        let bikes: Int
        let avgBattery: Double?
        let cities: [CityCount]   // ranked, largest first
        var id: String { brandKey }
    }

    /// A playful national superlative ("Biggest fleet", …).
    struct Award: Identifiable {
        let id: String
        let symbol: String
        let title: String
        let providerName: String
        let color: Color
        let detail: String
    }

    /// Full recompute on a data refresh: scope-independent footprints/regions/awards,
    /// then the scoped snapshot, then advance the trend baseline.
    private func recomputeStats() {
        recomputeFootprints()
        recomputeScopedStats()
        trendBaseline = (exploreRegion?.id ?? "__ch__", liveStats.total)
    }

    /// Scope-independent: per-provider footprints, per-region totals, and national
    /// awards. One pass over the whole feed, assigning each vehicle to a region.
    private func recomputeFootprints() {
        var brandAgg: [String: (scoot: Int, bike: Int, total: Int, batSum: Double, batN: Int)] = [:]
        var brandRegion: [String: [String: Int]] = [:]   // brand → regionId → count
        var regionTotals: [String: Int] = [:]
        var regionName: [String: String] = [:]

        func bump(_ brand: String, kind: VehicleKind?, battery: Double?, at coord: CLLocationCoordinate2D, count: Int) {
            var a = brandAgg[brand] ?? (0, 0, 0, 0, 0)
            a.total += count
            if kind == .scooter { a.scoot += count } else if kind == .bike { a.bike += count }
            if let b = battery { a.batSum += b * Double(count); a.batN += count }
            brandAgg[brand] = a
            if let r = SwissRegion.assign(coord) {
                brandRegion[brand, default: [:]][r.id, default: 0] += count
                regionTotals[r.id, default: 0] += count
                regionName[r.id] = r.name
            }
        }

        for v in allVehicles where v.isAvailable && Self.rideableKinds.contains(v.kind) {
            bump(v.brandKey, kind: v.kind, battery: v.batteryFraction, at: v.coordinate, count: 1)
        }
        for st in allStations {
            bump(st.brandKey, kind: .bike, battery: nil, at: st.coordinate, count: st.bikesAvailable)
        }

        providerFootprints = brandAgg.map { key, a in
            let b = ProviderRegistry.brand(for: key)
            let cities = (brandRegion[key] ?? [:])
                .map { rid, c in CityCount(id: rid, name: regionName[rid] ?? rid, count: c) }
                .sorted { $0.count > $1.count }
            return ProviderFootprint(brandKey: key, name: b.name, color: b.color,
                                     total: a.total, scooters: a.scoot, bikes: a.bike,
                                     avgBattery: a.batN > 0 ? a.batSum / Double(a.batN) : nil,
                                     cities: cities)
        }.sorted { $0.total > $1.total }

        regionMenu = regionTotals
            .map { rid, c in RegionCount(id: rid, name: regionName[rid] ?? rid, count: c) }
            .sorted { $0.count > $1.count }

        awards = buildAwards(from: providerFootprints)
    }

    private func buildAwards(from footprints: [ProviderFootprint]) -> [Award] {
        guard !footprints.isEmpty else { return [] }
        var out: [Award] = []
        if let big = footprints.max(by: { $0.total < $1.total }) {
            out.append(Award(id: "fleet", symbol: "crown.fill", title: "Biggest fleet",
                             providerName: big.name, color: big.color, detail: "\(big.total.formatted()) rides"))
        }
        if let cov = footprints.max(by: { $0.cities.count < $1.cities.count }), cov.cities.count > 0 {
            out.append(Award(id: "cities", symbol: "map.fill", title: "Most cities",
                             providerName: cov.name, color: cov.color,
                             detail: "\(cov.cities.count) \(cov.cities.count == 1 ? "city" : "cities")"))
        }
        let charged = footprints.filter { $0.avgBattery != nil && $0.total >= 20 }
        if let best = charged.max(by: { ($0.avgBattery ?? 0) < ($1.avgBattery ?? 0) }), let b = best.avgBattery {
            out.append(Award(id: "charge", symbol: "bolt.fill", title: "Best charged",
                             providerName: best.name, color: best.color, detail: "\(Int((b * 100).rounded()))% avg"))
        }
        if let rare = footprints.filter({ $0.total > 0 }).min(by: { $0.total < $1.total }) {
            out.append(Award(id: "rare", symbol: "sparkles", title: "Rarest find",
                             providerName: rare.name, color: rare.color, detail: "only \(rare.total.formatted()) out"))
        }
        return out
    }

    /// Scope-dependent: the headline snapshot for the selected region (or all CH).
    /// "Near you" always reflects the user's real surroundings, ignoring scope.
    private func recomputeScopedStats() {
        let region = exploreRegion
        let availAll = allVehicles.filter { $0.isAvailable && Self.rideableKinds.contains($0.kind) }
        let avail = region == nil ? availAll : availAll.filter { SwissRegion.assign($0.coordinate)?.id == region!.id }
        let stationsInScope = region == nil ? allStations : allStations.filter { SwissRegion.assign($0.coordinate)?.id == region!.id }

        var s = LiveStats()
        s.regionName = region?.name ?? "Switzerland"
        var counts: [String: Int] = [:]
        var batterySum = 0.0
        var cells: [String: Int] = [:]
        for v in avail {
            switch v.kind {
            case .scooter: s.scooters += 1
            case .bike:    s.bikes += 1
            case .moped:   s.mopeds += 1
            default:       break
            }
            counts[v.brandKey, default: 0] += 1
            if let b = v.batteryFraction { batterySum += b; s.batteryReportingCount += 1 }
            cells[cellKey(v.coordinate), default: 0] += 1
        }
        for st in stationsInScope {
            s.bikes += st.bikesAvailable
            counts[st.brandKey, default: 0] += st.bikesAvailable
        }
        s.total = s.scooters + s.bikes + s.mopeds
        s.avgBattery = s.batteryReportingCount > 0 ? batterySum / Double(s.batteryReportingCount) : nil
        s.providers = counts
            .map { key, count in
                let b = ProviderRegistry.brand(for: key)
                return ProviderSlice(brandKey: key, name: b.name, color: b.color, count: count)
            }
            .sorted { $0.count > $1.count }
        s.providerCount = s.providers.count

        if let (key, c) = cells.max(by: { $0.value < $1.value }), c >= 5 {
            s.hottest = LiveStats.Hotspot(count: c, placeName: SwissRegion.nearestName(to: cellCenter(key)))
        }

        // Near you — always the user's true surroundings (unscoped).
        if let user = userLocation {
            var nearest: (Vehicle, Double)?
            var within = 0
            for v in availAll {
                guard let d = VehicleInsights.distanceMeters(from: user, to: v.coordinate) else { continue }
                if d <= LiveStats.walkMeters { within += 1 }
                if d < (nearest?.1 ?? .greatestFiniteMagnitude) { nearest = (v, d) }
            }
            for st in allStations {
                if let d = VehicleInsights.distanceMeters(from: user, to: st.coordinate),
                   d <= LiveStats.walkMeters { within += st.bikesAvailable }
            }
            s.withinWalkCount = within
            if let (v, d) = nearest {
                let b = ProviderRegistry.brand(for: v.brandKey)
                s.nearest = LiveStats.NearestRide(name: b.name, color: b.color, kind: v.kind, meters: d)
            }
        }

        // Trend vs the previous refresh, only when the scope matches the baseline.
        if let base = trendBaseline, base.scope == (region?.id ?? "__ch__") { s.trend = s.total - base.total }

        liveStats = s
    }

    /// ~1 km² grid cell key (lon step widened for CH latitude ≈ 47°N).
    private func cellKey(_ c: CLLocationCoordinate2D) -> String {
        "\(Int((c.latitude / 0.009).rounded())):\(Int((c.longitude / 0.013).rounded()))"
    }
    private func cellCenter(_ key: String) -> CLLocationCoordinate2D {
        let p = key.split(separator: ":")
        return CLLocationCoordinate2D(latitude: (Double(p.first ?? "0") ?? 0) * 0.009,
                                      longitude: (Double(p.last ?? "0") ?? 0) * 0.013)
    }

    /// One slice per provider for the stats share bar + legend, largest first.
    struct ProviderSlice: Identifiable {
        let brandKey: String
        let name: String
        let color: Color
        let count: Int
        var id: String { brandKey }
    }

    // MARK: Best ride near me

    /// Routes to the NEAREST eligible vehicle — a scooter or bike whose *known*
    /// battery is ≥20% (unknown battery is kept; many providers don't report it).
    /// Battery is only a cutoff, never a tiebreaker, so it won't send you to a
    /// farther vehicle just because it happens to be more charged.
    func bestRide() -> Vehicle? {
        guard let user = userLocation else { return nil }
        return filtered()
            .filter { ($0.kind == .scooter || $0.kind == .bike)
                && ($0.batteryFraction.map { $0 >= 0.20 } ?? true) }
            .min { distance($0, user) < distance($1, user) }
    }

    private func distance(_ v: Vehicle, _ user: CLLocationCoordinate2D) -> Double {
        VehicleInsights.distanceMeters(from: user, to: v) ?? .greatestFiniteMagnitude
    }
}
