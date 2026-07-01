import UIKit

/// Opens a vehicle in its provider app. Uses the per-vehicle deep link when the
/// feed provides one (Voi/Bolt/Dott/…); otherwise falls back to opening the
/// brand's app, then the App Store (Lime/Bird, which expose no per-vehicle link).
enum DeepLinkOpener {

    @MainActor
    static func open(_ vehicle: Vehicle) {
        let brand = ProviderRegistry.brand(for: vehicle.providerId)
        // Dott's per-vehicle links don't resolve to the vehicle, so just open the app.
        if brand.key == "dott" { openFallback(brand: brand); return }
        open(uri: vehicle.rentalURI, brand: brand)
    }

    /// Open a docked station: its station deep link if present, else the provider app.
    @MainActor
    static func openStation(_ station: Station) {
        open(uri: station.rentalURI, brand: ProviderRegistry.brand(for: station.providerId))
    }

    @MainActor
    private static func open(uri: URL?, brand: Brand) {
        if let uri {
            UIApplication.shared.open(uri, options: [:]) { success in
                if !success { openFallback(brand: brand) }
            }
        } else {
            openFallback(brand: brand)
        }
    }

    @MainActor
    private static func openFallback(brand: Brand) {
        if let scheme = brand.appScheme,
           let url = URL(string: scheme),
           UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        } else if let store = brand.appStoreURL, let url = URL(string: store) {
            UIApplication.shared.open(url)
        }
    }
}
