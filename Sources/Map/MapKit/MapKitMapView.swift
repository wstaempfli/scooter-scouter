import SwiftUI
import MapKit

/// A one-shot camera move request. Equality is by `id` so each new value
/// triggers exactly one animated move in updateUIView.
struct MapKitCommand: Equatable {
    let id = UUID()
    let center: CLLocationCoordinate2D
    let meters: CLLocationDistance
    static func == (lhs: MapKitCommand, rhs: MapKitCommand) -> Bool { lhs.id == rhs.id }
}

/// Apple Maps (MKMapView) renderer — the free alternative to Mapbox. Same custom
/// markers (rendered from `VehicleMarkerView`), native clustering, viewport-fed
/// annotations, tap → bottom sheet.
struct MapKitMapView: UIViewRepresentable {
    @ObservedObject var store: VehicleStore
    var command: MapKitCommand?
    /// When false, render only the radius circle (no vehicle/station markers) — used
    /// by the area picker so dragging the radius slider stays smooth.
    var showsVehicles: Bool = true

    func makeUIView(context: Context) -> MKMapView {
        let mv = MKMapView()
        mv.delegate = context.coordinator
        mv.showsUserLocation = true
        mv.pointOfInterestFilter = .excludingAll
        let config = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
        config.pointOfInterestFilter = .excludingAll
        mv.preferredConfiguration = config
        mv.setRegion(
            MKCoordinateRegion(center: ScooterMap.zurich, latitudinalMeters: 4000, longitudinalMeters: 4000),
            animated: false
        )
        mv.showsCompass = false   // no compass — not needed

        // A tap on empty map (not a marker) dismisses the open vehicle/station card.
        // Recognizes simultaneously with the map's own gestures so pan/zoom still work.
        let tap = UITapGestureRecognizer(target: context.coordinator,
                                         action: #selector(Coordinator.handleMapTap(_:)))
        tap.delegate = context.coordinator
        tap.cancelsTouchesInView = false
        mv.addGestureRecognizer(tap)

        context.coordinator.mapView = mv
        return mv
    }

    func updateUIView(_ mv: MKMapView, context: Context) {
        context.coordinator.store = store
        context.coordinator.showsVehicles = showsVehicles
        context.coordinator.syncAnnotations()
        context.coordinator.syncSelection()
        if let c = command, c.id != context.coordinator.lastCommandID {
            context.coordinator.lastCommandID = c.id
            mv.setRegion(
                MKCoordinateRegion(center: c.center, latitudinalMeters: c.meters, longitudinalMeters: c.meters),
                animated: true
            )
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(store: store) }

    @MainActor
    final class Coordinator: NSObject, MKMapViewDelegate, UIGestureRecognizerDelegate {
        var store: VehicleStore
        weak var mapView: MKMapView?
        var lastCommandID: UUID?
        var showsVehicles = true

        private var shown: [String: VehicleAnnotation] = [:]
        private var shownStations: [String: StationAnnotation] = [:]
        private var lastSelectedID: String?
        private var lastSelectedStationID: String?
        private var refreshTask: Task<Void, Never>?
        private var lastSyncUptime: TimeInterval = 0

        init(store: VehicleStore) { self.store = store; super.init() }

        // MARK: Tap-to-dismiss

        /// A tap on empty map (not on a marker) clears the current selection, closing
        /// the bottom card. Marker taps fall through to `didSelect`, which selects.
        @objc func handleMapTap(_ gr: UITapGestureRecognizer) {
            guard store.selected != nil || store.selectedStation != nil, let mv = mapView else { return }
            var view = mv.hitTest(gr.location(in: mv), with: nil)
            while let v = view {
                if v is MKAnnotationView { return }   // tapped a marker — let it select instead
                view = v.superview
            }
            withAnimation { store.clearSelection() }
        }

        func gestureRecognizer(_ gr: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        // MARK: Level of detail (Lime-style)

        enum ZoomTier { case none, dots, full }
        private var lastTier: ZoomTier = .dots

        /// Full markers up close, tiny dots at city zoom, nothing when zoomed too far.
        private func zoomTier(for region: MKCoordinateRegion) -> ZoomTier {
            let meters = region.span.latitudeDelta * 111_000
            if meters <= 1500 { return .full }
            if meters <= 15_000 { return .dots }
            return .none
        }

        /// Selected vehicles always show as a full marker (so the tapped one pops);
        /// otherwise the tier decides: full image vs. tiny dot.
        private func markerImage(for v: Vehicle) -> UIImage? {
            let sel = store.selected?.id == v.id
            if sel || lastTier == .full { return MarkerImageCache.shared.uiImage(for: v, selected: sel) }
            return MarkerImageCache.shared.dotImage(brandKey: v.brandKey,
                                                    color: ProviderRegistry.brand(for: v.providerId).color)
        }

        private func stationMarkerImage(for s: Station) -> UIImage? {
            let sel = store.selectedStation?.id == s.id
            if sel || lastTier == .full { return StationMarkerImageCache.shared.uiImage(for: s, selected: sel) }
            return MarkerImageCache.shared.dotImage(brandKey: s.brandKey,
                                                    color: ProviderRegistry.brand(for: s.providerId).color)
        }

        /// Feed only the vehicles in (a margin around) the current viewport, capped,
        /// at the current level of detail. Diffs against what's already shown.
        func syncAnnotations() {
            guard let mv = mapView else { return }
            guard showsVehicles else {   // picker mode: clear markers, show only the circle
                shown.values.forEach { mv.removeAnnotation($0) }
                shownStations.values.forEach { mv.removeAnnotation($0) }
                shown.removeAll(); shownStations.removeAll()
                return
            }
            // While the full-screen stats page covers this map, don't re-diff markers
            // (it's hidden) — keeps it smooth. Re-syncs when it closes.
            if store.showNearbyPanel { return }

            // On a level-of-detail change, drop everything so pins re-add with the
            // right image (or stay cleared when zoomed too far out).
            let tier = zoomTier(for: mv.region)
            if tier != lastTier {
                shown.values.forEach { mv.removeAnnotation($0) }; shown.removeAll()
                shownStations.values.forEach { mv.removeAnnotation($0) }; shownStations.removeAll()
                lastSelectedID = nil; lastSelectedStationID = nil
                lastTier = tier
            }
            guard tier != .none else { return }   // zoomed too far → show nothing

            let region = mv.region
            let dLat = region.span.latitudeDelta * 0.7
            let dLon = region.span.longitudeDelta * 0.7
            let c = region.center
            func near(_ lat: Double, _ lon: Double) -> Bool {
                abs(lat - c.latitude) <= dLat && abs(lon - c.longitude) <= dLon
            }

            // Free-floating vehicles
            let visible = store.displayVehicles.lazy.filter { near($0.latitude, $0.longitude) }.prefix(500)
            var wanted = Set<String>()
            for v in visible {
                wanted.insert(v.id)
                if shown[v.id] == nil {
                    let annotation = VehicleAnnotation(v)
                    annotation.markerImage = markerImage(for: v)
                    shown[v.id] = annotation
                    mv.addAnnotation(annotation)
                }
            }
            for (id, annotation) in shown where !wanted.contains(id) {
                mv.removeAnnotation(annotation)
                shown[id] = nil
            }

            // Docked stations — one pin each, re-added when the live count changes.
            let visibleStations = store.displayStations.lazy.filter { near($0.latitude, $0.longitude) }.prefix(300)
            var wantedStations = Set<String>()
            for s in visibleStations {
                wantedStations.insert(s.id)
                if let existing = shownStations[s.id], existing.station == s { continue }
                if let stale = shownStations[s.id] { mv.removeAnnotation(stale) }
                let annotation = StationAnnotation(s)
                annotation.markerImage = stationMarkerImage(for: s)
                shownStations[s.id] = annotation
                mv.addAnnotation(annotation)
            }
            for (id, annotation) in shownStations where !wantedStations.contains(id) {
                mv.removeAnnotation(annotation)
                shownStations[id] = nil
            }
        }

        /// Reflect the current selection on the map: re-add the affected annotations
        /// so `viewFor` re-runs and the selected vehicle is pulled out of any cluster
        /// (clusteringIdentifier = nil), enlarged, and drawn on top — matching a
        /// manual tap, even when it was hidden inside a cluster. The deselected one
        /// rejoins normal clustering.
        func syncSelection() {
            guard let mv = mapView else { return }
            // Vehicles
            let newID = store.selected?.id
            if newID != lastSelectedID {
                for id in [lastSelectedID, newID] {
                    guard let id, let a = shown[id] else { continue }
                    a.markerImage = markerImage(for: a.vehicle)
                    mv.removeAnnotation(a)
                    mv.addAnnotation(a)
                }
                lastSelectedID = newID
            }
            // Stations
            let newSID = store.selectedStation?.id
            if newSID != lastSelectedStationID {
                for id in [lastSelectedStationID, newSID] {
                    guard let id, let a = shownStations[id] else { continue }
                    a.markerImage = stationMarkerImage(for: a.station)
                    mv.removeAnnotation(a)
                    mv.addAnnotation(a)
                }
                lastSelectedStationID = newSID
            }
        }

        // MARK: MKMapViewDelegate

        func mapView(_ mv: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if annotation is MKUserLocation { return nil }

            if let cluster = annotation as? MKClusterAnnotation {
                let view = mv.dequeueReusableAnnotationView(withIdentifier: "cluster")
                    ?? MKAnnotationView(annotation: cluster, reuseIdentifier: "cluster")
                view.annotation = cluster
                view.image = Self.clusterImage(count: cluster.memberAnnotations.count)
                view.collisionMode = .circle
                view.displayPriority = .defaultHigh
                return view
            }

            if let sa = annotation as? StationAnnotation {
                let view = mv.dequeueReusableAnnotationView(withIdentifier: "stationPin")
                    ?? MKAnnotationView(annotation: sa, reuseIdentifier: "stationPin")
                view.annotation = sa
                view.image = sa.markerImage
                view.canShowCallout = false
                view.clusteringIdentifier = nil    // no bubbles
                view.collisionMode = .none          // never hide — station pins layer too
                view.displayPriority = (store.selectedStation?.id == sa.station.id) ? .required : .defaultHigh
                return view
            }

            guard let va = annotation as? VehicleAnnotation else { return nil }
            let view = (mv.dequeueReusableAnnotationView(withIdentifier: VehicleMarkerAnnotationView.reuseID)
                        as? VehicleMarkerAnnotationView)
                ?? VehicleMarkerAnnotationView(annotation: va, reuseIdentifier: VehicleMarkerAnnotationView.reuseID)
            view.annotation = va
            view.markerImage = va.markerImage
            view.canShowCallout = false
            let isSelected = store.selected?.id == va.vehicle.id
            // No clustering and no collision hiding (collisionMode = .none in the view):
            // pins simply layer/overlap so density stays visible. Selected draws on top.
            view.clusteringIdentifier = nil
            view.displayPriority = isSelected ? .required : .defaultHigh
            return view
        }

        func mapView(_ mv: MKMapView, didSelect view: MKAnnotationView) {
            if let cluster = view.annotation as? MKClusterAnnotation {
                // Zoom to frame ALL vehicles in the bubble (auto-padded).
                mv.showAnnotations(cluster.memberAnnotations, animated: true)
                mv.deselectAnnotation(cluster, animated: false)
            } else if let sa = view.annotation as? StationAnnotation {
                store.selectStation(sa.station)
                mv.deselectAnnotation(sa, animated: false)
            } else if let va = view.annotation as? VehicleAnnotation {
                store.select(va.vehicle)
                mv.deselectAnnotation(va, animated: false)
            }
        }

        func mapViewDidChangeVisibleRegion(_ mv: MKMapView) {
            // Throttle (not debounce): refresh markers ~6×/sec WHILE the map moves so
            // they populate during a pan/flick, plus one trailing pass once it stops.
            // Each pass is a cheap incremental diff.
            refreshTask?.cancel()
            let now = ProcessInfo.processInfo.systemUptime
            if now - lastSyncUptime > 0.4 {
                lastSyncUptime = now
                syncAnnotations()
            } else {
                refreshTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    guard let self, !Task.isCancelled else { return }
                    self.lastSyncUptime = ProcessInfo.processInfo.systemUptime
                    self.syncAnnotations()
                }
            }
        }

        func mapView(_ mv: MKMapView, regionWillChangeAnimated animated: Bool) {
            guard showsVehicles, !store.isSyncingMarkers else { return }
            store.isSyncingMarkers = true
        }

        func mapView(_ mv: MKMapView, regionDidChangeAnimated animated: Bool) {
            refreshTask?.cancel()
            lastSyncUptime = ProcessInfo.processInfo.systemUptime
            syncAnnotations()
            if showsVehicles { store.isSyncingMarkers = false }
        }

        private static var clusterImageCache: [Int: UIImage] = [:]

        static func clusterImage(count: Int) -> UIImage {
            if let cached = clusterImageCache[count] { return cached }
            let d: CGFloat = count < 10 ? 40 : count < 50 ? 48 : count < 200 ? 56 : 64
            let size = CGSize(width: d, height: d)
            let img = UIGraphicsImageRenderer(size: size).image { ctx in
                let rect = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
                UIColor(red: 0.13, green: 0.14, blue: 0.17, alpha: 0.95).setFill()
                ctx.cgContext.fillEllipse(in: rect)
                UIColor.white.withAlphaComponent(0.22).setStroke()
                ctx.cgContext.setLineWidth(1.5)
                ctx.cgContext.strokeEllipse(in: rect)
                let text = count > 999 ? "999+" : "\(count)"
                let attrs: [NSAttributedString.Key: Any] = [
                    .foregroundColor: UIColor.white,
                    .font: UIFont.systemFont(ofSize: 15, weight: .bold),
                ]
                let ts = (text as NSString).size(withAttributes: attrs)
                (text as NSString).draw(at: CGPoint(x: (d - ts.width) / 2, y: (d - ts.height) / 2), withAttributes: attrs)
            }
            clusterImageCache[count] = img
            return img
        }
    }
}
