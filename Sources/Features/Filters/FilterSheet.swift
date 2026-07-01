import SwiftUI

/// Filters: which vehicle types, which providers, and whether to hide
/// nearly-empty vehicles. Custom chip/card UI (not a stock Form) with a live
/// "Show N rides" action that reflects the current selection.
struct FilterSheet: View {
    @ObservedObject var store: VehicleStore
    @Environment(\.dismiss) private var dismiss
    @State private var showAbout = false

    private let kinds: [VehicleKind] = [.scooter, .bike]
    private let scooterColor = Color(hex: "#5145E5")
    private let bikeColor = Color(hex: "#22B07D")
    private let batteryColor = Color(hex: "#F5A623")

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    vehicleSection
                    providerSection
                    batterySection
                    aboutLink
                }
                .padding(20)
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if anyActive {
                    ToolbarItem(placement: .topBarLeading) { Button("Reset", action: reset) }
                }
            }
            .safeAreaInset(edge: .bottom) { doneBar }
            .sheet(isPresented: $showAbout) { AboutSheet() }
        }
    }

    // MARK: Vehicle type — two selectable cards

    private var vehicleSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            header("Vehicle type")
            HStack(spacing: 12) {
                ForEach(kinds, id: \.self) { kind in kindCard(kind) }
            }
        }
    }

    private func kindCard(_ kind: VehicleKind) -> some View {
        let on = store.enabledKinds.contains(kind)
        let tint = kind == .scooter ? scooterColor : bikeColor
        return Button {
            if on { store.enabledKinds.remove(kind) } else { store.enabledKinds.insert(kind) }
        } label: {
            VStack(spacing: 8) {
                Image(systemName: kind.symbolName).font(.title2.weight(.semibold))
                Text(kind == .scooter ? "Scooters" : "Bikes").font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity).padding(.vertical, 18)
            .foregroundStyle(on ? tint : .secondary)
            .background(on ? tint.opacity(0.14) : Color.primary.opacity(0.04),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(on ? tint.opacity(0.9) : Color.primary.opacity(0.08), lineWidth: on ? 2 : 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: Providers — brand-coloured chips

    private var providerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                header("Providers")
                Spacer()
                Button(store.enabledBrands.isEmpty ? "Deselect all" : "Select all") {
                    store.enabledBrands = store.enabledBrands.isEmpty ? [Self.noneSentinel] : []
                }
                .font(.subheadline.weight(.medium))
            }
            if store.availableBrands.isEmpty {
                Text("Loading…").font(.subheadline).foregroundStyle(.secondary)
            } else {
                FlowLayout(spacing: 8) {
                    ForEach(store.availableBrands, id: \.self) { key in brandChip(key) }
                }
            }
        }
    }

    private func brandChip(_ key: String) -> some View {
        let brand = ProviderRegistry.brand(for: key)
        let on = store.enabledBrands.isEmpty || store.enabledBrands.contains(key)
        let tint = brand.color.vivid()
        return Button { toggleBrand(key) } label: {
            HStack(spacing: 6) {
                if on {
                    Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(tint)
                } else {
                    Circle().fill(tint).frame(width: 9, height: 9)
                }
                Text(brand.name).font(.subheadline.weight(.semibold))
                    .foregroundStyle(on ? .primary : .secondary)
            }
            .padding(.horizontal, 13).padding(.vertical, 9)
            // Matches the vehicle-type cards: a soft brand-tinted fill + brand outline
            // when on, a faint neutral chip with a small brand dot when filtered out
            // (dimmed but still legible).
            .background(on ? brand.color.opacity(0.16) : Color.primary.opacity(0.04), in: Capsule())
            .overlay(Capsule().strokeBorder(on ? tint.opacity(0.9) : Color.primary.opacity(0.12),
                                            lineWidth: on ? 1.5 : 1))
            .opacity(on ? 1 : 0.6)
        }
        .buttonStyle(.plain)
    }

    // MARK: Battery

    private var batterySection: some View {
        let on = store.hideLowBattery
        return VStack(alignment: .leading, spacing: 12) {
            header("Battery")
            // A selectable card in the same tinted-outline language as the vehicle
            // cards, rather than a stock toggle switch.
            Button { store.hideLowBattery.toggle() } label: {
                HStack(spacing: 12) {
                    Image(systemName: "battery.25").font(.title3.weight(.semibold))
                        .foregroundStyle(on ? batteryColor : .secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Hide nearly-empty")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(on ? batteryColor : .primary)
                        Text("Only show vehicles above 20% battery")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(on ? batteryColor : Color.primary.opacity(0.25))
                }
                .padding(.horizontal, 14).padding(.vertical, 14)
                .background(on ? batteryColor.opacity(0.14) : Color.primary.opacity(0.04),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(on ? batteryColor.opacity(0.9) : Color.primary.opacity(0.08),
                                  lineWidth: on ? 2 : 1))
            }
            .buttonStyle(.plain)
        }
    }

    private var aboutLink: some View {
        Button { showAbout = true } label: {
            HStack(spacing: 8) {
                Image(systemName: "info.circle")
                Text("About & data sources")
                Spacer()
                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }

    // MARK: Bottom action

    private var doneBar: some View {
        Button { dismiss() } label: {
            Text(doneTitle)
                .font(.headline).foregroundStyle(.white)
                .frame(maxWidth: .infinity).padding(.vertical, 15)
                .background(store.displayRideCount == 0 ? Color.secondary : Color.accentColor,
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(store.displayRideCount == 0)
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(.bar)
    }

    private var doneTitle: String {
        store.displayRideCount == 0 ? "No rides match" : "Show \(store.displayRideCount) rides"
    }

    // MARK: Helpers

    private func header(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.caption.weight(.semibold)).tracking(0.6).foregroundStyle(.secondary)
    }

    private var anyActive: Bool {
        !store.enabledBrands.isEmpty || store.hideLowBattery || store.enabledKinds != VehicleKind.defaultEnabled
    }

    private func reset() {
        store.enabledBrands = []
        store.enabledKinds = VehicleKind.defaultEnabled
        store.hideLowBattery = false
    }

    /// Sentinel for "no providers selected" (empty means "all", so we need a
    /// non-empty marker that matches no real brand key to represent none).
    static let noneSentinel = "__none__"

    // Empty `enabledBrands` means "all". Toggling materializes the explicit set,
    // collapses back to empty once everything is on, and to the sentinel at zero.
    private func toggleBrand(_ key: String) {
        var set = store.enabledBrands.isEmpty ? Set(store.availableBrands) : store.enabledBrands
        set.remove(Self.noneSentinel)
        if set.contains(key) { set.remove(key) } else { set.insert(key) }
        store.enabledBrands = set.isEmpty ? [Self.noneSentinel]
            : (set == Set(store.availableBrands) ? [] : set)
    }
}

/// A simple wrapping flow layout (chips wrap to the next line when out of width).
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth.isFinite ? maxWidth : x, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            sub.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
