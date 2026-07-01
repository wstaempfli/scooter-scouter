import SwiftUI

struct RootView: View {
    @StateObject private var store = VehicleStore()
    @StateObject private var location = LocationManager()

    var body: some View {
        MapKitMapScreen(store: store)
            .task {
                location.requestAuthorization()
                store.start()
            }
            .onReceive(location.$lastLocation) { loc in
                if let c = loc?.coordinate { store.userLocation = c }
            }
    }
}
