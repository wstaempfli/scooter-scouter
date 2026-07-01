import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Full-screen "Explore" page: a light, glanceable dashboard of *cool facts* about
/// shared mobility across Switzerland right now. A region scope selector re-lenses
/// every card (default: all Switzerland); the provider leaderboard drills down into
/// each provider's footprint. No map or radius picker — scouting a specific place is
/// what the main map's search is for.
struct ExploreScreen: View {
    @ObservedObject var store: VehicleStore
    @State private var animateIn = false
    @State private var selectedFootprint: VehicleStore.ProviderFootprint?

    private let scooterColor = Color(hex: "#5145E5")
    private let bikeColor = Color(hex: "#22B07D")
    private let mopedColor = Color(hex: "#EF8A3B")

    private var stats: VehicleStore.LiveStats { store.liveStats }

    var body: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    if !store.regionMenu.isEmpty {
                        scopeChips.padding(.horizontal, -16)
                    }
                    if stats.total == 0 {
                        emptyCard
                    } else {
                        heroCard
                        mixCard
                        providersCard
                        if !store.awards.isEmpty { awardsCard }
                        if let h = stats.hottest { hotspotCard(h) }
                        if stats.avgBattery != nil { chargeCard }
                        if store.userLocation != nil { nearYouCard }
                        footerNote
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
            }
        }
        .onAppear { animateIn = true }
        .sheet(item: $selectedFootprint) { fp in
            ProviderDetailSheet(footprint: fp)
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    LivePulse(active: store.lastError == nil)
                    Text(store.lastError == nil ? "LIVE" : "OFFLINE")
                        .font(.caption2.weight(.bold)).tracking(0.8)
                        .foregroundStyle(.secondary)
                }
                Text("Explore").font(.largeTitle.weight(.bold))
                Text("Shared mobility across Switzerland, right now.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            Button { store.showNearbyPanel = false } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2).symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain).accessibilityLabel("Close")
        }
        .padding(.top, 8)
    }

    // MARK: Scope selector

    private var scopeChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                scopeChip("Switzerland", selected: store.exploreRegion == nil) { store.exploreRegion = nil }
                ForEach(orderedRegions) { rc in
                    scopeChip(rc.name, selected: store.exploreRegion?.id == rc.id) {
                        store.exploreRegion = SwissRegion.all.first { $0.id == rc.id }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    /// Regions ranked by ride count, with the user's own region pulled to the front.
    private var orderedRegions: [VehicleStore.RegionCount] {
        var menu = store.regionMenu
        if let uid = store.userLocation.flatMap({ SwissRegion.assign($0) })?.id,
           let idx = menu.firstIndex(where: { $0.id == uid }) {
            menu.insert(menu.remove(at: idx), at: 0)
        }
        return menu
    }

    private func scopeChip(_ text: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(selected ? Color.white : Color.primary)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(selected ? Color.accentColor : Color(uiColor: .secondarySystemGroupedBackground),
                            in: Capsule())
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.2), value: selected)
    }

    // MARK: Hero — the live pulse

    private var heroCard: some View {
        card {
            VStack(alignment: .leading, spacing: 3) {
                CountingNumber(value: animateIn ? Double(stats.total) : 0)
                    .font(.system(size: 56, weight: .heavy, design: .rounded))
                    .animation(.easeOut(duration: 0.9), value: animateIn)
                    .animation(.easeOut(duration: 0.5), value: stats.total)
                Text("rides available right now")
                    .font(.headline).foregroundStyle(.secondary)
                Text(stats.regionName == "Switzerland"
                     ? "across \(stats.providerCount) providers in Switzerland"
                     : "in \(stats.regionName) · \(stats.providerCount) providers")
                    .font(.subheadline).foregroundStyle(.tertiary)
                    .padding(.top, 2)
                if let t = stats.trend, t != 0 {
                    Label("\(t > 0 ? "+" : "")\(t.formatted()) since last update",
                          systemImage: t > 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(t > 0 ? .green : .orange)
                        .padding(.top, 4)
                }
            }
        }
    }

    // MARK: The mix — scooters vs bikes

    private var mixCard: some View {
        card {
            VStack(alignment: .leading, spacing: 12) {
                cardTitle("The mix", systemImage: "chart.pie.fill")
                shareBar(segments: mixSegments)
                HStack(alignment: .top, spacing: 18) {
                    mixLabel("scooter", "scooters", stats.scooters, scooterColor)
                    mixLabel("bicycle", "bikes", stats.bikes, bikeColor)
                    if stats.mopeds > 0 { mixLabel("scooter", "mopeds", stats.mopeds, mopedColor) }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var mixSegments: [(Color, Int)] {
        var segs: [(Color, Int)] = [(scooterColor, stats.scooters), (bikeColor, stats.bikes)]
        if stats.mopeds > 0 { segs.append((mopedColor, stats.mopeds)) }
        return segs
    }

    private func mixLabel(_ symbol: String, _ name: String, _ count: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.caption).foregroundStyle(color)
                Text(pct(count)).font(.subheadline.weight(.bold)).monospacedDigit()
            }
            Text("\(count.formatted()) \(name)").font(.caption).foregroundStyle(.secondary)
        }
    }

    private func pct(_ count: Int) -> String {
        guard stats.total > 0 else { return "0%" }
        return "\(Int((Double(count) / Double(stats.total) * 100).rounded()))%"
    }

    // MARK: Provider leaderboard (tap → footprint)

    private var providersCard: some View {
        let top = Array(stats.providers.prefix(6))
        let maxCount = top.first?.count ?? 1
        let rest = stats.providers.count - top.count
        return card {
            VStack(alignment: .leading, spacing: 10) {
                cardTitle("Who’s out there", systemImage: "list.number")
                VStack(spacing: 7) {
                    ForEach(top) { p in
                        Button { selectedFootprint = footprint(for: p.brandKey) } label: {
                            providerRow(p, maxCount: maxCount)
                        }
                        .buttonStyle(.plain)
                        .disabled(footprint(for: p.brandKey) == nil)
                    }
                }
                Text(rest > 0 ? "+\(rest) more · tap a provider to see where it operates"
                              : "Tap a provider to see where it operates")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func footprint(for brandKey: String) -> VehicleStore.ProviderFootprint? {
        store.providerFootprints.first { $0.brandKey == brandKey }
    }

    private func providerRow(_ p: VehicleStore.ProviderSlice, maxCount: Int) -> some View {
        GeometryReader { geo in
            let frac = CGFloat(p.count) / CGFloat(max(maxCount, 1))
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(p.color.opacity(0.18))
                    .frame(width: max(30, (animateIn ? frac : 0) * geo.size.width))
                HStack(spacing: 9) {
                    Circle().fill(p.color).frame(width: 9, height: 9)
                    Text(p.name).font(.subheadline.weight(.medium)).lineLimit(1)
                    Spacer(minLength: 8)
                    Text(p.count.formatted()).font(.subheadline.weight(.semibold)).monospacedDigit()
                    Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 11)
            }
        }
        .frame(height: 34)
        .animation(.easeOut(duration: 0.7), value: animateIn)
    }

    // MARK: Awards (national superlatives)

    private var awardsCard: some View {
        card {
            VStack(alignment: .leading, spacing: 12) {
                cardTitle("Right now in Switzerland", systemImage: "trophy.fill")
                VStack(spacing: 10) {
                    ForEach(store.awards) { a in
                        HStack(spacing: 11) {
                            iconBadge(a.symbol, a.color)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(a.title).font(.caption).foregroundStyle(.secondary)
                                Text(a.providerName).font(.subheadline.weight(.semibold))
                            }
                            Spacer(minLength: 8)
                            Text(a.detail).font(.caption.weight(.medium))
                                .foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                }
            }
        }
    }

    // MARK: Hotspot

    private func hotspotCard(_ h: VehicleStore.LiveStats.Hotspot) -> some View {
        card {
            HStack(spacing: 11) {
                iconBadge("flame.fill", .orange)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Busiest spot right now").font(.caption).foregroundStyle(.secondary)
                    Text(h.placeName != nil ? "Near \(h.placeName!)" : "One packed square kilometre")
                        .font(.subheadline.weight(.semibold))
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(h.count.formatted()).font(.subheadline.weight(.bold)).monospacedDigit()
                    Text("in 1 km²").font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: Fleet charge

    private var chargeCard: some View {
        let frac = stats.avgBattery ?? 0
        return card {
            HStack(spacing: 16) {
                ChargeRing(fraction: frac, animate: animateIn)
                    .frame(width: 76, height: 76)
                VStack(alignment: .leading, spacing: 3) {
                    cardTitle("Average charge", systemImage: "bolt.fill")
                    Text("Across \(stats.batteryReportingCount.formatted()) vehicles that report battery.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: Near you (the one small personal touch)

    private var nearYouCard: some View {
        card {
            VStack(alignment: .leading, spacing: 12) {
                cardTitle("Near you", systemImage: "location.fill")
                if let n = stats.nearest {
                    HStack(spacing: 11) {
                        ZStack {
                            Circle().fill(n.color.opacity(0.18)).frame(width: 40, height: 40)
                            Image(systemName: n.kind.symbolName)
                                .font(.system(size: 17, weight: .semibold)).foregroundStyle(n.color)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Closest ride").font(.caption).foregroundStyle(.secondary)
                            Text("\(n.name) \(n.kind.displayName.lowercased())")
                                .font(.subheadline.weight(.semibold))
                        }
                        Spacer(minLength: 8)
                        Text(meters(n.meters)).font(.subheadline.weight(.bold)).monospacedDigit()
                    }
                }
                if let w = stats.withinWalkCount {
                    Divider().opacity(0.5)
                    HStack(spacing: 8) {
                        Image(systemName: "figure.walk").foregroundStyle(.secondary)
                        Text("**\(w.formatted())** rides within a 10-minute walk")
                            .font(.subheadline)
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    private var footerNote: some View {
        Text("Live from public GBFS feeds · updates every minute")
            .font(.caption2).foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, 4)
    }

    private var emptyCard: some View {
        card {
            if store.lastError != nil {
                VStack(alignment: .leading, spacing: 8) {
                    cardTitle("Offline", systemImage: "wifi.slash")
                    Text("Can’t reach the live feed right now.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            } else {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Counting rides across Switzerland…")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: Shared building blocks

    private func iconBadge(_ symbol: String, _ color: Color) -> some View {
        ZStack {
            Circle().fill(color.opacity(0.18)).frame(width: 34, height: 34)
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(color)
        }
    }

    private func cardTitle(_ text: String, systemImage: String) -> some View {
        Label(text, systemImage: systemImage)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
    }

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(Color(uiColor: .secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
    }

    private func shareBar(segments: [(Color, Int)]) -> some View {
        let sum = max(segments.reduce(0) { $0 + $1.1 }, 1)
        return GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, seg in
                    seg.0.frame(width: seg.1 == 0 ? 0 : max(3, geo.size.width * CGFloat(seg.1) / CGFloat(sum)))
                }
            }
        }
        .frame(height: 12)
        .clipShape(Capsule())
    }

    private func meters(_ m: Double) -> String {
        m < 1000 ? "\(Int(m.rounded())) m" : String(format: "%.1f km", m / 1000)
    }
}

// MARK: - Provider footprint drill-down

/// Bottom sheet shown when a provider row is tapped: fleet size, vehicle mix, average
/// charge, and the ranked list of cities the provider operates in ("where they are").
struct ProviderDetailSheet: View {
    let footprint: VehicleStore.ProviderFootprint
    @Environment(\.dismiss) private var dismiss

    private let scooterColor = Color(hex: "#5145E5")
    private let bikeColor = Color(hex: "#22B07D")

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                mixSection
                if let b = footprint.avgBattery { chargeSection(b) }
                citiesSection
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var header: some View {
        HStack(spacing: 13) {
            ZStack {
                Circle().fill(footprint.color).frame(width: 46, height: 46)
                Image(systemName: footprint.scooters >= footprint.bikes ? "scooter" : "bicycle")
                    .font(.system(size: 18, weight: .bold)).foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(footprint.name).font(.title2.weight(.bold))
                Text("\(footprint.total.formatted()) rides live across Switzerland")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }

    private var mixSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("VEHICLE MIX")
            let sum = max(footprint.scooters + footprint.bikes, 1)
            GeometryReader { geo in
                HStack(spacing: 2) {
                    scooterColor.frame(width: footprint.scooters == 0 ? 0 : max(3, geo.size.width * CGFloat(footprint.scooters) / CGFloat(sum)))
                    bikeColor.frame(width: footprint.bikes == 0 ? 0 : max(3, geo.size.width * CGFloat(footprint.bikes) / CGFloat(sum)))
                }
            }
            .frame(height: 12).clipShape(Capsule())
            HStack(spacing: 18) {
                tag("scooter", footprint.scooters, "scooters", scooterColor)
                tag("bicycle", footprint.bikes, "bikes", bikeColor)
                Spacer(minLength: 0)
            }
        }
    }

    private func chargeSection(_ b: Double) -> some View {
        HStack(spacing: 14) {
            ChargeRing(fraction: b, animate: true).frame(width: 60, height: 60)
            VStack(alignment: .leading, spacing: 2) {
                sectionLabel("AVERAGE CHARGE")
                Text("Across this fleet’s vehicles that report battery.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }

    private var citiesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("OPERATES IN")
            if footprint.cities.isEmpty {
                Text("Spread across smaller towns — no single hub.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                let maxCount = footprint.cities.first?.count ?? 1
                VStack(spacing: 7) {
                    ForEach(footprint.cities.prefix(10)) { c in cityRow(c, maxCount: maxCount) }
                }
                if footprint.cities.count > 10 {
                    Text("+\(footprint.cities.count - 10) more").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func cityRow(_ c: VehicleStore.CityCount, maxCount: Int) -> some View {
        GeometryReader { geo in
            let frac = CGFloat(c.count) / CGFloat(max(maxCount, 1))
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(footprint.color.opacity(0.16))
                    .frame(width: max(28, frac * geo.size.width))
                HStack {
                    Text(c.name).font(.subheadline.weight(.medium))
                    Spacer()
                    Text(c.count.formatted()).font(.subheadline.weight(.semibold)).monospacedDigit()
                }
                .padding(.horizontal, 11)
            }
        }
        .frame(height: 32)
    }

    private func tag(_ symbol: String, _ count: Int, _ name: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.caption).foregroundStyle(color)
            Text(count.formatted()).font(.subheadline.weight(.bold)).monospacedDigit()
            Text(name).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text).font(.caption2.weight(.bold)).tracking(0.6).foregroundStyle(.secondary)
    }
}

// MARK: - Small delightful bits

/// A number that tweens from its old value to its new one when animated — used for
/// the hero count-up. `Animatable` redraws the `Text` each frame as `value` interpolates.
private struct CountingNumber: View, Animatable {
    var value: Double
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }
    var body: some View {
        Text(Int(value.rounded()).formatted())
            .monospacedDigit()
    }
}

/// A circular battery gauge that sweeps to `fraction` on appear.
private struct ChargeRing: View {
    var fraction: Double
    var animate: Bool
    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.10), lineWidth: 8)
            Circle().trim(from: 0, to: animate ? fraction : 0)
                .stroke(Theme.batteryColor(fraction), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.9), value: animate)
            Text("\(Int((fraction * 100).rounded()))%")
                .font(.subheadline.weight(.bold)).monospacedDigit()
        }
    }
}

/// A softly pulsing "live" dot.
private struct LivePulse: View {
    var active: Bool
    @State private var on = false
    var body: some View {
        Circle()
            .fill(active ? Color.green : Color.secondary)
            .frame(width: 8, height: 8)
            .opacity(active ? (on ? 0.35 : 1) : 0.5)
            .animation(active ? .easeInOut(duration: 0.9).repeatForever(autoreverses: true) : .default, value: on)
            .onAppear { on = true }
    }
}
