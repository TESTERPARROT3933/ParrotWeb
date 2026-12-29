import SwiftUI

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b, a: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b, a) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF, 255)
        case 8:
            (r, g, b, a) = ((int >> 24) & 0xFF, (int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b, a) = (34, 197, 94, 255)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: Double(a) / 255.0
        )
    }
}

struct ThemePalette {
    static let incognitoTint = Color(hex: "#8B5CF6")
    static let parrotMaxTint = Color(hex: "#10B981")

    static func modeTint(for mode: BrowsingMode, accent: Color) -> Color {
        switch mode {
        case .normal: return accent
        case .incognito: return incognitoTint
        case .parrotMax: return parrotMaxTint
        }
    }

    static func chromeBackground(for mode: BrowsingMode, colorScheme: ColorScheme, highContrast: Bool) -> Color {
        switch mode {
        case .normal:
            if highContrast {
                return colorScheme == .dark ? .black : .white
            }
            return Color(uiColor: .secondarySystemBackground)
        case .incognito:
            return Color(hex: "#181424")
        case .parrotMax:
            return Color(hex: "#0D1D17")
        }
    }

    static func omniboxBackground(for mode: BrowsingMode, colorScheme: ColorScheme) -> Color {
        switch mode {
        case .normal:
            return Color(uiColor: .tertiarySystemFill)
        case .incognito:
            return Color(hex: "#261F38")
        case .parrotMax:
            return Color(hex: "#142E24")
        }
    }

    static func backSymbol(isRTL: Bool) -> String {
        isRTL ? "chevron.right" : "chevron.left"
    }

    static func forwardSymbol(isRTL: Bool) -> String {
        isRTL ? "chevron.left" : "chevron.right"
    }
}
