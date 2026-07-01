import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// App-wide visual tokens. Kept intentionally small — the "provider-grade" feel
/// comes mostly from the markers and the bottom sheet, defined elsewhere.
enum Theme {
    enum Radius {
        static let sheet: CGFloat = 28
        static let card: CGFloat = 16
        static let chip: CGFloat = 12
    }

    enum Pad {
        static let sheet: CGFloat = 20
    }

    /// Semantic battery colors for the marker ring (green → amber → red).
    static func batteryColor(_ fraction: Double) -> Color {
        switch fraction {
        case ..<0.20: return Color(red: 0.95, green: 0.26, blue: 0.21)   // red
        case ..<0.45: return Color(red: 1.00, green: 0.70, blue: 0.00)   // amber
        default:      return Color(red: 0.20, green: 0.80, blue: 0.35)   // green
        }
    }

    /// Pick black or white for an icon/text drawn on top of `background`,
    /// based on its perceived luminance — so a Lime-green pin gets a dark icon
    /// and a Voi-coral pin gets a white one.
    static func contrastingColor(on background: Color) -> Color {
        let l = background.perceivedLuminance
        return l > 0.6 ? Color(white: 0.08) : .white
    }
}

extension Color {
    /// 0 (black) … 1 (white), using the Rec. 709 luma coefficients.
    var perceivedLuminance: Double {
        #if canImport(UIKit)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return Double(0.2126 * r + 0.7152 * g + 0.0722 * b)
        #else
        return 0.5
        #endif
    }

    /// Nudged brighter (hue preserved) until it reads as a thin outline/dot on a dark
    /// surface, so very dark brand colours — e.g. PubliBike maroon — don't vanish.
    /// Colours already bright enough are returned unchanged.
    func vivid(minLuminance: Double = 0.42) -> Color {
        #if canImport(UIKit)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
        guard lum > 0.001, lum < CGFloat(minLuminance) else { return self }
        let f = CGFloat(minLuminance) / lum
        return Color(.sRGB, red: min(r * f, 1), green: min(g * f, 1), blue: min(b * f, 1), opacity: Double(a))
        #else
        return self
        #endif
    }

    /// Create a Color from a hex string like "#00D632" or "00D632".
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        let r, g, b, a: Double
        switch s.count {
        case 8: // RRGGBBAA
            r = Double((v >> 24) & 0xff) / 255
            g = Double((v >> 16) & 0xff) / 255
            b = Double((v >> 8) & 0xff) / 255
            a = Double(v & 0xff) / 255
        default: // RRGGBB
            r = Double((v >> 16) & 0xff) / 255
            g = Double((v >> 8) & 0xff) / 255
            b = Double(v & 0xff) / 255
            a = 1
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}
