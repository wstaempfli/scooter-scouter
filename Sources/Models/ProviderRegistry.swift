import SwiftUI

/// Per-brand display name, marker color, and an app-open fallback (used when a
/// vehicle has no per-vehicle deep link — e.g. Lime, Bird).
///
/// Hex colors are close approximations of each brand and are intentionally easy
/// to tweak — adjust here to fine-tune the "looks like the real app" feel.
struct Brand {
    let key: String
    let name: String
    let color: Color
    /// Custom URL scheme to open the app (e.g. "limebike://").
    var appScheme: String? = nil
    /// App Store fallback if the app isn't installed.
    var appStoreURL: String? = nil
}

enum ProviderRegistry {
    static func brand(for providerId: String) -> Brand {
        let key = BrandKey.normalize(providerId)
        return brands[key] ?? Brand(key: key,
                                    name: key.capitalized,
                                    color: Color(hex: "#6E7B8A"))
    }

    static let brands: [String: Brand] = [
        "lime":      Brand(key: "lime", name: "Lime", color: Color(hex: "#00D632"),
                           appScheme: "limebike://",
                           appStoreURL: "https://apps.apple.com/app/id1199780189"),
        "voi":       Brand(key: "voi", name: "Voi", color: Color(hex: "#F9644B"),
                           appScheme: "voiapp://",
                           appStoreURL: "https://apps.apple.com/app/id1395921017"),
        "bolt":      Brand(key: "bolt", name: "Bolt", color: Color(hex: "#34D186"),
                           appScheme: "bolt://",
                           appStoreURL: "https://apps.apple.com/app/id675033630"),
        "bird":      Brand(key: "bird", name: "Bird", color: Color(hex: "#26CCF0"),   // Bird "Picton Blue"
                           appScheme: "bird://",
                           appStoreURL: "https://apps.apple.com/app/id1260842311"),
        "dott":      Brand(key: "dott", name: "Dott", color: Color(hex: "#2BC4B6"),
                           appScheme: "com.ridedott.rider://",
                           appStoreURL: "https://apps.apple.com/app/id1440301673"),
        "nextbike":  Brand(key: "nextbike", name: "nextbike", color: Color(hex: "#0069B4"),
                           appScheme: "nextbike://",
                           appStoreURL: "https://apps.apple.com/app/id504288371"),
        "donkey":    Brand(key: "donkey", name: "Donkey Republic", color: Color(hex: "#FF6A39"),
                           appScheme: "donkey://",
                           appStoreURL: "https://apps.apple.com/app/id933526449"),
        "carvelo":   Brand(key: "carvelo", name: "carvelo2go", color: Color(hex: "#FFCC00")),   // TCS yellow
        "publibike": Brand(key: "publibike", name: "PubliBike", color: Color(hex: "#522142")),
        "2em":       Brand(key: "2em", name: "2EM", color: Color(hex: "#2E7D32")),
    ]
}
