import SwiftUI
import UIKit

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

    func toHexString() -> String {
        let uiColor = UIColor(self)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        if uiColor.getRed(&r, green: &g, blue: &b, alpha: &a) {
            return String(
                format: "#%02X%02X%02X",
                Int(round(max(0, min(1, r)) * 255)),
                Int(round(max(0, min(1, g)) * 255)),
                Int(round(max(0, min(1, b)) * 255))
            )
        }
        return "#22C55E"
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
                ? Color(hex: "#10141A").opacity(0.42)
                : Color(hex: "#F4F7FA").opacity(0.48)
        case .incognito:
            return Color(hex: "#1C1430").opacity(0.54)
        case .parrotMax:
            return Color(hex: "#0D241C").opacity(0.54)
        }
    }

    static func liquidGlassBarTint(for mode: BrowsingMode, accent: Color, intensity: Double) -> Color {
        let base = modeTint(for: mode, accent: accent)
        let clamped = max(0.08, min(0.45, intensity))
        return base.opacity(clamped)
    }

    static func statusBarBackdropColor(for mode: BrowsingMode, accent: Color, colorScheme: ColorScheme, intensity: Double) -> Color {
        let base = modeTint(for: mode, accent: accent)
        let tintAmt = max(0.05, min(0.22, intensity * 0.65))
        switch mode {
        case .normal:
            let surface = colorScheme == .dark ? Color(hex: "#12161E").opacity(0.32) : Color.white.opacity(0.36)
            return tintAmt > 0.05 ? base.opacity(tintAmt) : surface
        case .incognito:
            return Color(hex: "#1C1430").opacity(0.44)
        case .parrotMax:
            return Color(hex: "#0D241C").opacity(0.44)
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

/// Groups adjacent Liquid Glass views inside SwiftUI's native `GlassEffectContainer` on iOS 26+
/// so sibling glass capsules and buttons seamlessly morph and refract together.
struct LiquidGlassGroup<Content: View>: View {
    var spacing: CGFloat = 10
    @ViewBuilder var content: () -> Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}

struct LiquidGlassSurfaceModifier: ViewModifier {
    var cornerRadius: CGFloat
    var tint: Color
    var tintOpacity: Double
    var interactive: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let base: Glass = tintOpacity > 0.005
                ? .regular.tint(tint.opacity(min(0.58, tintOpacity * 2.8)))
                : .regular
            content
                .glassEffect(interactive ? base.interactive() : base, in: shape)
        } else {
            fallbackSurface(content: content, shape: shape)
        }
        #else
        fallbackSurface(content: content, shape: shape)
        #endif
    }

    private func fallbackSurface(content: Content, shape: RoundedRectangle) -> some View {
        content
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(
                        LinearGradient(
                            colors: [
                                tint.opacity(min(0.40, tintOpacity * 1.35)),
                                tint.opacity(min(0.22, tintOpacity * 0.65))
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    // Subtle inner specular top highlight for Firefox-style Liquid Glass depth
                    shape.fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.28),
                                Color.white.opacity(0.06),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )
                }
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.42),
                            tint.opacity(min(0.36, tintOpacity * 1.15)),
                            Color.white.opacity(0.10),
                            Color.white.opacity(0.22)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.5
                )
            }
            .shadow(color: tint.opacity(min(0.18, tintOpacity * 0.55)), radius: 8, x: 0, y: 2)
            .shadow(color: Color.black.opacity(0.13), radius: 14, x: 0, y: 5)
    }
}

struct LiquidGlassCapsuleModifier: ViewModifier {
    var tint: Color
    var tintOpacity: Double
    var interactive: Bool

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let base: Glass = tintOpacity > 0.005
                ? .regular.tint(tint.opacity(min(0.58, tintOpacity * 2.8)))
                : .regular
            content
                .glassEffect(interactive ? base.interactive() : base, in: Capsule())
        } else {
            fallbackCapsule(content: content)
        }
        #else
        fallbackCapsule(content: content)
        #endif
    }

    private func fallbackCapsule(content: Content) -> some View {
        content
            .background {
                ZStack {
                    Capsule().fill(.ultraThinMaterial)
                    Capsule().fill(
                        LinearGradient(
                            colors: [
                                tint.opacity(min(0.40, tintOpacity * 1.35)),
                                tint.opacity(min(0.22, tintOpacity * 0.65))
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    // Subtle inner specular top highlight for Firefox-style Liquid Glass sheen
                    Capsule().fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.28),
                                Color.white.opacity(0.06),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )
                }
            }
            .overlay {
                Capsule().strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.44),
                            tint.opacity(min(0.38, tintOpacity * 1.2)),
                            Color.white.opacity(0.10),
                            Color.white.opacity(0.24)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.5
                )
            }
            .shadow(color: tint.opacity(min(0.18, tintOpacity * 0.55)), radius: 8, x: 0, y: 2)
            .shadow(color: Color.black.opacity(0.14), radius: 14, x: 0, y: 5)
    }
}

struct LiquidGlassCircleModifier: ViewModifier {
    var tint: Color
    var tintOpacity: Double
    var interactive: Bool

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let base: Glass = tintOpacity > 0.005
                ? .regular.tint(tint.opacity(min(0.58, tintOpacity * 2.8)))
                : .regular
            content
                .glassEffect(interactive ? base.interactive() : base, in: Circle())
        } else {
            fallbackCircle(content: content)
        }
        #else
        fallbackCircle(content: content)
        #endif
    }

    private func fallbackCircle(content: Content) -> some View {
        content
            .background {
                ZStack {
                    Circle().fill(.ultraThinMaterial)
                    Circle().fill(tint.opacity(min(0.38, tintOpacity * 1.25)))
                    Circle().fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.28), Color.clear],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )
                }
            }
            .overlay {
                Circle().strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.42), tint.opacity(min(0.34, tintOpacity * 1.1))],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.5
                )
            }
            .shadow(color: Color.black.opacity(0.13), radius: 10, x: 0, y: 3)
    }
}

/// Subtle top-edge gradient scrim behind the system status bar.
/// Fades smoothly from soft page/glass tint to `.clear` so status bar icons stay crisp with zero black box.
struct StatusBarGlassBackdrop: View {
    var mode: BrowsingMode
    var accent: Color
    var colorScheme: ColorScheme
    var intensity: Double
    var height: CGFloat
    var pageTint: Color? = nil

    var body: some View {
        let baseTint: Color = {
            if let pageTint {
                return pageTint.opacity(colorScheme == .dark ? 0.52 : 0.48)
            }
            return ThemePalette.statusBarBackdropColor(
                for: mode,
                accent: accent,
                colorScheme: colorScheme,
                intensity: intensity
            )
        }()
        let accentWash = ThemePalette.modeTint(for: mode, accent: accent)
            .opacity(max(0.04, min(0.18, intensity * 0.6)))

        VStack(spacing: 0) {
            ZStack {
                LinearGradient(
                    colors: [
                        baseTint,
                        baseTint.opacity(0.45),
                        Color.clear
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                LinearGradient(
                    colors: [
                        accentWash,
                        Color.clear
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .frame(height: max(0, height + 20))
            Spacer(minLength: 0)
        }
        .ignoresSafeArea(.container, edges: .top)
        .allowsHitTesting(false)
    }
}

/// Full-width Safari-style slim Liquid Glass strip integrated into the top status-bar area
/// when the iPad toolbar collapses on scroll. Blends smoothly with the webpage's theme color with zero black box.
struct LiquidGlassSlimTopStripBackground: View {
    var tint: Color
    var tintOpacity: Double
    var colorScheme: ColorScheme
    var pageTint: Color? = nil

    var body: some View {
        let clampedTint = min(0.28, max(0.04, tintOpacity * 0.85))
        ZStack(alignment: .bottom) {
            if let pageTint {
                Rectangle()
                    .fill(pageTint.opacity(colorScheme == .dark ? 0.55 : 0.45))
            }

            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                Rectangle()
                    .fill(.clear)
                    .glassEffect(.regular.tint(tint.opacity(clampedTint * 1.4)), in: Rectangle())
            } else {
                fallbackGlass(clampedTint: clampedTint)
            }
            #else
            fallbackGlass(clampedTint: clampedTint)
            #endif

            // Subtle inner top specular highlight for crisp glass sheen
            VStack(spacing: 0) {
                LinearGradient(
                    colors: [
                        Color.white.opacity(colorScheme == .dark ? 0.16 : 0.34),
                        Color.clear
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 6)
                Spacer(minLength: 0)
            }
            .allowsHitTesting(false)

            // Crisp 0.5pt bottom hairline divider
            Rectangle()
                .fill(colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.12))
                .frame(height: 0.5)
        }
    }

    private func fallbackGlass(clampedTint: Double) -> some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            LinearGradient(
                colors: [
                    tint.opacity(clampedTint * 1.15),
                    tint.opacity(clampedTint * 0.55)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }
}

/// Full-width edge-to-edge Liquid Glass chrome backdrop tinted with the active theme color.
/// Replaces flat dark/black boxes behind the status bar and toolbars so the live webpage refracts cleanly underneath.
struct LiquidGlassBarBackground: View {
    var tint: Color
    var tintOpacity: Double
    var edge: VerticalEdge = .top

    var body: some View {
        let topColors: [Color] = [
            tint.opacity(min(0.42, max(0.10, tintOpacity * 1.75))),
            tint.opacity(min(0.28, max(0.06, tintOpacity * 1.05)))
        ]
        let colors = edge == .top ? topColors : topColors.reversed()

        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            LinearGradient(
                colors: colors,
                startPoint: .top,
                endPoint: .bottom
            )
            // Subtle specular sheen along the inner glass edge
            VStack(spacing: 0) {
                if edge == .bottom {
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.32), tint.opacity(min(0.4, tintOpacity * 1.3))],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(height: 0.75)
                }
                Spacer(minLength: 0)
                if edge == .top {
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.28), tint.opacity(min(0.36, tintOpacity * 1.2))],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(height: 0.75)
                }
            }
        }
        .ignoresSafeArea(.container, edges: edge == .top ? .top : .bottom)
    }
}

extension View {
    /// Default `interactive: false` so multi-button glass containers never intercept wide finger
    /// taps on iOS/iPadOS 26 (pass `interactive: true` only on single-action glass buttons).
    func liquidGlass(
        cornerRadius: CGFloat = 14,
        tint: Color = .clear,
        tintOpacity: Double = 0.08,
        interactive: Bool = false
    ) -> some View {
        modifier(LiquidGlassSurfaceModifier(
            cornerRadius: cornerRadius,
            tint: tint,
            tintOpacity: tintOpacity,
            interactive: interactive
        ))
    }

    func liquidGlassCapsule(
        tint: Color = .clear,
        tintOpacity: Double = 0.08,
        interactive: Bool = false
    ) -> some View {
        modifier(LiquidGlassCapsuleModifier(
            tint: tint,
            tintOpacity: tintOpacity,
            interactive: interactive
        ))
    }

    func liquidGlassCircle(
        tint: Color = .clear,
        tintOpacity: Double = 0.08,
        interactive: Bool = false
    ) -> some View {
        modifier(LiquidGlassCircleModifier(
            tint: tint,
            tintOpacity: tintOpacity,
            interactive: interactive
        ))
    }
}
