import Foundation
import SwiftUI

enum BrowsingMode: String, Codable, CaseIterable, Identifiable, Hashable {
    case normal
    case incognito
    case parrotMax

    var id: String { rawValue }

    var title: String {
        switch self {
        case .normal: return "Normal"
        case .incognito: return "Incognito"
        case .parrotMax: return "Parrot Mode"
        }
    }

    var shortTitle: String {
        switch self {
        case .normal: return "Normal"
        case .incognito: return "Private"
        case .parrotMax: return "Parrot"
        }
    }

    var subtitle: String {
        switch self {
        case .normal: return "Standard browsing with synced history and cookies"
        case .incognito: return "Ephemeral session with no saved history or cookies"
        case .parrotMax: return "Max Privacy: strict tracker blocking, HTTPS-Only, tracking param stripping, DuckDuckGo"
        }
    }

    var sfSymbol: String {
        switch self {
        case .normal: return "globe"
        case .incognito: return "eye.slash"
        case .parrotMax: return "shield.lefthalf.filled"
        }
    }

    var isEphemeral: Bool {
        self != .normal
    }
}

enum SearchEngine: String, Codable, CaseIterable, Identifiable, Hashable {
    case google
    case duckduckgo
    case bing
    case brave
    case yahoo
    case ecosia
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .google: return "Google"
        case .duckduckgo: return "DuckDuckGo"
        case .bing: return "Bing"
        case .brave: return "Brave Search"
        case .yahoo: return "Yahoo"
        case .ecosia: return "Ecosia"
        case .custom: return "Custom"
        }
    }

    var sfSymbol: String {
        switch self {
        case .google: return "magnifyingglass"
        case .duckduckgo: return "shield.checkered"
        case .bing: return "sparkle.magnifyingglass"
        case .brave: return "shield"
        case .yahoo: return "globe.americas"
        case .ecosia: return "leaf"
        case .custom: return "slider.horizontal.3"
        }
    }

    func searchURL(for query: String, customTemplate: String) -> URL? {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        let template: String
        switch self {
        case .google:
            template = "https://www.google.com/search?q=%@"
        case .duckduckgo:
            template = "https://duckduckgo.com/?q=%@"
        case .bing:
            template = "https://www.bing.com/search?q=%@"
        case .brave:
            template = "https://search.brave.com/search?q=%@"
        case .yahoo:
            template = "https://search.yahoo.com/search?p=%@"
        case .ecosia:
            template = "https://www.ecosia.org/search?q=%@"
        case .custom:
            let trimmed = customTemplate.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.contains("{query}") {
                return URL(string: trimmed.replacingOccurrences(of: "{query}", with: encoded))
            } else if trimmed.contains("%s") {
                return URL(string: trimmed.replacingOccurrences(of: "%s", with: encoded))
            } else if !trimmed.isEmpty {
                return URL(string: trimmed + encoded)
            }
            template = "https://duckduckgo.com/?q=%@"
        }
        return URL(string: String(format: template, encoded))
    }
}

enum ThemeMode: String, Codable, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum AccentPreset: String, Codable, CaseIterable, Identifiable {
    case green
    case blue
    case purple
    case amber
    case rose
    case cyan
    case teal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .green: return "Parrot Green"
        case .blue: return "Ocean Blue"
        case .purple: return "Royal Purple"
        case .amber: return "Warm Amber"
        case .rose: return "Coral Rose"
        case .cyan: return "Sky Cyan"
        case .teal: return "Deep Teal"
        }
    }

    var hex: String {
        switch self {
        case .green: return "#22C55E"
        case .blue: return "#3B82F6"
        case .purple: return "#8B5CF6"
        case .amber: return "#F59E0B"
        case .rose: return "#F43F5E"
        case .cyan: return "#06B6D4"
        case .teal: return "#14B8A6"
        }
    }

    var color: Color {
        Color(hex: hex)
    }
}

enum WallpaperPreset: String, Codable, CaseIterable, Identifiable {
    case parrotNight
    case emeraldMist
    case midnightOcean
    case warmSand
    case obsidianMinimal
    case slateDusk

    var id: String { rawValue }

    var title: String {
        switch self {
        case .parrotNight: return "Parrot Night"
        case .emeraldMist: return "Emerald Mist"
        case .midnightOcean: return "Midnight Ocean"
        case .warmSand: return "Warm Sand"
        case .obsidianMinimal: return "Obsidian Minimal"
        case .slateDusk: return "Slate Dusk"
        }
    }

    var gradientColors: [Color] {
        switch self {
        case .parrotNight:
            return [Color(hex: "#0B1F17"), Color(hex: "#102A20"), Color(hex: "#0A1210")]
        case .emeraldMist:
            return [Color(hex: "#0F3D2E"), Color(hex: "#195A43"), Color(hex: "#0E241C")]
        case .midnightOcean:
            return [Color(hex: "#0B192C"), Color(hex: "#153256"), Color(hex: "#09111E")]
        case .warmSand:
            return [Color(hex: "#2C241B"), Color(hex: "#4A3A28"), Color(hex: "#1F1912")]
        case .obsidianMinimal:
            return [Color(hex: "#111317"), Color(hex: "#181B21"), Color(hex: "#0D0F12")]
        case .slateDusk:
            return [Color(hex: "#1E1B2E"), Color(hex: "#31294D"), Color(hex: "#141220")]
        }
    }
}

enum TabBarStyle: String, Codable, CaseIterable, Identifiable {
    case sidebar
    case horizontal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sidebar: return "Vertical Sidebar"
        case .horizontal: return "Horizontal Tab Strip"
        }
    }
}

enum CompactBarPosition: String, Codable, CaseIterable, Identifiable {
    case bottom
    case top

    var id: String { rawValue }

    var title: String {
        switch self {
        case .bottom: return "Bottom Bar"
        case .top: return "Top Bar"
        }
    }
}

enum SiteContentMode: String, Codable, CaseIterable, Identifiable {
    case auto
    case desktop
    case mobile

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: return "Automatic"
        case .desktop: return "Desktop Site"
        case .mobile: return "Mobile Site"
        }
    }
}

enum ReaderTheme: String, Codable, CaseIterable, Identifiable {
    case light
    case sepia
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: return "Light"
        case .sepia: return "Sepia"
        case .dark: return "Dark"
        }
    }
}

enum ReaderFont: String, Codable, CaseIterable, Identifiable {
    case sans
    case serif
    case mono

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sans: return "Sans"
        case .serif: return "Serif"
        case .mono: return "Mono"
        }
    }
}

enum SidePanelTab: String, Codable, CaseIterable, Identifiable {
    case notes
    case readingList
    case companion

    var id: String { rawValue }

    var title: String {
        switch self {
        case .notes: return "Notes"
        case .readingList: return "Reading List"
        case .companion: return "Companion"
        }
    }

    var sfSymbol: String {
        switch self {
        case .notes: return "note.text"
        case .readingList: return "eyeglasses"
        case .companion: return "rectangle.split.2x1"
        }
    }
}

enum HistoryClearRange: String, CaseIterable, Identifiable {
    case lastHour
    case last24Hours
    case last7Days
    case allTime

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lastHour: return "Last Hour"
        case .last24Hours: return "Last 24 Hours"
        case .last7Days: return "Last 7 Days"
        case .allTime: return "All Time"
        }
    }

    func cutoffDate(from reference: Date = Date()) -> Date? {
        switch self {
        case .lastHour:
            return reference.addingTimeInterval(-3600)
        case .last24Hours:
            return reference.addingTimeInterval(-86400)
        case .last7Days:
            return reference.addingTimeInterval(-604800)
        case .allTime:
            return nil
        }
    }
}

struct BrowserLanguage: Identifiable, Hashable, Codable {
    let code: String
    let name: String
    let nativeName: String
    let isRTL: Bool

    var id: String { code }

    static let rtlCodes: Set<String> = [
        "ar", "he", "iw", "fa", "ur", "ps", "sd", "ug", "yi", "dv", "ckb", "ku"
    ]

    static func isRTLCode(_ code: String) -> Bool {
        let base = code.lowercased().split(separator: "-").first.map(String.init) ?? code.lowercased()
        return rtlCodes.contains(base)
    }

    static let all: [BrowserLanguage] = [
        BrowserLanguage(code: "en", name: "English", nativeName: "English", isRTL: false),
        BrowserLanguage(code: "ar", name: "Arabic", nativeName: "العربية", isRTL: true),
        BrowserLanguage(code: "he", name: "Hebrew", nativeName: "עברית", isRTL: true),
        BrowserLanguage(code: "fa", name: "Persian", nativeName: "فارسی", isRTL: true),
        BrowserLanguage(code: "ur", name: "Urdu", nativeName: "اردو", isRTL: true),
        BrowserLanguage(code: "es", name: "Spanish", nativeName: "Español", isRTL: false),
        BrowserLanguage(code: "fr", name: "French", nativeName: "Français", isRTL: false),
        BrowserLanguage(code: "de", name: "German", nativeName: "Deutsch", isRTL: false),
        BrowserLanguage(code: "it", name: "Italian", nativeName: "Italiano", isRTL: false),
        BrowserLanguage(code: "pt", name: "Portuguese", nativeName: "Português", isRTL: false),
        BrowserLanguage(code: "ru", name: "Russian", nativeName: "Русский", isRTL: false),
        BrowserLanguage(code: "ja", name: "Japanese", nativeName: "日本語", isRTL: false),
        BrowserLanguage(code: "ko", name: "Korean", nativeName: "한국어", isRTL: false),
        BrowserLanguage(code: "zh-CN", name: "Chinese (Simplified)", nativeName: "简体中文", isRTL: false),
        BrowserLanguage(code: "zh-TW", name: "Chinese (Traditional)", nativeName: "繁體中文", isRTL: false),
        BrowserLanguage(code: "hi", name: "Hindi", nativeName: "हिन्दी", isRTL: false),
        BrowserLanguage(code: "th", name: "Thai", nativeName: "ไทย", isRTL: false),
        BrowserLanguage(code: "vi", name: "Vietnamese", nativeName: "Tiếng Việt", isRTL: false),
        BrowserLanguage(code: "tr", name: "Turkish", nativeName: "Türkçe", isRTL: false),
        BrowserLanguage(code: "id", name: "Indonesian", nativeName: "Bahasa Indonesia", isRTL: false),
        BrowserLanguage(code: "nl", name: "Dutch", nativeName: "Nederlands", isRTL: false),
        BrowserLanguage(code: "pl", name: "Polish", nativeName: "Polski", isRTL: false)
    ]

    static func language(for code: String) -> BrowserLanguage {
        all.first(where: { $0.code.caseInsensitiveCompare(code) == .orderedSame }) ?? all[0]
    }
}

struct QuickDialItem: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var title: String
    var urlString: String
    var sfSymbol: String

    static let defaults: [QuickDialItem] = [
        QuickDialItem(title: "DuckDuckGo", urlString: "https://duckduckgo.com", sfSymbol: "magnifyingglass"),
        QuickDialItem(title: "Wikipedia", urlString: "https://www.wikipedia.org", sfSymbol: "book"),
        QuickDialItem(title: "GitHub", urlString: "https://github.com", sfSymbol: "chevron.left.forwardslash.chevron.right"),
        QuickDialItem(title: "Apple", urlString: "https://www.apple.com", sfSymbol: "laptopcomputer"),
        QuickDialItem(title: "MDN Docs", urlString: "https://developer.mozilla.org", sfSymbol: "doc.text"),
        QuickDialItem(title: "News", urlString: "https://news.ycombinator.com", sfSymbol: "newspaper")
    ]
}

struct Workspace: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var sfSymbol: String
    var accentHex: String
    var isDefault: Bool = false

    static func makeDefault() -> Workspace {
        Workspace(name: "Personal", sfSymbol: "house", accentHex: AccentPreset.green.hex, isDefault: true)
    }
}

struct TabGroup: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var colorHex: String
    var isCollapsed: Bool = false
    var workspaceID: UUID
}

struct ClosedTabRecord: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var title: String
    var urlString: String
    var mode: BrowsingMode
    var closedAt: Date = Date()
    var workspaceID: UUID
}

struct PersistedTabState: Codable, Identifiable, Equatable {
    var id: UUID
    var urlString: String?
    var title: String
    var isPinned: Bool
    var groupID: UUID?
    var workspaceID: UUID
    var zoomLevel: Double
    var contentMode: SiteContentMode
}

struct BookmarkItem: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var title: String
    var urlString: String
    var folder: String
    var createdAt: Date = Date()
}

struct ReadingListItem: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var title: String
    var urlString: String
    var excerpt: String
    var isRead: Bool = false
    var addedAt: Date = Date()
}

struct HistoryEntry: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var title: String
    var urlString: String
    var host: String
    var visitedAt: Date = Date()
}

struct SavedCredential: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var host: String
    var username: String
    var password: String
    var notes: String = ""
    var updatedAt: Date = Date()
}

struct SecurityCertificateInfo: Equatable {
    var host: String
    var isSecure: Bool
    var protocolDescription: String
    var subjectSummary: String
    var issuerSummary: String
    var validFrom: String
    var validUntil: String
    var certificateCount: Int
}

struct JSAlertRequest: Identifiable {
    enum Kind {
        case alert
        case confirm
        case prompt(defaultText: String)
    }

    let id = UUID()
    let kind: Kind
    let host: String
    let message: String
    let onComplete: (Bool, String?) -> Void
}

struct PermissionPromptRequest: Identifiable {
    let id = UUID()
    let host: String
    let mediaDescription: String
    let onDecision: (Bool) -> Void
}

struct TappedImageInfo: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    let alt: String
}

enum ContextMenuAction {
    case openInNewTab(URL)
    case openInIncognito(URL)
    case openInParrotMode(URL)
    case openInSplitView(URL)
    case copyLink(URL)
    case shareURL(URL)
    case createQRCode(URL, String)
    case saveImage(URL)
}

enum AppSheet: Identifiable {
    case tabSwitcher
    case bookmarksHistory
    case downloads
    case passwordVault
    case settings
    case qrGenerator(url: String, title: String)
    case qrScanner
    case translate
    case commandPalette
    case certificate
    case readerOptions
    case sidePanel
    case pageMenu
    case sendTab
    case oauthPopup(url: URL)

    var id: String {
        switch self {
        case .tabSwitcher: return "tabSwitcher"
        case .bookmarksHistory: return "bookmarksHistory"
        case .downloads: return "downloads"
        case .passwordVault: return "passwordVault"
        case .settings: return "settings"
        case .qrGenerator(let url, _): return "qrGenerator-\(url)"
        case .qrScanner: return "qrScanner"
        case .translate: return "translate"
        case .commandPalette: return "commandPalette"
        case .certificate: return "certificate"
        case .readerOptions: return "readerOptions"
        case .sidePanel: return "sidePanel"
        case .pageMenu: return "pageMenu"
        case .sendTab: return "sendTab"
        case .oauthPopup(let url): return "oauthPopup-\(url.absoluteString)"
        }
    }
}
