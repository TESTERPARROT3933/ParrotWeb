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
            return colorScheme == .dark
                ? Color(hex: "#0D1014").opacity(0.86)
                : Color(hex: "#F2F5F8").opacity(0.86)
        case .incognito:
            return Color(hex: "#161124").opacity(0.9)
        case .parrotMax:
            return Color(hex: "#0A1B15").opacity(0.9)
        }
    }

    static func omniboxBackground(for mode: BrowsingMode, colorScheme: ColorScheme) -> Color {
        switch mode {
        case .normal:
            return colorScheme == .dark ? Color.white.opacity(0.08) : Color.white.opacity(0.55)
        case .incognito:
            return Color(hex: "#2B2142").opacity(0.75)
        case .parrotMax:
            return Color(hex: "#133025").opacity(0.75)
        }
    }

    static func backSymbol(isRTL: Bool) -> String {
        isRTL ? "chevron.right" : "chevron.left"
    }

    static func forwardSymbol(isRTL: Bool) -> String {
        isRTL ? "chevron.left" : "chevron.right"
    }
}

struct LiquidGlassSurfaceModifier: ViewModifier {
    var cornerRadius: CGFloat
    var tint: Color
    var tintOpacity: Double

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(tint.opacity(tintOpacity))
                }
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.42),
                            Color.white.opacity(0.12),
                            Color.white.opacity(0.04),
                            Color.white.opacity(0.22)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.9
                )
            }
            .shadow(color: Color.black.opacity(0.14), radius: 12, x: 0, y: 4)
    }
}

struct LiquidGlassCapsuleModifier: ViewModifier {
    var tint: Color
    var tintOpacity: Double

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    Capsule().fill(.ultraThinMaterial)
                    Capsule().fill(tint.opacity(tintOpacity))
                }
            }
            .overlay {
                Capsule().strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.46),
                            Color.white.opacity(0.14),
                            Color.white.opacity(0.05),
                            Color.white.opacity(0.24)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.9
                )
            }
            .shadow(color: Color.black.opacity(0.14), radius: 10, x: 0, y: 3)
    }
}

extension View {
    func liquidGlass(cornerRadius: CGFloat = 14, tint: Color = .clear, tintOpacity: Double = 0.08) -> some View {
        modifier(LiquidGlassSurfaceModifier(cornerRadius: cornerRadius, tint: tint, tintOpacity: tintOpacity))
    }

    func liquidGlassCapsule(tint: Color = .clear, tintOpacity: Double = 0.08) -> some View {
        modifier(LiquidGlassCapsuleModifier(tint: tint, tintOpacity: tintOpacity))
    }
}
