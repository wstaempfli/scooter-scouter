import SwiftUI
import MapKit

/// Address / place autocomplete via MapKit (no API key; biased to Switzerland,
/// the current data coverage). Backs the place-search UI on the map and Explore.
final class PlaceSearch: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    @Published var query = "" {
        didSet { completer.queryFragment = query }
    }
    @Published private(set) var results: [MKLocalSearchCompletion] = []

    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
        // Bias suggestions to Switzerland.
        completer.region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 46.8, longitude: 8.23),
            span: MKCoordinateSpan(latitudeDelta: 4.2, longitudeDelta: 5.5)
        )
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        results = completer.results
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        results = []
    }

    /// Resolve a suggestion to a coordinate + display name.
    func resolve(_ completion: MKLocalSearchCompletion) async -> (name: String, coordinate: CLLocationCoordinate2D)? {
        let request = MKLocalSearch.Request(completion: completion)
        guard let item = try? await MKLocalSearch(request: request).start().mapItems.first else { return nil }
        return (item.name ?? completion.title, item.placemark.coordinate)
    }
}

/// A search sheet: type a city/address, pick a suggestion (or "Use my current
/// location"). Resolves the pick to a coordinate and hands it back via `onPick`.
struct PlaceSearchView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var search = PlaceSearch()
    @State private var resolving = false

    var onPick: (String, CLLocationCoordinate2D) -> Void

    var body: some View {
        NavigationStack {
            List {
                ForEach(search.results, id: \.self) { completion in
                    Button { pick(completion) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(completion.title)
                            if !completion.subtitle.isEmpty {
                                Text(completion.subtitle).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .foregroundStyle(.primary)
                }
            }
            .searchable(text: $search.query, prompt: "Search a city or address")
            .navigationTitle("Search a place")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .overlay {
                if resolving { ProgressView().controlSize(.large) }
            }
        }
    }

    private func pick(_ completion: MKLocalSearchCompletion) {
        resolving = true
        Task {
            if let r = await search.resolve(completion) { onPick(r.name, r.coordinate) }
            resolving = false
            dismiss()
        }
    }
}
