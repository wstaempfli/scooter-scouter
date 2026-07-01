import SwiftUI

/// Pre-renders the SwiftUI `VehicleMarkerView` to a `UIImage` once per
/// (provider · kind · battery-bucket · selected) and caches it, so the MapKit
/// symbol layer can draw thousands of markers cheaply. Battery is bucketed to 8
/// levels to keep the cache small while the ring still reads full/half/low.
@MainActor
final class MarkerImageCache {
    static let shared = MarkerImageCache()

    private var uiImages: [String: UIImage] = [:]

    private func key(for vehicle: Vehicle, selected: Bool) -> String {
        let bucket = vehicle.batteryFraction.map { String(Int(($0 * 8).rounded())) } ?? "na"
        return "\(vehicle.brandKey)|\(vehicle.kind.rawValue)|\(bucket)|\(selected ? "sel" : "n")"
    }

    func uiImage(for vehicle: Vehicle, selected: Bool = false) -> UIImage? {
        let cacheKey = key(for: vehicle, selected: selected)
        if let cached = uiImages[cacheKey] { return cached }
        let color = ProviderRegistry.brand(for: vehicle.providerId).color
        let bucketed = vehicle.batteryFraction.map { Double(Int(($0 * 8).rounded())) / 8.0 }
        let view = VehicleMarkerView(
            providerColor: color, kind: vehicle.kind,
            batteryFraction: bucketed, isSelected: selected
        )
        .padding(8)   // room for ring + shadow
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        if let img = renderer.uiImage { uiImages[cacheKey] = img; return img }
        return nil
    }

    // MARK: Zoomed-out dot (level of detail)

    private var dotImages: [String: UIImage] = [:]

    /// A tiny provider-coloured dot for the zoomed-out level of detail (Lime-style):
    /// one point per vehicle, cheap to draw and lightly overlapping.
    func dotImage(brandKey: String, color: Color, selected: Bool = false) -> UIImage? {
        let key = "\(brandKey)|\(selected ? "s" : "n")"
        if let cached = dotImages[key] { return cached }
        let d: CGFloat = selected ? 20 : 13
        let pad: CGFloat = 4
        let size = CGSize(width: d + pad * 2, height: d + pad * 2)
        let ui = UIColor(color)
        let img = UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(x: pad, y: pad, width: d, height: d)
            cg.setShadow(offset: CGSize(width: 0, height: 1), blur: 2, color: UIColor.black.withAlphaComponent(0.3).cgColor)
            ui.setFill(); cg.fillEllipse(in: rect)
            cg.setShadow(offset: .zero, blur: 0, color: nil)
            UIColor.white.setStroke(); cg.setLineWidth(1.5); cg.strokeEllipse(in: rect.insetBy(dx: 0.75, dy: 0.75))
        }
        dotImages[key] = img
        return img
    }
}
