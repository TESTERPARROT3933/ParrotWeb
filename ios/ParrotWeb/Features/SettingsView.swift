import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SettingsView: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var settings: BrowserSettings
    @Environment(\.dismiss) private var dismiss

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showClearDataSheet: Bool = false
    @State private var clearCache: Bool = true
    @State private var clearCookies: Bool = true
    @State private var clearHistory: Bool = false
    @State private var clearSiteData: Bool = true
    @State private var confirmResetDefaults: Bool = false
    @State private var showImportPicker: Bool = false
    @State private var newAllowlistHost: String = ""

    private var lang: String { settings.effectiveLanguageCode }

    var body: some View {
        NavigationStack {
            Form {
                accountSection
                appIconAndDefaultBrowserSection
                pcSyncSection
                generalStartupSection
                searchSection
                appearanceSection
                toolbarSection
                newTabSection
                privacySection
                browsingGesturesSection
                siteDisplaySection
                downloadsSection
                languageSection
                accessibilitySection
                backupResetSection
            }
            .navigationTitle(L10n.t("settings", lang: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.t("done", lang: lang)) { dismiss() }
                }
            }
            .sheet(isPresented: $showClearDataSheet) {
                clearDataSheet
            }
            .confirmationDialog(
                "Reset all ParrotWeb settings to default values?",
                isPresented: $confirmResetDefaults,
                titleVisibility: .visible
            ) {
                Button("Reset to Defaults", role: .destructive) {
                    settings.resetToDefaults()
                    model.showToast("Settings reset to defaults")
                }
                Button("Cancel", role: .cancel) {}
            }
            .fileImporter(
                isPresented: $showImportPicker,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let fileURL = urls.first {
                    let granted = fileURL.startAccessingSecurityScopedResource()
                    defer { if granted { fileURL.stopAccessingSecurityScopedResource() } }
                    if let data = try? Data(contentsOf: fileURL), settings.importSettingsJSON(data) {
                        model.showToast("Settings imported")
                    } else {
                        model.showToast("Invalid settings JSON")
                    }
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self) {
                        settings.saveCustomWallpaperData(data)
                        model.showToast("Custom wallpaper applied")
                    }
                }
            }
        }
    }

    private var accountSection: some View {
        let active = model.accountStore.activeAccount
        return Section("ParrotWeb Account") {
            NavigationLink {
                AccountSheet(model: model, store: model.accountStore, sendTabService: model.sendTabService)
            } label: {
                HStack(spacing: 12) {
                    AccountAvatarView(account: active, size: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(active.name)
                            .font(.subheadline.weight(.semibold))
                        Text(active.syncedFromPC == true ? "\(active.displaySubtitle) • PC Account" : active.displaySubtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var appIconAndDefaultBrowserSection: some View {
        Section(L10n.t("default_browser", lang: lang)) {
            NavigationLink {
                AppIconPickerView(model: model, settings: settings)
            } label: {
                let currentIcon = AppIconOption.option(forID: settings.selectedAppIconID)
                HStack(spacing: 12) {
                    Image(currentIcon.previewAssetName)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 36, height: 36)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("app_icon", lang: lang))
                        Text("\(currentIcon.title) (\(AppIconOption.all.count) styles)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Label(L10n.t("set_default_browser", lang: lang), systemImage: "safari")
            }

            Text(L10n.t("default_browser_desc", lang: lang))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @State private var sendTabDeviceNameInput: String = ""

    private var pcSyncSection: some View {
        Section("ParrotWeb PC Sync & Send Tab") {
            HStack(spacing: 10) {
                Image(systemName: model.sendTabService.devicePlatform == "iPadOS" ? "ipad" : "iphone")
                    .foregroundStyle(.tint)
                TextField("Device display name", text: $sendTabDeviceNameInput)
                    .submitLabel(.done)
                    .onSubmit {
                        model.sendTabService.updateDeviceName(sendTabDeviceNameInput)
                        sendTabDeviceNameInput = model.sendTabService.deviceName
                        model.showToast("Device name saved")
                    }
                Button("Save") {
                    model.sendTabService.updateDeviceName(sendTabDeviceNameInput)
                    sendTabDeviceNameInput = model.sendTabService.deviceName
                    model.showToast("Device name saved")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(sendTabDeviceNameInput.trimmingCharacters(in: .whitespacesAndNewlines) == model.sendTabService.deviceName)
            }
            .onAppear {
                if sendTabDeviceNameInput.isEmpty {
                    sendTabDeviceNameInput = model.sendTabService.deviceName
                }
            }

            NavigationLink {
                SyncFromPCSheet(model: model, service: model.sendTabService)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Label(L10n.t("sync_from_pc", lang: lang), systemImage: "laptopcomputer.and.ipad")
                    Text(L10n.t("sync_from_pc_desc", lang: lang))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var generalStartupSection: some View {
        Section(L10n.t("general_startup", lang: lang)) {
            Picker("On Startup", selection: $settings.startupBehavior) {
                ForEach(StartupBehavior.allCases) { item in
                    Text(item.title).tag(item)
                }
            }

            if settings.startupBehavior == .openHomepage {
                TextField("https://duckduckgo.com", text: $settings.customHomepageURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.default)
                    .environment(\.layoutDirection, .leftToRight)
            }

            Picker("Default Mode", selection: $settings.defaultBrowsingMode) {
                ForEach(BrowsingMode.allCases) { mode in
                    Label(mode.title, systemImage: mode.sfSymbol).tag(mode)
                }
            }

            Picker("New Tab Position", selection: $settings.newTabPosition) {
                ForEach(NewTabPosition.allCases) { pos in
                    Text(pos.title).tag(pos)
                }
            }
        }
    }

    private var searchSection: some View {
        Section("Search Engine") {
            Picker("Default Engine", selection: $settings.searchEngine) {
                ForEach(SearchEngine.allCases) { engine in
                    Label(engine.title, systemImage: engine.sfSymbol).tag(engine)
                }
            }

            if settings.searchEngine == .custom {
                TextField("https://example.com/search?q={query}", text: $settings.customSearchTemplate)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .environment(\.layoutDirection, .leftToRight)
            }
        }
    }

    private var appearanceSection: some View {
        Section(L10n.t("appearance_layout", lang: lang)) {
            Picker("Theme", selection: $settings.themeMode) {
                ForEach(ThemeMode.allCases) { theme in
                    Text(theme.title).tag(theme)
                }
            }
            .pickerStyle(.segmented)

            Picker("Accent Preset", selection: Binding(
                get: { settings.accentPreset },
                set: { nextPreset in
                    settings.accentPreset = nextPreset
                    settings.customAccentHex = ""
                }
            )) {
                ForEach(AccentPreset.allCases) { preset in
                    HStack {
                        Circle()
                            .fill(preset.color)
                            .frame(width: 12, height: 12)
                        Text(preset.title)
                    }
                    .tag(preset)
                }
            }

            ColorPicker(
                "Custom Accent Color",
                selection: Binding(
                    get: { settings.accentColor },
                    set: { newColor in
                        settings.customAccentHex = newColor.toHexString()
                    }
                ),
                supportsOpacity: false
            )

            if !settings.customAccentHex.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button("Reset to Preset Accent Color") {
                    settings.customAccentHex = ""
                }
                .font(.caption)
            }

            Picker("New Tab Wallpaper", selection: $settings.wallpaperPreset) {
                ForEach(WallpaperPreset.allCases) { wp in
                    Text(wp.title).tag(wp)
                }
            }

            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                Label(
                    settings.customWallpaperFilename == nil ? "Choose Custom Photo Wallpaper" : "Change Custom Photo Wallpaper",
                    systemImage: "photo.on.rectangle"
                )
            }

            if settings.customWallpaperFilename != nil {
                VStack(alignment: .leading) {
                    Text("Wallpaper Dim: \(Int(settings.wallpaperDimAmount * 100))%")
                    Slider(value: $settings.wallpaperDimAmount, in: 0.0...0.75, step: 0.05)
                }
                VStack(alignment: .leading) {
                    Text("Wallpaper Blur: \(Int(settings.wallpaperBlurRadius))")
                    Slider(value: $settings.wallpaperBlurRadius, in: 0.0...20.0, step: 1.0)
                }
                Button("Remove Custom Photo Wallpaper", role: .destructive) {
                    settings.clearCustomWallpaper()
                }
            }

            Picker("iPad Tab Layout", selection: $settings.tabBarStyle) {
                ForEach(TabBarStyle.allCases) { style in
                    Text(style.title).tag(style)
                }
            }

            Picker("iPhone Address Bar", selection: $settings.compactBarPosition) {
                ForEach(CompactBarPosition.allCases) { pos in
                    Text(pos.title).tag(pos)
                }
            }
        }
    }

    private var toolbarSection: some View {
        Section(L10n.t("toolbar_customization", lang: lang)) {
            Picker("Toolbar Density", selection: $settings.toolbarDensity) {
                ForEach(ToolbarDensity.allCases) { density in
                    Text(density.title).tag(density)
                }
            }
            .pickerStyle(.segmented)

            VStack(alignment: .leading) {
                Text("Liquid Glass Tint: \(Int(settings.glassIntensity * 100))%")
                Slider(value: $settings.glassIntensity, in: 0.0...0.40, step: 0.02)
            }

            Toggle("Auto-Collapse Toolbar on Scroll", isOn: $settings.autoCollapseToolbarOnScroll)

            DisclosureGroup("Pinned Toolbar Actions (\(settings.pinnedToolbarActions.count))") {
                ForEach(ToolbarQuickAction.allCases) { action in
                    Toggle(isOn: Binding(
                        get: { settings.pinnedToolbarActions.contains(action) },
                        set: { _ in settings.togglePinnedAction(action) }
                    )) {
                        Label(action.title, systemImage: action.sfSymbol)
                    }
                }
            }
        }
    }

    private var newTabSection: some View {
        Section(L10n.t("new_tab_page", lang: lang)) {
            Toggle("Show Quick Dial", isOn: $settings.showQuickDial)
            if settings.showQuickDial {
                Picker("Quick Dial Grid Size", selection: $settings.quickDialGridSize) {
                    ForEach(QuickDialGridSize.allCases) { size in
                        Text(size.title).tag(size)
                    }
                }
                .pickerStyle(.segmented)
            }
            Toggle("Show ParrotWeb Logo", isOn: $settings.showNewTabLogo)
            Toggle("Show Search Bar", isOn: $settings.showNewTabSearchBar)
            Button("Restore Default Quick Dials") {
                settings.resetQuickDials()
                model.showToast("Quick Dials restored")
            }
        }
    }

    private var privacySection: some View {
        Section(L10n.t("privacy_security", lang: lang)) {
            Toggle("Ad & Tracker Blocker", isOn: $settings.adBlockEnabled)
            Toggle("HTTPS-Only Mode", isOn: $settings.httpsOnlyEnabled)
            Toggle("Strip Tracking Parameters in Normal Mode", isOn: $settings.stripTrackingParamsNormalMode)
            Toggle("Block Pop-ups (OAuth Logins Always Allowed)", isOn: $settings.blockPopups)
            Toggle("JavaScript Enabled", isOn: $settings.javascriptEnabled)
            Toggle("Auto-Clear Data on App Close", isOn: $settings.autoClearDataOnClose)

            DisclosureGroup("Ad-Blocker Allowlist (\(settings.adBlockAllowlist.count))") {
                HStack {
                    TextField("example.com", text: $newAllowlistHost)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .environment(\.layoutDirection, .leftToRight)
                    Button("Add") {
                        let cleaned = newAllowlistHost.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                        if !cleaned.isEmpty && !settings.isHostAllowlisted(cleaned) {
                            settings.toggleAllowlist(host: cleaned)
                        }
                        newAllowlistHost = ""
                    }
                }
                ForEach(settings.adBlockAllowlist, id: \.self) { host in
                    HStack {
                        Text(host)
                        Spacer()
                        Button("Remove", role: .destructive) {
                            settings.toggleAllowlist(host: host)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }

            Button("Clear Browsing Data...", role: .destructive) {
                showClearDataSheet = true
            }
        }
    }

    private var browsingGesturesSection: some View {
        Section(L10n.t("browsing_gestures", lang: lang)) {
            Toggle("Pull-to-Refresh", isOn: $settings.pullToRefreshEnabled)
            Toggle("Edge-Swipe Back / Forward", isOn: $settings.edgeSwipeNavigationEnabled)
            Toggle("Confirm Before Closing All Tabs", isOn: $settings.confirmBeforeCloseAllTabs)
            Toggle("Tap Image Actions", isOn: $settings.tapImageActionsEnabled)
            Picker("Default Link Opening", selection: $settings.defaultLinkOpening) {
                ForEach(LinkOpenBehavior.allCases) { opt in
                    Text(opt.title).tag(opt)
                }
            }
        }
    }

    private var siteDisplaySection: some View {
        Section(L10n.t("site_display", lang: lang)) {
            VStack(alignment: .leading) {
                Text("Default Page Zoom: \(Int(settings.defaultZoom * 100))%")
                Slider(value: $settings.defaultZoom, in: 0.75...1.75, step: 0.05)
            }
            Toggle("Force Dark Mode on Websites", isOn: $settings.forceDarkModeDefault)
            Toggle("Request Desktop Websites by Default", isOn: $settings.requestDesktopDefault)
        }
    }

    private var downloadsSection: some View {
        Section(L10n.t("downloads_files", lang: lang)) {
            Toggle("Show Download Confirmation", isOn: $settings.showDownloadConfirmation)
            Picker("Default Export Behavior", selection: $settings.downloadExportBehavior) {
                ForEach(DownloadExportBehavior.allCases) { opt in
                    Text(opt.title).tag(opt)
                }
            }
            Button("Clear Download History", role: .destructive) {
                model.downloadManager.clearCompleted()
                model.showToast("Download history cleared")
            }
        }
    }

    private var languageSection: some View {
        Section(L10n.t("language_translation", lang: lang)) {
            Picker("App UI Language", selection: $settings.languageCode) {
                Text(L10n.t("system_language", lang: lang)).tag(L10n.systemLanguageCode)
                ForEach(BrowserLanguage.all) { item in
                    Text("\(item.name) (\(item.nativeName))").tag(item.code)
                }
            }

            Picker("Default Page Translate Target", selection: $settings.preferredTranslateTargetCode) {
                Text(L10n.t("system_language", lang: lang)).tag(L10n.systemLanguageCode)
                ForEach(BrowserLanguage.all) { item in
                    Text("\(item.name) (\(item.nativeName))").tag(item.code)
                }
            }

            LabeledContent("Layout Direction", value: settings.isRTL ? "Right-to-Left (RTL)" : "Left-to-Right (LTR)")
        }
    }

    private var accessibilitySection: some View {
        Section(L10n.t("accessibility", lang: lang)) {
            VStack(alignment: .leading) {
                Text("UI Text Scale: \(Int(settings.textScale * 100))%")
                Slider(value: $settings.textScale, in: 0.85...1.35, step: 0.05)
            }
            Toggle("High Contrast Chrome", isOn: $settings.highContrast)
            Toggle("Reduce Motion", isOn: $settings.reducedMotion)
        }
    }

    private var backupResetSection: some View {
        Section(L10n.t("backup_reset", lang: lang)) {
            Button {
                exportSettingsBackup()
            } label: {
                Label(L10n.t("export_settings", lang: lang), systemImage: "square.and.arrow.up")
            }

            Button {
                showImportPicker = true
            } label: {
                Label(L10n.t("import_settings", lang: lang), systemImage: "square.and.arrow.down")
            }

            Button(L10n.t("reset_defaults", lang: lang), role: .destructive) {
                confirmResetDefaults = true
            }
        }
    }

    private var clearDataSheet: some View {
        NavigationStack {
            Form {
                Section("Select Data to Clear") {
                    Toggle("Cache", isOn: $clearCache)
                    Toggle("Cookies", isOn: $clearCookies)
                    Toggle("Browsing History", isOn: $clearHistory)
                    Toggle("Site Storage (LocalStorage / IndexedDB)", isOn: $clearSiteData)
                }
                Section {
                    Button("Clear Selected Data", role: .destructive) {
                        showClearDataSheet = false
                        Task {
                            await model.clearSpecificWebsiteData(
                                cache: clearCache,
                                cookies: clearCookies,
                                history: clearHistory,
                                siteData: clearSiteData
                            )
                        }
                    }
                    .disabled(!clearCache && !clearCookies && !clearHistory && !clearSiteData)
                }
            }
            .navigationTitle("Clear Browsing Data")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel") { showClearDataSheet = false }
                }
            }
        }
    }

    private func exportSettingsBackup() {
        guard let data = settings.exportSettingsJSON() else { return }
        let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent("ParrotWeb-Settings.json")
        do {
            try data.write(to: fileURL, options: [.atomic])
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                model.shareItems = [fileURL]
            }
        } catch {
            model.showToast("Export failed")
        }
    }
}
