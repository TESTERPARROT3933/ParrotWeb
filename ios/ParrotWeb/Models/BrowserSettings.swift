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
    @Published var selectedAppIconID: String {
        didSet { defaults.set(selectedAppIconID, forKey: Keys.selectedAppIconID) }
    }
    @Published var syncAppIconToHomeLogo: Bool {
        didSet { defaults.set(syncAppIconToHomeLogo, forKey: Keys.syncAppIconToHomeLogo) }
    }
    @Published var customAccentHex: String {
        didSet { defaults.set(customAccentHex, forKey: Keys.customAccentHex) }
    }
    @Published var toolbarDensity: ToolbarDensity {
        didSet { defaults.set(toolbarDensity.rawValue, forKey: Keys.toolbarDensity) }
    }
    @Published var glassIntensity: Double {
        didSet { defaults.set(glassIntensity, forKey: Keys.glassIntensity) }
    }
    @Published var autoCollapseToolbarOnScroll: Bool {
        didSet { defaults.set(autoCollapseToolbarOnScroll, forKey: Keys.autoCollapseToolbarOnScroll) }
    }
    @Published var pinnedToolbarActions: [ToolbarQuickAction] {
        didSet { saveCodable(pinnedToolbarActions, forKey: Keys.pinnedToolbarActions) }
    }
    @Published var showQuickDial: Bool {
        didSet { defaults.set(showQuickDial, forKey: Keys.showQuickDial) }
    }
    @Published var quickDialGridSize: QuickDialGridSize {
        didSet { defaults.set(quickDialGridSize.rawValue, forKey: Keys.quickDialGridSize) }
    }
    @Published var showNewTabLogo: Bool {
        didSet { defaults.set(showNewTabLogo, forKey: Keys.showNewTabLogo) }
    }
    @Published var showNewTabSearchBar: Bool {
        didSet { defaults.set(showNewTabSearchBar, forKey: Keys.showNewTabSearchBar) }
    }
    @Published var startupBehavior: StartupBehavior {
        didSet { defaults.set(startupBehavior.rawValue, forKey: Keys.startupBehavior) }
    }
    @Published var customHomepageURL: String {
        didSet { defaults.set(customHomepageURL, forKey: Keys.customHomepageURL) }
    }
    @Published var defaultBrowsingMode: BrowsingMode {
        didSet { defaults.set(defaultBrowsingMode.rawValue, forKey: Keys.defaultBrowsingMode) }
    }
    @Published var newTabPosition: NewTabPosition {
        didSet { defaults.set(newTabPosition.rawValue, forKey: Keys.newTabPosition) }
    }
    @Published var autoClearDataOnClose: Bool {
        didSet { defaults.set(autoClearDataOnClose, forKey: Keys.autoClearDataOnClose) }
    }
    @Published var blockPopups: Bool {
        didSet { defaults.set(blockPopups, forKey: Keys.blockPopups) }
    }
    @Published var stripTrackingParamsNormalMode: Bool {
        didSet { defaults.set(stripTrackingParamsNormalMode, forKey: Keys.stripTrackingParamsNormalMode) }
    }
    @Published var javascriptEnabled: Bool {
        didSet { defaults.set(javascriptEnabled, forKey: Keys.javascriptEnabled) }
    }
    @Published var siteJavaScriptOverrides: [String: Bool] {
        didSet { saveCodable(siteJavaScriptOverrides, forKey: Keys.siteJavaScriptOverrides) }
    }
    @Published var pullToRefreshEnabled: Bool {
        didSet { defaults.set(pullToRefreshEnabled, forKey: Keys.pullToRefreshEnabled) }
    }
    @Published var edgeSwipeNavigationEnabled: Bool {
        didSet { defaults.set(edgeSwipeNavigationEnabled, forKey: Keys.edgeSwipeNavigationEnabled) }
    }
    @Published var confirmBeforeCloseAllTabs: Bool {
        didSet { defaults.set(confirmBeforeCloseAllTabs, forKey: Keys.confirmBeforeCloseAllTabs) }
    }
    @Published var tapImageActionsEnabled: Bool {
        didSet { defaults.set(tapImageActionsEnabled, forKey: Keys.tapImageActionsEnabled) }
    }
    @Published var defaultLinkOpening: LinkOpenBehavior {
        didSet { defaults.set(defaultLinkOpening.rawValue, forKey: Keys.defaultLinkOpening) }
    }
    @Published var showDownloadConfirmation: Bool {
        didSet { defaults.set(showDownloadConfirmation, forKey: Keys.showDownloadConfirmation) }
    }
    @Published var downloadExportBehavior: DownloadExportBehavior {
        didSet { defaults.set(downloadExportBehavior.rawValue, forKey: Keys.downloadExportBehavior) }
    }
    @Published var siteTranslationRules: [String: SiteTranslationRule] {
        didSet { saveCodable(siteTranslationRules, forKey: Keys.siteTranslationRules) }
    }
    @Published var preferredTranslateTargetCode: String {
        didSet { defaults.set(preferredTranslateTargetCode, forKey: Keys.preferredTranslateTargetCode) }
    }
    @Published private(set) var cachedCustomWallpaper: UIImage?
    @Published private(set) var customWallpaperVersion: Int = 0

    var effectiveLanguageCode: String {
        L10n.resolveEffectiveLanguageCode(languageCode)
    }

    var isRTL: Bool {
        BrowserLanguage.isRTLCode(effectiveLanguageCode)
    }

    var layoutDirection: LayoutDirection {
        isRTL ? .rightToLeft : .leftToRight
    }

    var accentColor: Color {
        let cleaned = customAccentHex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.count >= 6 {
            return Color(hex: cleaned)
        }
        return accentPreset.color
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        self.themeMode = ThemeMode(rawValue: defaults.string(forKey: Keys.themeMode) ?? "") ?? .system
        self.accentPreset = AccentPreset(rawValue: defaults.string(forKey: Keys.accentPreset) ?? "") ?? .green
        self.wallpaperPreset = WallpaperPreset(rawValue: defaults.string(forKey: Keys.wallpaperPreset) ?? "") ?? .parrotNight
        self.tabBarStyle = TabBarStyle(rawValue: defaults.string(forKey: Keys.tabBarStyle) ?? "") ?? .horizontal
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
        self.languageCode = defaults.string(forKey: Keys.languageCode) ?? L10n.systemLanguageCode
        let storedTextScale = defaults.double(forKey: Keys.textScale)
        self.textScale = storedTextScale > 0 ? storedTextScale : 1.0
        self.highContrast = defaults.bool(forKey: Keys.highContrast)
        self.reducedMotion = defaults.bool(forKey: Keys.reducedMotion)
        self.quickDials = Self.loadCodable(from: defaults, key: Keys.quickDials) ?? QuickDialItem.defaults
        self.customWallpaperFilename = defaults.string(forKey: Keys.customWallpaperFilename)
        let storedDim = defaults.object(forKey: Keys.wallpaperDimAmount) as? Double
        self.wallpaperDimAmount = storedDim ?? 0.35
        self.wallpaperBlurRadius = defaults.double(forKey: Keys.wallpaperBlurRadius)

        self.selectedAppIconID = defaults.string(forKey: Keys.selectedAppIconID) ?? "default"
        self.syncAppIconToHomeLogo = defaults.object(forKey: Keys.syncAppIconToHomeLogo) as? Bool ?? true
        self.customAccentHex = defaults.string(forKey: Keys.customAccentHex) ?? ""
        self.toolbarDensity = ToolbarDensity(rawValue: defaults.string(forKey: Keys.toolbarDensity) ?? "") ?? .standard
        let storedGlass = defaults.object(forKey: Keys.glassIntensity) as? Double
        self.glassIntensity = storedGlass ?? 0.14
        self.autoCollapseToolbarOnScroll = defaults.object(forKey: Keys.autoCollapseToolbarOnScroll) as? Bool ?? true
        self.pinnedToolbarActions = Self.loadCodable(from: defaults, key: Keys.pinnedToolbarActions) ?? [.translate, .sendTab]
        self.showQuickDial = defaults.object(forKey: Keys.showQuickDial) as? Bool ?? true
        self.quickDialGridSize = QuickDialGridSize(rawValue: defaults.string(forKey: Keys.quickDialGridSize) ?? "") ?? .medium
        self.showNewTabLogo = defaults.object(forKey: Keys.showNewTabLogo) as? Bool ?? true
        self.showNewTabSearchBar = defaults.object(forKey: Keys.showNewTabSearchBar) as? Bool ?? true
        self.startupBehavior = StartupBehavior(rawValue: defaults.string(forKey: Keys.startupBehavior) ?? "") ?? .restoreSession
        self.customHomepageURL = defaults.string(forKey: Keys.customHomepageURL) ?? "https://duckduckgo.com"
        self.defaultBrowsingMode = BrowsingMode(rawValue: defaults.string(forKey: Keys.defaultBrowsingMode) ?? "") ?? .normal
        self.newTabPosition = NewTabPosition(rawValue: defaults.string(forKey: Keys.newTabPosition) ?? "") ?? .end
        self.autoClearDataOnClose = defaults.bool(forKey: Keys.autoClearDataOnClose)
        self.blockPopups = defaults.bool(forKey: Keys.blockPopups)
        self.stripTrackingParamsNormalMode = defaults.bool(forKey: Keys.stripTrackingParamsNormalMode)
        self.javascriptEnabled = defaults.object(forKey: Keys.javascriptEnabled) as? Bool ?? true
        self.siteJavaScriptOverrides = Self.loadCodable(from: defaults, key: Keys.siteJavaScriptOverrides) ?? [:]
        self.pullToRefreshEnabled = defaults.object(forKey: Keys.pullToRefreshEnabled) as? Bool ?? true
        self.edgeSwipeNavigationEnabled = defaults.object(forKey: Keys.edgeSwipeNavigationEnabled) as? Bool ?? true
        self.confirmBeforeCloseAllTabs = defaults.object(forKey: Keys.confirmBeforeCloseAllTabs) as? Bool ?? true
        self.tapImageActionsEnabled = defaults.object(forKey: Keys.tapImageActionsEnabled) as? Bool ?? true
        self.defaultLinkOpening = LinkOpenBehavior(rawValue: defaults.string(forKey: Keys.defaultLinkOpening) ?? "") ?? .currentTab
        self.showDownloadConfirmation = defaults.bool(forKey: Keys.showDownloadConfirmation)
        self.downloadExportBehavior = DownloadExportBehavior(rawValue: defaults.string(forKey: Keys.downloadExportBehavior) ?? "") ?? .saveToDownloads
        self.siteTranslationRules = Self.loadCodable(from: defaults, key: Keys.siteTranslationRules) ?? [:]
        self.preferredTranslateTargetCode = defaults.string(forKey: Keys.preferredTranslateTargetCode) ?? L10n.systemLanguageCode
        reloadCachedWallpaperAsync()
    }

    var customWallpaperURL: URL? {
        guard let name = customWallpaperFilename, !name.isEmpty else { return nil }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return appSupport.appendingPathComponent("ParrotWeb", isDirectory: true).appendingPathComponent(name)
    }

    private func reloadCachedWallpaperAsync() {
        guard let url = customWallpaperURL else {
            cachedCustomWallpaper = nil
            return
        }
        Task.detached(priority: .userInitiated) {
            let img = Self.downsampleImage(fromURL: url, maxPixelSize: 1600)
            await MainActor.run {
                self.cachedCustomWallpaper = img
            }
        }
    }

    func saveCustomWallpaperData(_ data: Data) {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = appSupport.appendingPathComponent("ParrotWeb", isDirectory: true)
        let filename = "custom-wallpaper.jpg"
        let dest = dir.appendingPathComponent(filename)

        Task.detached(priority: .userInitiated) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let downsampled = Self.downsampleImage(fromData: data, maxPixelSize: 1600)
            if let downsampled, let jpeg = downsampled.jpegData(compressionQuality: 0.82) {
                try? jpeg.write(to: dest, options: [.atomic])
            } else {
                try? data.write(to: dest, options: [.atomic])
            }
            let finalImage = downsampled ?? Self.downsampleImage(fromURL: dest, maxPixelSize: 1600)
            await MainActor.run {
                self.customWallpaperFilename = filename
                self.cachedCustomWallpaper = finalImage
                self.customWallpaperVersion += 1
            }
        }
    }

    func loadCustomWallpaperImage() -> UIImage? {
        cachedCustomWallpaper
    }

    func clearCustomWallpaper() {
        if let url = customWallpaperURL {
            try? FileManager.default.removeItem(at: url)
        }
        customWallpaperFilename = nil
        cachedCustomWallpaper = nil
        customWallpaperVersion += 1
    }

    nonisolated private static func downsampleImage(fromData data: Data, maxPixelSize: CGFloat) -> UIImage? {
        let options: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithData(data as CFData, options as CFDictionary) else {
            return nil
        }
        return makeThumbnail(from: source, maxPixelSize: maxPixelSize)
    }

    nonisolated private static func downsampleImage(fromURL url: URL, maxPixelSize: CGFloat) -> UIImage? {
        let options: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options as CFDictionary) else {
            return nil
        }
        return makeThumbnail(from: source, maxPixelSize: maxPixelSize)
    }

    nonisolated private static func makeThumbnail(from source: CGImageSource, maxPixelSize: CGFloat) -> UIImage? {
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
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

    func javascriptAllowed(forHost host: String?) -> Bool {
        if let host = host?.lowercased(), !host.isEmpty, let override = siteJavaScriptOverrides[host] {
            return override
        }
        return javascriptEnabled
    }

    func setJavaScript(_ enabled: Bool, forHost host: String?) {
        guard let host = host?.lowercased(), !host.isEmpty else {
            javascriptEnabled = enabled
            return
        }
        siteJavaScriptOverrides[host] = enabled
    }

    func translationRule(forHost host: String?) -> SiteTranslationRule {
        guard let host = host?.lowercased(), !host.isEmpty else { return .ask }
        return siteTranslationRules[host] ?? .ask
    }

    func setTranslationRule(_ rule: SiteTranslationRule, forHost host: String?) {
        guard let host = host?.lowercased(), !host.isEmpty else { return }
        if rule == .ask {
            siteTranslationRules.removeValue(forKey: host)
        } else {
            siteTranslationRules[host] = rule
        }
    }

    func togglePinnedAction(_ action: ToolbarQuickAction) {
        if let idx = pinnedToolbarActions.firstIndex(of: action) {
            pinnedToolbarActions.remove(at: idx)
        } else {
            pinnedToolbarActions.append(action)
        }
    }

    func exportSettingsJSON() -> Data? {
        let payload = SettingsBackupPayload(
            themeMode: themeMode,
            accentPreset: accentPreset,
            customAccentHex: customAccentHex,
            wallpaperPreset: wallpaperPreset,
            tabBarStyle: tabBarStyle,
            compactBarPosition: compactBarPosition,
            searchEngine: searchEngine,
            customSearchTemplate: customSearchTemplate,
            adBlockEnabled: adBlockEnabled,
            adBlockAllowlist: adBlockAllowlist,
            httpsOnlyEnabled: httpsOnlyEnabled,
            defaultZoom: defaultZoom,
            forceDarkModeDefault: forceDarkModeDefault,
            requestDesktopDefault: requestDesktopDefault,
            languageCode: languageCode,
            textScale: textScale,
            highContrast: highContrast,
            reducedMotion: reducedMotion,
            quickDials: quickDials,
            selectedAppIconID: selectedAppIconID,
            syncAppIconToHomeLogo: syncAppIconToHomeLogo,
            toolbarDensity: toolbarDensity,
            glassIntensity: glassIntensity,
            autoCollapseToolbarOnScroll: autoCollapseToolbarOnScroll,
            pinnedToolbarActions: pinnedToolbarActions,
            showQuickDial: showQuickDial,
            quickDialGridSize: quickDialGridSize,
            showNewTabLogo: showNewTabLogo,
            showNewTabSearchBar: showNewTabSearchBar,
            startupBehavior: startupBehavior,
            customHomepageURL: customHomepageURL,
            defaultBrowsingMode: defaultBrowsingMode,
            newTabPosition: newTabPosition,
            autoClearDataOnClose: autoClearDataOnClose,
            blockPopups: blockPopups,
            stripTrackingParamsNormalMode: stripTrackingParamsNormalMode,
            javascriptEnabled: javascriptEnabled,
            pullToRefreshEnabled: pullToRefreshEnabled,
            edgeSwipeNavigationEnabled: edgeSwipeNavigationEnabled,
            confirmBeforeCloseAllTabs: confirmBeforeCloseAllTabs,
            tapImageActionsEnabled: tapImageActionsEnabled,
            defaultLinkOpening: defaultLinkOpening,
            showDownloadConfirmation: showDownloadConfirmation,
            downloadExportBehavior: downloadExportBehavior,
            preferredTranslateTargetCode: preferredTranslateTargetCode
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? encoder.encode(payload)
    }

    @discardableResult
    func importSettingsJSON(_ data: Data) -> Bool {
        guard let payload = try? JSONDecoder().decode(SettingsBackupPayload.self, from: data) else {
            return false
        }
        themeMode = payload.themeMode
        accentPreset = payload.accentPreset
        customAccentHex = payload.customAccentHex
        wallpaperPreset = payload.wallpaperPreset
        tabBarStyle = payload.tabBarStyle
        compactBarPosition = payload.compactBarPosition
        searchEngine = payload.searchEngine
        customSearchTemplate = payload.customSearchTemplate
        adBlockEnabled = payload.adBlockEnabled
        adBlockAllowlist = payload.adBlockAllowlist
        httpsOnlyEnabled = payload.httpsOnlyEnabled
        defaultZoom = payload.defaultZoom
        forceDarkModeDefault = payload.forceDarkModeDefault
        requestDesktopDefault = payload.requestDesktopDefault
        languageCode = payload.languageCode
        textScale = payload.textScale
        highContrast = payload.highContrast
        reducedMotion = payload.reducedMotion
        quickDials = payload.quickDials
        selectedAppIconID = payload.selectedAppIconID
        syncAppIconToHomeLogo = payload.syncAppIconToHomeLogo
        toolbarDensity = payload.toolbarDensity
        glassIntensity = payload.glassIntensity
        autoCollapseToolbarOnScroll = payload.autoCollapseToolbarOnScroll
        pinnedToolbarActions = payload.pinnedToolbarActions
        showQuickDial = payload.showQuickDial
        quickDialGridSize = payload.quickDialGridSize
        showNewTabLogo = payload.showNewTabLogo
        showNewTabSearchBar = payload.showNewTabSearchBar
        startupBehavior = payload.startupBehavior
        customHomepageURL = payload.customHomepageURL
        defaultBrowsingMode = payload.defaultBrowsingMode
        newTabPosition = payload.newTabPosition
        autoClearDataOnClose = payload.autoClearDataOnClose
        blockPopups = payload.blockPopups
        stripTrackingParamsNormalMode = payload.stripTrackingParamsNormalMode
        javascriptEnabled = payload.javascriptEnabled
        pullToRefreshEnabled = payload.pullToRefreshEnabled
        edgeSwipeNavigationEnabled = payload.edgeSwipeNavigationEnabled
        confirmBeforeCloseAllTabs = payload.confirmBeforeCloseAllTabs
        tapImageActionsEnabled = payload.tapImageActionsEnabled
        defaultLinkOpening = payload.defaultLinkOpening
        showDownloadConfirmation = payload.showDownloadConfirmation
        downloadExportBehavior = payload.downloadExportBehavior
        preferredTranslateTargetCode = payload.preferredTranslateTargetCode
        return true
    }

    func resetToDefaults() {
        themeMode = .system
        accentPreset = .green
        customAccentHex = ""
        wallpaperPreset = .parrotNight
        clearCustomWallpaper()
        wallpaperDimAmount = 0.35
        wallpaperBlurRadius = 0
        tabBarStyle = .horizontal
        compactBarPosition = .bottom
        searchEngine = .duckduckgo
        customSearchTemplate = ""
        adBlockEnabled = true
        adBlockAllowlist = []
        httpsOnlyEnabled = false
        defaultZoom = 1.0
        forceDarkModeDefault = false
        requestDesktopDefault = false
        siteZoomOverrides = [:]
        siteContentModeOverrides = [:]
        siteForceDarkOverrides = [:]
        readerFont = .sans
        readerTheme = .dark
        readerFontSize = 18
        languageCode = L10n.systemLanguageCode
        textScale = 1.0
        highContrast = false
        reducedMotion = false
        quickDials = QuickDialItem.defaults
        selectedAppIconID = "default"
        syncAppIconToHomeLogo = true
        toolbarDensity = .standard
        glassIntensity = 0.14
        autoCollapseToolbarOnScroll = true
        pinnedToolbarActions = [.translate, .sendTab]
        showQuickDial = true
        quickDialGridSize = .medium
        showNewTabLogo = true
        showNewTabSearchBar = true
        startupBehavior = .restoreSession
        customHomepageURL = "https://duckduckgo.com"
        defaultBrowsingMode = .normal
        newTabPosition = .end
        autoClearDataOnClose = false
        blockPopups = false
        stripTrackingParamsNormalMode = false
        javascriptEnabled = true
        siteJavaScriptOverrides = [:]
        pullToRefreshEnabled = true
        edgeSwipeNavigationEnabled = true
        confirmBeforeCloseAllTabs = true
        tapImageActionsEnabled = true
        defaultLinkOpening = .currentTab
        showDownloadConfirmation = false
        downloadExportBehavior = .saveToDownloads
        siteTranslationRules = [:]
        preferredTranslateTargetCode = L10n.systemLanguageCode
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
        static let selectedAppIconID = "pw.settings.selectedAppIconID"
        static let syncAppIconToHomeLogo = "pw.settings.syncAppIconToHomeLogo"
        static let customAccentHex = "pw.settings.customAccentHex"
        static let toolbarDensity = "pw.settings.toolbarDensity"
        static let glassIntensity = "pw.settings.glassIntensity"
        static let autoCollapseToolbarOnScroll = "pw.settings.autoCollapseToolbarOnScroll"
        static let pinnedToolbarActions = "pw.settings.pinnedToolbarActions"
        static let showQuickDial = "pw.settings.showQuickDial"
        static let quickDialGridSize = "pw.settings.quickDialGridSize"
        static let showNewTabLogo = "pw.settings.showNewTabLogo"
        static let showNewTabSearchBar = "pw.settings.showNewTabSearchBar"
        static let startupBehavior = "pw.settings.startupBehavior"
        static let customHomepageURL = "pw.settings.customHomepageURL"
        static let defaultBrowsingMode = "pw.settings.defaultBrowsingMode"
        static let newTabPosition = "pw.settings.newTabPosition"
        static let autoClearDataOnClose = "pw.settings.autoClearDataOnClose"
        static let blockPopups = "pw.settings.blockPopups"
        static let stripTrackingParamsNormalMode = "pw.settings.stripTrackingParamsNormalMode"
        static let javascriptEnabled = "pw.settings.javascriptEnabled"
        static let siteJavaScriptOverrides = "pw.settings.siteJavaScriptOverrides"
        static let pullToRefreshEnabled = "pw.settings.pullToRefreshEnabled"
        static let edgeSwipeNavigationEnabled = "pw.settings.edgeSwipeNavigationEnabled"
        static let confirmBeforeCloseAllTabs = "pw.settings.confirmBeforeCloseAllTabs"
        static let tapImageActionsEnabled = "pw.settings.tapImageActionsEnabled"
        static let defaultLinkOpening = "pw.settings.defaultLinkOpening"
        static let showDownloadConfirmation = "pw.settings.showDownloadConfirmation"
        static let downloadExportBehavior = "pw.settings.downloadExportBehavior"
        static let siteTranslationRules = "pw.settings.siteTranslationRules"
        static let preferredTranslateTargetCode = "pw.settings.preferredTranslateTargetCode"
    }
}

struct SettingsBackupPayload: Codable {
    var themeMode: ThemeMode
    var accentPreset: AccentPreset
    var customAccentHex: String
    var wallpaperPreset: WallpaperPreset
    var tabBarStyle: TabBarStyle
    var compactBarPosition: CompactBarPosition
    var searchEngine: SearchEngine
    var customSearchTemplate: String
    var adBlockEnabled: Bool
    var adBlockAllowlist: [String]
    var httpsOnlyEnabled: Bool
    var defaultZoom: Double
    var forceDarkModeDefault: Bool
    var requestDesktopDefault: Bool
    var languageCode: String
    var textScale: Double
    var highContrast: Bool
    var reducedMotion: Bool
    var quickDials: [QuickDialItem]
    var selectedAppIconID: String
    var syncAppIconToHomeLogo: Bool
    var toolbarDensity: ToolbarDensity
    var glassIntensity: Double
    var autoCollapseToolbarOnScroll: Bool
    var pinnedToolbarActions: [ToolbarQuickAction]
    var showQuickDial: Bool
    var quickDialGridSize: QuickDialGridSize
    var showNewTabLogo: Bool
    var showNewTabSearchBar: Bool
    var startupBehavior: StartupBehavior
    var customHomepageURL: String
    var defaultBrowsingMode: BrowsingMode
    var newTabPosition: NewTabPosition
    var autoClearDataOnClose: Bool
    var blockPopups: Bool
    var stripTrackingParamsNormalMode: Bool
    var javascriptEnabled: Bool
    var pullToRefreshEnabled: Bool
    var edgeSwipeNavigationEnabled: Bool
    var confirmBeforeCloseAllTabs: Bool
    var tapImageActionsEnabled: Bool
    var defaultLinkOpening: LinkOpenBehavior
    var showDownloadConfirmation: Bool
    var downloadExportBehavior: DownloadExportBehavior
    var preferredTranslateTargetCode: String
}
