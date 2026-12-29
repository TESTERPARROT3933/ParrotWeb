import PhotosUI
import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var settings: BrowserSettings
    @Environment(\.dismiss) private var dismiss

    @State private var confirmClearData: Bool = false
    @State private var selectedPhotoItem: PhotosPickerItem?

    var body: some View {
        NavigationStack {
            Form {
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

                Section("Appearance & Layout") {
                    Picker("Theme", selection: $settings.themeMode) {
                        ForEach(ThemeMode.allCases) { theme in
                            Text(theme.title).tag(theme)
                        }
                    }
                    .pickerStyle(.segmented)

                    Picker("Accent Color", selection: $settings.accentPreset) {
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

                Section("Privacy & Security") {
                    Toggle("Ad & Tracker Blocker", isOn: $settings.adBlockEnabled)
                    Toggle("HTTPS-Only Mode", isOn: $settings.httpsOnlyEnabled)

                    if !settings.adBlockAllowlist.isEmpty {
                        DisclosureGroup("Allowlisted Sites (\(settings.adBlockAllowlist.count))") {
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
                    }

                    Button("Clear Cache, Cookies & Site Data", role: .destructive) {
                        confirmClearData = true
                    }
                }

                Section("Site & Display") {
                    VStack(alignment: .leading) {
                        Text("Default Page Zoom: \(Int(settings.defaultZoom * 100))%")
                        Slider(value: $settings.defaultZoom, in: 0.75...1.75, step: 0.05)
                    }
                    Toggle("Force Dark Mode on Websites", isOn: $settings.forceDarkModeDefault)
                    Toggle("Request Desktop Websites by Default", isOn: $settings.requestDesktopDefault)
                }

                Section("Language & Direction") {
                    Picker("App Language", selection: $settings.languageCode) {
                        ForEach(BrowserLanguage.all) { lang in
                            Text("\(lang.name) (\(lang.nativeName))").tag(lang.code)
                        }
                    }
                    LabeledContent("Layout Direction", value: settings.isRTL ? "Right-to-Left (RTL)" : "Left-to-Right (LTR)")
                }

                Section("Accessibility") {
                    VStack(alignment: .leading) {
                        Text("UI Text Scale: \(Int(settings.textScale * 100))%")
                        Slider(value: $settings.textScale, in: 0.85...1.35, step: 0.05)
                    }
                    Toggle("High Contrast Chrome", isOn: $settings.highContrast)
                    Toggle("Reduce Motion", isOn: $settings.reducedMotion)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog(
                "Clear all website caches, cookies, and browsing history?",
                isPresented: $confirmClearData,
                titleVisibility: .visible
            ) {
                Button("Clear Cookies & Cache Only", role: .destructive) {
                    Task { await model.clearWebsiteData(includeHistory: false) }
                }
                Button("Clear Everything Including History", role: .destructive) {
                    Task { await model.clearWebsiteData(includeHistory: true) }
                }
                Button("Cancel", role: .cancel) {}
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self) {
                        await settings.setCustomWallpaperAsync(from: data)
                        model.showToast("Custom wallpaper applied")
                    }
                    selectedPhotoItem = nil
                }
            }
        }
    }
}
