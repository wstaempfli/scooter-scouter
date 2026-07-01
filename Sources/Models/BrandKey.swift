import Foundation

/// Collapses the many per-city `provider_id`s (lime_zurich, lime_basel, …) into
/// a single canonical brand key used for colors, names, and deep-link fallbacks.
enum BrandKey {
    static func normalize(_ providerId: String) -> String {
        let p = providerId.lowercased()
        // Velospot's network is operated by PubliBike (its station deep links point
        // to app.publibike.ch), so fold it into the PubliBike brand.
        if p.hasPrefix("velospot") { return "publibike" }
        let prefixes = ["lime", "voi", "bolt", "bird", "dott", "donkey",
                        "nextbike", "pickebike", "carvelo",
                        "publibike", "liemobil", "quickrent", "share_birrer"]
        for prefix in prefixes where p.hasPrefix(prefix) { return prefix }
        if p.hasPrefix("2em") || p.hasPrefix("zem") { return "2em" }
        // Fallback: token before the first separator.
        return p.split(whereSeparator: { "_-.".contains($0) }).first.map(String.init) ?? p
    }
}
