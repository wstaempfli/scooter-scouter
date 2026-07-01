import SwiftUI
import CoreLocation
import Combine

/// Apple Maps screen — the MapKit counterpart to `MapScreen`, sharing the same
/// store, markers, and chrome so the two engines can be compared 1:1.
struct MapKitMapScreen: View {
    @ObservedObject var store: VehicleStore
    @State private var command: MapKitCommand?
    @State private var didAutoCenter = false

    var body: some View {
        ZStack {
            MapKitMapView(store: store, command: command)
                .ignoresSafeArea()
            MapChrome(store: store, onLocate: locate, onGoTo: goTo)
        }
        .fullScreenCover(isPresented: $store.showNearbyPanel) {
            ExploreScreen(store: store)
        }
        // On the first location fix, center on the user at ~300 m radius.
        .onReceive(store.$userLocation) { loc in
            guard !didAutoCenter, let loc else { return }
            didAutoCenter = true
            command = MapKitCommand(center: loc, meters: 600)
        }
    }

    /// The locate button doubles as "best ride near me": select the best nearby
    /// vehicle and fly to it; if there's none, just recenter on the user (~300 m radius).
    private func locate() {
        if let v = store.bestRide() {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { store.select(v) }
            command = MapKitCommand(center: v.coordinate, meters: 350)
        } else if let loc = store.userLocation {
            command = MapKitCommand(center: loc, meters: 600)
        }
    }

    /// Move the live map to a searched place.
    private func goTo(_ coordinate: CLLocationCoordinate2D) {
        command = MapKitCommand(center: coordinate, meters: 2500)
    }
}
