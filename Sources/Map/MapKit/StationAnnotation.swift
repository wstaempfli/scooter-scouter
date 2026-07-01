import MapKit
import SwiftUI

/// MKAnnotation wrapper for a docked station. Holds its pre-rendered marker image
/// so the delegate's viewFor stays trivial.
final class StationAnnotation: NSObject, MKAnnotation {
    let station: Station
    var markerImage: UIImage?

    init(_ station: Station) { self.station = station }

    var coordinate: CLLocationCoordinate2D { station.coordinate }
    var title: String? { station.name }
}

/// Pre-renders a dock as a bike pin in the SAME style as free-floating bike
/// markers, plus a small count badge — so a station reads as "bikes here" instead
/// of a differently-styled highlight. Cached per (provider · count · selected).
@MainActor
final class StationMarkerImageCache {
    static let shared = StationMarkerImageCache()

    private var cache: [String: UIImage] = [:]

    func uiImage(for station: Station, selected: Bool = false) -> UIImage? {
        let label = station.bikesAvailable > 99 ? "99+" : "\(station.bikesAvailable)"
        let key = "\(station.brandKey)|\(label)|\(selected ? "s" : "n")"
        if let cached = cache[key] { return cached }
        let color = ProviderRegistry.brand(for: station.providerId).color
        let base = VehicleMarkerView(providerColor: color, kind: .bike, batteryFraction: nil, isSelected: selected, showRing: false)
            .padding(8)
        let renderer = ImageRenderer(content: base)
        renderer.scale = 3
        guard let baseImg = renderer.uiImage else { return nil }
        let img = Self.addBadge(to: baseImg, count: label, brand: UIColor(color))
        cache[key] = img
        return img
    }

    /// A small white count badge (brand-coloured number) at the bottom-right.
    private static func addBadge(to base: UIImage, count: String, brand: UIColor) -> UIImage {
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = base.scale
        return UIGraphicsImageRenderer(size: base.size, format: fmt).image { ctx in
            base.draw(at: .zero)
            let cg = ctx.cgContext
            let bd = base.size.width * 0.40
            let rect = CGRect(x: base.size.width - bd - 1, y: base.size.height - bd - 1, width: bd, height: bd)
            UIColor.white.setFill(); cg.fillEllipse(in: rect)
            brand.setStroke(); cg.setLineWidth(1.5); cg.strokeEllipse(in: rect.insetBy(dx: 0.75, dy: 0.75))
            let attrs: [NSAttributedString.Key: Any] = [
                .foregroundColor: brand,
                .font: UIFont.systemFont(ofSize: bd * 0.5, weight: .heavy),
            ]
            let ts = (count as NSString).size(withAttributes: attrs)
            (count as NSString).draw(at: CGPoint(x: rect.midX - ts.width / 2, y: rect.midY - ts.height / 2 - 1), withAttributes: attrs)
        }
    }
}
