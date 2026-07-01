import SwiftUI
import CoreLocation

/// Shared overlay chrome used by BOTH map engines: status pill, filter button,
/// recenter + best-ride controls, place search, and the tap-to-open detail sheet.
/// The camera actions differ per engine and are injected as closures.
struct MapChrome: View {
    @ObservedObject var store: VehicleStore
    var onLocate: () -> Void
    var onGoTo: (CLLocationCoordinate2D) -> Void = { _ in }

    @State private var showFilters = false
    @State private var showSearch = false
    @State private var showLoader = false

    var body: some View {
        ZStack {
            stateOverlay
            topBar.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            topLoadingBar
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            controls.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            if let v = store.selected { detailSheet(v) }
            else if let s = store.selectedStation { stationSheet(s) }
        }
        .sheet(isPresented: $showFilters) {
            FilterSheet(store: store).presentationDetents([.large])
        }
        .sheet(isPresented: $showSearch) {
            PlaceSearchView(onPick: { _, coord in onGoTo(coord) })
        }
        // Only reveal the loader if activity lasts >0.35s — quick refreshes don't flash it.
        .onChange(of: isBusy) { busy in
            if busy {
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 350_000_000)
                    if store.isLoading || store.isSyncingMarkers {
                        withAnimation(.easeInOut(duration: 0.25)) { showLoader = true }
                    }
                }
            } else {
                withAnimation(.easeInOut(duration: 0.25)) { showLoader = false }
            }
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack {
            statusPill
            Spacer()
            searchButton
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    private var searchButton: some View {
        Button { showSearch = true } label: {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 46, height: 46)
                .background(.regularMaterial, in: Circle())
                .overlay(Circle().strokeBorder(.primary.opacity(0.08)))
                .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Search a place")
    }

    private var statusPill: some View {
        Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { store.showNearbyPanel.toggle() }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: store.lastError != nil ? "wifi.slash" : "binoculars.fill")
                    .font(.subheadline.weight(.semibold))
                Text(pillText).font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(Self.controlFill, in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.10)))
            .shadow(color: .black.opacity(0.30), radius: 7, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(pillAccessibilityLabel)
        .accessibilityHint("Shows a breakdown by provider and type")
    }

    private var pillText: String {
        store.lastError != nil ? "Offline" : "Explore"
    }

    private var pillAccessibilityLabel: String {
        store.lastError != nil ? "Offline" : "Explore mobility by area"
    }

    private var isBusy: Bool { store.isLoading || store.isSyncingMarkers }

    /// A thin indeterminate bar along the top edge (browser-style) — shown only once
    /// `showLoader` flips true (after a short delay), so brief refreshes never flash it.
    @ViewBuilder private var topLoadingBar: some View {
        if showLoader { LoadingBar().transition(.opacity) }
    }

    /// Sliding-segment indeterminate bar.
    private struct LoadingBar: View {
        @State private var phase = false
        var body: some View {
            GeometryReader { geo in
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: geo.size.width * 0.35, height: 3)
                    .offset(x: phase ? geo.size.width : -geo.size.width * 0.35)
                    .animation(.easeInOut(duration: 1.0).repeatForever(autoreverses: false), value: phase)
            }
            .frame(height: 3)
            .clipped()
            .onAppear { phase = true }
        }
    }

    private var filtersActive: Bool {
        !store.enabledBrands.isEmpty || store.hideLowBattery
            || store.enabledKinds != VehicleKind.defaultEnabled
    }

    // MARK: Empty / loading / error state

    /// Centered card shown only when the map has nothing to display: the very
    /// first load, a network failure with no usable data, or an empty filtered
    /// result. It stays hidden whenever rides are on screen — so a refresh that
    /// fails while data is already loaded keeps the last-known vehicles visible
    /// and just flips the status pill to "Offline".
    @ViewBuilder
    private var stateOverlay: some View {
        if store.lastError != nil && store.displayRideCount == 0 {
            stateCard(icon: "wifi.slash",
                      title: "Can’t reach the network",
                      message: "We couldn’t load live vehicles. Check your connection and try again.",
                      actionTitle: "Try Again") { Task { await store.refresh() } }
        } else if store.lastUpdated == nil && store.lastError == nil {
            loadingCard
        } else if store.lastUpdated != nil && !store.isLoading && store.displayRideCount == 0 {
            if filtersActive {
                stateCard(icon: "line.3.horizontal.decrease",
                          title: "No rides match your filters",
                          message: "Try turning a provider or vehicle type back on.",
                          actionTitle: "Adjust Filters") { showFilters = true }
            } else {
                stateCard(icon: "scooter",
                          title: "No rides available right now",
                          message: "There are no vehicles in the live feed at the moment.",
                          actionTitle: "Refresh") { Task { await store.refresh() } }
            }
        }
    }

    private var loadingCard: some View {
        card {
            VStack(spacing: 12) {
                ProgressView().scaleEffect(1.4)
                Text("Finding rides near you…").font(.headline)
                Text("Loading live vehicles across Switzerland.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Finding rides near you")
    }

    private func stateCard(icon: String, title: String, message: String,
                           actionTitle: String? = nil,
                           action: (() -> Void)? = nil) -> some View {
        card {
            VStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 32, weight: .regular))
                    .foregroundStyle(.secondary)
                Text(title).font(.headline).multilineTextAlignment(.center)
                Text(message).font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if let actionTitle, let action {
                    Button(actionTitle, action: action)
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                        .controlSize(.large)
                        .padding(.top, 2)
                }
            }
        }
    }

    /// Shared frosted card chrome for the state overlays, centered on screen.
    /// Empty regions around the card stay non-hit-testable, so the map behind
    /// remains pannable.
    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(24)
            .frame(maxWidth: 300)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .strokeBorder(.primary.opacity(0.08)))
            .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Map controls (discrete "thumb-home rail")

    /// Solid dark chip behind the status pill.
    private static let controlFill = Color(red: 0.09, green: 0.10, blue: 0.12).opacity(0.95)

    /// Two equal frosted circles on the trailing edge, grouped by SPACE not lines. The
    /// primary Locate button sits lowest in the one-handed thumb arc — a tap centres on
    /// your area and selects the best ride near you; the less-used Filters sits apart
    /// above it via an air gap.
    private var controls: some View {
        VStack(alignment: .trailing, spacing: 20) {
            circleButton("line.3.horizontal.decrease", active: filtersActive, label: "Filters") { showFilters = true }
            circleButton("location.fill", label: "Best ride near me") { onLocate() }
        }
        .padding(.trailing, 16)
        .padding(.bottom, (store.selected == nil && store.selectedStation == nil) ? 40 : 260)
        .animation(.easeInOut, value: store.selected?.id)
        .animation(.easeInOut, value: store.selectedStation?.id)
    }

    /// A standalone frosted round button. `active` shows the green filter dot.
    private func circleButton(_ symbol: String, active: Bool = false,
                              label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 50, height: 50)
                .background(.regularMaterial, in: Circle())
                .overlay(Circle().strokeBorder(.primary.opacity(0.08), lineWidth: 1))
                .overlay(alignment: .topTrailing) {
                    if active { Circle().fill(.green).frame(width: 8, height: 8).offset(x: -3, y: 3) }
                }
                .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: Detail sheet

    private func detailSheet(_ vehicle: Vehicle) -> some View {
        VStack {
            Spacer()
            VehicleDetailSheet(
                vehicle: VehicleInsights.presentation(
                    for: vehicle,
                    userLocation: store.userLocation,
                    open: { DeepLinkOpener.open(vehicle) }
                ),
                onDismiss: { withAnimation { store.clearSelection() } }
            )
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .padding(.bottom, 8)
        }
        // No dimming backdrop: only the card itself is hit-testable, so the map
        // stays pannable/zoomable behind it (Voi-style). The empty area above the
        // card falls through to the map. Dismiss via the card's × button.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }

    private func stationSheet(_ station: Station) -> some View {
        VStack {
            Spacer()
            StationDetailSheet(
                station: station,
                distanceMeters: VehicleInsights.distanceMeters(from: store.userLocation, to: station.coordinate),
                onOpen: { DeepLinkOpener.openStation(station) },
                onDismiss: { withAnimation { store.clearSelection() } }
            )
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .padding(.bottom, 8)
        }
        // No dimming backdrop: only the card itself is hit-testable, so the map
        // stays pannable/zoomable behind it (Voi-style). The empty area above the
        // card falls through to the map. Dismiss via the card's × button.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
}
