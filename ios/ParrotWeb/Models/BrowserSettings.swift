import Foundation
import ImageIO
import SwiftUI
import UIKit

@MainActor
final class BrowserSettings: ObservableObject {
    private let defaults: UserDefaults

    @Published var themeMode: ThemeMode {
        didSet { defaults.set(themeMode.rawValue, forKey: Keys.themeMode) }
    }
    @Published var accentPreset: AccentPreset {
        didSet { defaults.set(accentPreset.rawValue, forKey: Keys.accentPreset) }
    }
    @Published var wallpaperPreset: WallpaperPreset {
        didSet { defaults.set(wallpaperPreset.rawValue, forKey: Keys.wallpaperPreset) }
    }
    @Published var tabBarStyle: TabBarStyle {
        didSet { defaults.set(tabBarStyle.rawValue, forKey: Keys.tabBarStyle) }
    }
    @Published var compactBarPosition: CompactBarPosition {
        didSet { defaults.set(compactBarPosition.rawValue, forKey: Keys.compactBarPosition) }
    }
    @Published var searchEngine: SearchEngine {
        didSet { defaults.set(searchEngine.rawValue, forKey: Keys.searchEngine) }
    }
    @Published var customSearchTemplate: String {
        didSet { defaults.set(customSearchTemplate, forKey: Keys.customSearchTemplate) }
    }
    @Published var adBlockEnabled: Bool {
        didSet { defaults.set(adBlockEnabled, forKey: Keys.adBlockEnabled) }
    }
    @Published var adBlockAllowlist: [String] {
        didSet { defaults.set(adBlockAllowlist, forKey: Keys.adBlockAllowlist) }
    }
    @Published var httpsOnlyEnabled: Bool {
        didSet { defaults.set(httpsOnlyEnabled, forKey: Keys.httpsOnlyEnabled) }
    }
    @Published var defaultZoom: Double {
        didSet { defaults.set(defaultZoom, forKey: Keys.defaultZoom) }
    }
    @Published var forceDarkModeDefault: Bool {
        didSet { defaults.set(forceDarkModeDefault, forKey: Keys.forceDarkModeDefault) }
    }
    @Published var requestDesktopDefault: Bool {
        didSet { defaults.set(requestDesktopDefault, forKey: Keys.requestDesktopDefault) }
    }
    @Published var siteZoomOverrides: [String: Double] {
        didSet { saveCodable(siteZoomOverrides, forKey: Keys.siteZoomOverrides) }
    }
    @Published var siteContentModeOverrides: [String: SiteContentMode] {
        didSet { saveCodable(siteContentModeOverrides, forKey: Keys.siteContentModeOverrides) }
    }
    @Published var siteForceDarkOverrides: [String: Bool] {
        didSet { saveCodable(siteForceDarkOverrides, forKey: Keys.siteForceDarkOverrides) }
    }
    @Published var readerFont: ReaderFont {
        didSet { defaults.set(readerFont.rawValue, forKey: Keys.readerFont) }
    }
    @Published var readerTheme: ReaderTheme {
        didSet { defaults.set(readerTheme.rawValue, forKey: Keys.readerTheme) }
    }
    @Published var readerFontSize: Double {
        didSet { defaults.set(readerFontSize, forKey: Keys.readerFontSize) }
    }
    @Published var languageCode: String {
        didSet { defaults.set(languageCode, forKey: Keys.languageCode) }
    }
    @Published var textScale: Double {
        didSet { defaults.set(textScale, forKey: Keys.textScale) }
    }
    @Published var highContrast: Bool {
        didSet { defaults.set(highContrast, forKey: Keys.highContrast) }
    }
    @Published var reducedMotion: Bool {
        didSet { defaults.set(reducedMotion, forKey: Keys.reducedMotion) }
    }
    @Published var quickDials: [QuickDialItem] {
        didSet { saveCodable(quickDials, forKey: Keys.quickDials) }
    }
    @Published var customWallpaperFilename: String? {
        didSet { defaults.set(customWallpaperFilename, forKey: Keys.customWallpaperFilename) }
    }
    @Published var wallpaperDimAmount: Double {
        didSet { defaults.set(wallpaperDimAmount, forKey: Keys.wallpaperDimAmount) }
    }
    @Published var wallpaperBlurRadius: Double {
        didSet { defaults.set(wallpaperBlurRadius, forKey: Keys.wallpaperBlurRadius) }
    }
    @Published private(set) var customWallpaperVersion: Int = 0
    @Published private(set) var customWallpaperImage: UIImage?

    var isRTL: Bool {
        BrowserLanguage.isRTLCode(languageCode)
    }

    var layoutDirection: LayoutDirection {
        isRTL ? .rightToLeft : .leftToRight
    }

    var accentColor: Color {
        accentPreset.color
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        self.themeMode = ThemeMode(rawValue: defaults.string(forKey: Keys.themeMode) ?? "") ?? .system
        self.accentPreset = AccentPreset(rawValue: defaults.string(forKey: Keys.accentPreset) ?? "") ?? .green
        self.wallpaperPreset = WallpaperPreset(rawValue: defaults.string(forKey: Keys.wallpaperPreset) ?? "") ?? .parrotNight
        self.tabBarStyle = TabBarStyle(rawValue: defaults.string(forKey: Keys.tabBarStyle) ?? "") ?? .sidebar
        self.compactBarPosition = CompactBarPosition(rawValue: defaults.string(forKey: Keys.compactBarPosition) ?? "") ?? .bottom
        self.searchEngine = SearchEngine(rawValue: defaults.string(forKey: Keys.searchEngine) ?? "") ?? .duckduckgo
        self.customSearchTemplate = defaults.string(forKey: Keys.customSearchTemplate) ?? ""
        self.adBlockEnabled = defaults.object(forKey: Keys.adBlockEnabled) as? Bool ?? true
        self.adBlockAllowlist = defaults.stringArray(forKey: Keys.adBlockAllowlist) ?? []
        self.httpsOnlyEnabled = defaults.object(forKey: Keys.httpsOnlyEnabled) as? Bool ?? false
        let storedZoom = defaults.double(forKey: Keys.defaultZoom)
        self.defaultZoom = storedZoom > 0 ? storedZoom : 1.0
        self.forceDarkModeDefault = defaults.bool(forKey: Keys.forceDarkModeDefault)
        self.requestDesktopDefault = defaults.bool(forKey: Keys.requestDesktopDefault)
        self.siteZoomOverrides = Self.loadCodable(from: defaults, key: Keys.siteZoomOverrides) ?? [:]
        self.siteContentModeOverrides = Self.loadCodable(from: defaults, key: Keys.siteContentModeOverrides) ?? [:]
        self.siteForceDarkOverrides = Self.loadCodable(from: defaults, key: Keys.siteForceDarkOverrides) ?? [:]
        self.readerFont = ReaderFont(rawValue: defaults.string(forKey: Keys.readerFont) ?? "") ?? .sans
        self.readerTheme = ReaderTheme(rawValue: defaults.string(forKey: Keys.readerTheme) ?? "") ?? .dark
        let storedReaderSize = defaults.double(forKey: Keys.readerFontSize)
        self.readerFontSize = storedReaderSize > 0 ? storedReaderSize : 18
        let preferredLang = Locale.preferredLanguages.first?.split(separator: "-").first.map(String.init) ?? "en"
        self.languageCode = defaults.string(forKey: Keys.languageCode) ?? preferredLang
        let storedTextScale = defaults.double(forKey: Keys.textScale)
        self.textScale = storedTextScale > 0 ? storedTextScale : 1.0
        self.highContrast = defaults.bool(forKey: Keys.highContrast)
        self.reducedMotion = defaults.bool(forKey: Keys.reducedMotion)
        self.quickDials = Self.loadCodable(from: defaults, key: Keys.quickDials) ?? QuickDialItem.defaults
        self.customWallpaperFilename = defaults.string(forKey: Keys.customWallpaperFilename)
        let storedDim = defaults.object(forKey: Keys.wallpaperDimAmount) as? Double
        self.wallpaperDimAmount = storedDim ?? 0.35
        self.wallpaperBlurRadius = defaults.double(forKey: Keys.wallpaperBlurRadius)
        self.customWallpaperImage = Self.loadImageFromDisk(url: self.customWallpaperURL)
    }

    var customWallpaperURL: URL? {
        guard let name = customWallpaperFilename, !name.isEmpty else { return nil }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return appSupport.appendingPathComponent("ParrotWeb", isDirectory: true).appendingPathComponent(name)
    }

    nonisolated static func downsampleWallpaperData(_ data: Data, maxPixelSize: Int = 1920) -> Data? {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else {
            return UIImage(data: data)?.jpegData(compressionQuality: 0.82)
        }
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else {
            return UIImage(data: data)?.jpegData(compressionQuality: 0.82)
        }
        return UIImage(cgImage: cgImage).jpegData(compressionQuality: 0.82)
    }

    nonisolated private static func loadImageFromDisk(url: URL?) -> UIImage? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    func setCustomWallpaperAsync(from data: Data) async {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = appSupport.appendingPathComponent("ParrotWeb", isDirectory: true)
        let filename = "custom-wallpaper.jpg"
        let dest = dir.appendingPathComponent(filename)

        let preparedImage: UIImage? = await Task.detached(priority: .userInitiated) {
            let jpeg = Self.downsampleWallpaperData(data, maxPixelSize: 1920) ?? data
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? jpeg.write(to: dest, options: [.atomic])
            return UIImage(data: jpeg)
        }.value

        customWallpaperFilename = filename
        customWallpaperImage = preparedImage
        customWallpaperVersion += 1
    }

    func saveCustomWallpaperData(_ data: Data) {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = appSupport.appendingPathComponent("ParrotWeb", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let filename = "custom-wallpaper.jpg"
        let dest = dir.appendingPathComponent(filename)
        let jpeg = Self.downsampleWallpaperData(data, maxPixelSize: 1920) ?? data
        try? jpeg.write(to: dest, options: [.atomic])
        customWallpaperFilename = filename
        customWallpaperImage = UIImage(data: jpeg)
        customWallpaperVersion += 1
    }

    func loadCustomWallpaperImage() -> UIImage? {
        if let cached = customWallpaperImage { return cached }
        let loaded = Self.loadImageFromDisk(url: customWallpaperURL)
        customWallpaperImage = loaded
        return loaded
    }

    func clearCustomWallpaper() {
        if let url = customWallpaperURL {
            try? FileManager.default.removeItem(at: url)
        }
        customWallpaperFilename = nil
        customWallpaperImage = nil
        customWallpaperVersion += 1
    }

    func isHostAllowlisted(_ host: String) -> Bool {
        let normalized = host.lowercased()
        return adBlockAllowlist.contains(normalized)
    }

    func toggleAllowlist(host: String) {
        let normalized = host.lowercased()
        guard !normalized.isEmpty else { return }
        if let idx = adBlockAllowlist.firstIndex(of: normalized) {
            adBlockAllowlist.remove(at: idx)
        } else {
            adBlockAllowlist.append(normalized)
        }
    }

    func zoom(forHost host: String?) -> Double {
        guard let host = host?.lowercased(), !host.isEmpty else { return defaultZoom }
        return siteZoomOverrides[host] ?? defaultZoom
    }

    func setZoom(_ zoom: Double, forHost host: String?) {
        let clamped = min(max(zoom, 0.5), 2.5)
        if let host = host?.lowercased(), !host.isEmpty {
            siteZoomOverrides[host] = clamped
        } else {
            defaultZoom = clamped
        }
    }

    func contentMode(forHost host: String?) -> SiteContentMode {
        if let host = host?.lowercased(), !host.isEmpty, let override = siteContentModeOverrides[host] {
            return override
        }
        return requestDesktopDefault ? .desktop : .auto
    }

    func setContentMode(_ mode: SiteContentMode, forHost host: String?) {
        guard let host = host?.lowercased(), !host.isEmpty else { return }
        siteContentModeOverrides[host] = mode
    }

    func forceDark(forHost host: String?) -> Bool {
        if let host = host?.lowercased(), !host.isEmpty, let override = siteForceDarkOverrides[host] {
            return override
        }
        return forceDarkModeDefault
    }

    func setForceDark(_ enabled: Bool, forHost host: String?) {
        guard let host = host?.lowercased(), !host.isEmpty else {
            forceDarkModeDefault = enabled
            return
        }
        siteForceDarkOverrides[host] = enabled
    }

    func resetQuickDials() {
        quickDials = QuickDialItem.defaults
    }

    private func saveCodable<T: Encodable>(_ value: T, forKey key: String) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }

    private static func loadCodable<T: Decodable>(from defaults: UserDefaults, key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private enum Keys {
        static let themeMode = "pw.settings.themeMode"
        static let accentPreset = "pw.settings.accentPreset"
        static let wallpaperPreset = "pw.settings.wallpaperPreset"
        static let tabBarStyle = "pw.settings.tabBarStyle"
        static let compactBarPosition = "pw.settings.compactBarPosition"
        static let searchEngine = "pw.settings.searchEngine"
        static let customSearchTemplate = "pw.settings.customSearchTemplate"
        static let adBlockEnabled = "pw.settings.adBlockEnabled"
        static let adBlockAllowlist = "pw.settings.adBlockAllowlist"
        static let httpsOnlyEnabled = "pw.settings.httpsOnlyEnabled"
        static let defaultZoom = "pw.settings.defaultZoom"
        static let forceDarkModeDefault = "pw.settings.forceDarkModeDefault"
        static let requestDesktopDefault = "pw.settings.requestDesktopDefault"
        static let siteZoomOverrides = "pw.settings.siteZoomOverrides"
        static let siteContentModeOverrides = "pw.settings.siteContentModeOverrides"
        static let siteForceDarkOverrides = "pw.settings.siteForceDarkOverrides"
        static let readerFont = "pw.settings.readerFont"
        static let readerTheme = "pw.settings.readerTheme"
        static let readerFontSize = "pw.settings.readerFontSize"
        static let languageCode = "pw.settings.languageCode"
        static let textScale = "pw.settings.textScale"
        static let highContrast = "pw.settings.highContrast"
        static let reducedMotion = "pw.settings.reducedMotion"
        static let quickDials = "pw.settings.quickDials"
        static let customWallpaperFilename = "pw.settings.customWallpaperFilename"
        static let wallpaperDimAmount = "pw.settings.wallpaperDimAmount"
        static let wallpaperBlurRadius = "pw.settings.wallpaperBlurRadius"
    }
}
