import Foundation
import UIKit

enum AppIconCategory: String, CaseIterable, Identifiable {
    case classic = "Classic & Backgrounds"
    case gradientGlass = "Gradient & Glass"
    case artistic = "Artistic & Stylized"
    case themed = "Themed & Modes"
    case momoCute = "Momo Cute Style"
    case retroStyle = "Retro Styles"

    var id: String { rawValue }
}

struct AppIconOption: Identifiable, Hashable, Codable {
    let id: String
    let title: String
    let categoryRaw: String
    let alternateIconName: String?
    let previewAssetName: String

    var category: AppIconCategory {
        AppIconCategory(rawValue: categoryRaw) ?? .classic
    }

    static let all: [AppIconOption] = [
        // Classic & Background Variants (10)
        AppIconOption(id: "default", title: "Default", categoryRaw: AppIconCategory.classic.rawValue, alternateIconName: nil, previewAssetName: "IconPreview_default"),
        AppIconOption(id: "pure_black", title: "Pure Black (OLED)", categoryRaw: AppIconCategory.classic.rawValue, alternateIconName: "AppIcon_pure_black", previewAssetName: "IconPreview_pure_black"),
        AppIconOption(id: "pure_white", title: "Pure White", categoryRaw: AppIconCategory.classic.rawValue, alternateIconName: "AppIcon_pure_white", previewAssetName: "IconPreview_pure_white"),
        AppIconOption(id: "midnight_navy", title: "Midnight Navy", categoryRaw: AppIconCategory.classic.rawValue, alternateIconName: "AppIcon_midnight_navy", previewAssetName: "IconPreview_midnight_navy"),
        AppIconOption(id: "emerald_deep", title: "Emerald Deep", categoryRaw: AppIconCategory.classic.rawValue, alternateIconName: "AppIcon_emerald_deep", previewAssetName: "IconPreview_emerald_deep"),
        AppIconOption(id: "sunset_coral", title: "Sunset Coral", categoryRaw: AppIconCategory.classic.rawValue, alternateIconName: "AppIcon_sunset_coral", previewAssetName: "IconPreview_sunset_coral"),
        AppIconOption(id: "royal_purple", title: "Royal Purple", categoryRaw: AppIconCategory.classic.rawValue, alternateIconName: "AppIcon_royal_purple", previewAssetName: "IconPreview_royal_purple"),
        AppIconOption(id: "ocean_cyan", title: "Ocean Cyan", categoryRaw: AppIconCategory.classic.rawValue, alternateIconName: "AppIcon_ocean_cyan", previewAssetName: "IconPreview_ocean_cyan"),
        AppIconOption(id: "warm_sand", title: "Warm Sand", categoryRaw: AppIconCategory.classic.rawValue, alternateIconName: "AppIcon_warm_sand", previewAssetName: "IconPreview_warm_sand"),
        AppIconOption(id: "slate_matte", title: "Slate Matte", categoryRaw: AppIconCategory.classic.rawValue, alternateIconName: "AppIcon_slate_matte", previewAssetName: "IconPreview_slate_matte"),

        // Gradient & Glass Variants (6)
        AppIconOption(id: "rainbow_pride", title: "Rainbow Pride", categoryRaw: AppIconCategory.gradientGlass.rawValue, alternateIconName: "AppIcon_rainbow_pride", previewAssetName: "IconPreview_rainbow_pride"),
        AppIconOption(id: "aurora_borealis", title: "Aurora Borealis", categoryRaw: AppIconCategory.gradientGlass.rawValue, alternateIconName: "AppIcon_aurora_borealis", previewAssetName: "IconPreview_aurora_borealis"),
        AppIconOption(id: "neon_cyberpunk", title: "Neon Cyberpunk", categoryRaw: AppIconCategory.gradientGlass.rawValue, alternateIconName: "AppIcon_neon_cyberpunk", previewAssetName: "IconPreview_neon_cyberpunk"),
        AppIconOption(id: "liquid_glass", title: "Liquid Glass", categoryRaw: AppIconCategory.gradientGlass.rawValue, alternateIconName: "AppIcon_liquid_glass", previewAssetName: "IconPreview_liquid_glass"),
        AppIconOption(id: "rose_gold", title: "Rose Gold", categoryRaw: AppIconCategory.gradientGlass.rawValue, alternateIconName: "AppIcon_rose_gold", previewAssetName: "IconPreview_rose_gold"),
        AppIconOption(id: "mint_breeze", title: "Mint Breeze", categoryRaw: AppIconCategory.gradientGlass.rawValue, alternateIconName: "AppIcon_mint_breeze", previewAssetName: "IconPreview_mint_breeze"),

        // Artistic & Stylized Logo Variants (8)
        AppIconOption(id: "pixelated", title: "Pixelated (8-bit)", categoryRaw: AppIconCategory.artistic.rawValue, alternateIconName: "AppIcon_pixelated", previewAssetName: "IconPreview_pixelated"),
        AppIconOption(id: "blueprint", title: "Blueprint Technical", categoryRaw: AppIconCategory.artistic.rawValue, alternateIconName: "AppIcon_blueprint", previewAssetName: "IconPreview_blueprint"),
        AppIconOption(id: "monochrome", title: "Monochrome Minimal", categoryRaw: AppIconCategory.artistic.rawValue, alternateIconName: "AppIcon_monochrome", previewAssetName: "IconPreview_monochrome"),
        AppIconOption(id: "inverted", title: "Inverted Negative", categoryRaw: AppIconCategory.artistic.rawValue, alternateIconName: "AppIcon_inverted", previewAssetName: "IconPreview_inverted"),
        AppIconOption(id: "sketch", title: "Sketch / Outline", categoryRaw: AppIconCategory.artistic.rawValue, alternateIconName: "AppIcon_sketch", previewAssetName: "IconPreview_sketch"),
        AppIconOption(id: "glitch_vaporwave", title: "Glitch Vaporwave", categoryRaw: AppIconCategory.artistic.rawValue, alternateIconName: "AppIcon_glitch_vaporwave", previewAssetName: "IconPreview_glitch_vaporwave"),
        AppIconOption(id: "golden_foil", title: "Golden Foil", categoryRaw: AppIconCategory.artistic.rawValue, alternateIconName: "AppIcon_golden_foil", previewAssetName: "IconPreview_golden_foil"),
        AppIconOption(id: "holographic", title: "Holographic", categoryRaw: AppIconCategory.artistic.rawValue, alternateIconName: "AppIcon_holographic", previewAssetName: "IconPreview_holographic"),

        // Themed & Mode Variants (6)
        AppIconOption(id: "parrot_max", title: "Parrot Max Shield", categoryRaw: AppIconCategory.themed.rawValue, alternateIconName: "AppIcon_parrot_max", previewAssetName: "IconPreview_parrot_max"),
        AppIconOption(id: "stealth_dark", title: "Stealth Dark", categoryRaw: AppIconCategory.themed.rawValue, alternateIconName: "AppIcon_stealth_dark", previewAssetName: "IconPreview_stealth_dark"),
        AppIconOption(id: "retro_mac", title: "Retro 90s Mac", categoryRaw: AppIconCategory.themed.rawValue, alternateIconName: "AppIcon_retro_mac", previewAssetName: "IconPreview_retro_mac"),
        AppIconOption(id: "pastel_kawaii", title: "Pastel Kawaii", categoryRaw: AppIconCategory.themed.rawValue, alternateIconName: "AppIcon_pastel_kawaii", previewAssetName: "IconPreview_pastel_kawaii"),
        AppIconOption(id: "forest_camo", title: "Forest Camo", categoryRaw: AppIconCategory.themed.rawValue, alternateIconName: "AppIcon_forest_camo", previewAssetName: "IconPreview_forest_camo"),
        AppIconOption(id: "matrix_terminal", title: "Matrix Terminal", categoryRaw: AppIconCategory.themed.rawValue, alternateIconName: "AppIcon_matrix_terminal", previewAssetName: "IconPreview_matrix_terminal"),

        // Momo Cute Style Variants (3)
        AppIconOption(id: "momo_chibi", title: "Momo Chibi Parrot", categoryRaw: AppIconCategory.momoCute.rawValue, alternateIconName: "AppIcon_momo_chibi", previewAssetName: "IconPreview_momo_chibi"),
        AppIconOption(id: "momo_sleepy", title: "Momo Sleepy Cozy", categoryRaw: AppIconCategory.momoCute.rawValue, alternateIconName: "AppIcon_momo_sleepy", previewAssetName: "IconPreview_momo_sleepy"),
        AppIconOption(id: "momo_berry", title: "Momo Berry Boba", categoryRaw: AppIconCategory.momoCute.rawValue, alternateIconName: "AppIcon_momo_berry", previewAssetName: "IconPreview_momo_berry"),

        // Retro Style Variants (4)
        AppIconOption(id: "retro_synthwave", title: "Retro 80s Synthwave", categoryRaw: AppIconCategory.retroStyle.rawValue, alternateIconName: "AppIcon_retro_synthwave", previewAssetName: "IconPreview_retro_synthwave"),
        AppIconOption(id: "retro_arcade_16bit", title: "Retro 16-Bit Arcade", categoryRaw: AppIconCategory.retroStyle.rawValue, alternateIconName: "AppIcon_retro_arcade_16bit", previewAssetName: "IconPreview_retro_arcade_16bit"),
        AppIconOption(id: "retro_vintage_70s", title: "Retro 1970s Badge", categoryRaw: AppIconCategory.retroStyle.rawValue, alternateIconName: "AppIcon_retro_vintage_70s", previewAssetName: "IconPreview_retro_vintage_70s"),
        AppIconOption(id: "retro_mac_1bit", title: "Retro 1-Bit Mac", categoryRaw: AppIconCategory.retroStyle.rawValue, alternateIconName: "AppIcon_retro_mac_1bit", previewAssetName: "IconPreview_retro_mac_1bit")
    ]

    static func option(forID id: String) -> AppIconOption {
        all.first(where: { $0.id == id }) ?? all[0]
    }

    static func options(in category: AppIconCategory) -> [AppIconOption] {
        all.filter { $0.category == category }
    }

    @MainActor
    static func apply(_ option: AppIconOption, completion: ((Error?) -> Void)? = nil) {
        guard UIApplication.shared.supportsAlternateIcons else {
            completion?(nil)
            return
        }
        UIApplication.shared.setAlternateIconName(option.alternateIconName) { error in
            Task { @MainActor in
                completion?(error)
            }
        }
    }
}
