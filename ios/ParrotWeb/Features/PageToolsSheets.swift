import SwiftUI

struct CertificateInspectorSheet: View {
    let tab: BrowserTab?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let info = tab?.certificateInfo {
                    Section("Connection") {
                        LabeledContent("Host", value: info.host)
                        LabeledContent("Status", value: info.isSecure ? "Secure (Encrypted)" : "Not Secure")
                        LabeledContent("Protocol", value: info.protocolDescription)
                    }
                    Section("Certificate Details") {
                        LabeledContent("Subject", value: info.subjectSummary)
                        LabeledContent("Issuer", value: info.issuerSummary)
                        LabeledContent("Chain Length", value: "\(info.certificateCount)")
                    }
                } else {
                    ContentUnavailableView(
                        "No Active Page",
                        systemImage: "lock.shield",
                        description: Text("Navigate to a website to inspect its TLS certificate.")
                    )
                }
            }
            .navigationTitle("Site Security")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct ReaderOptionsSheet: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var settings: BrowserSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Reader Mode") {
                    Toggle("Enable Reader Mode", isOn: Binding(
                        get: { model.activeTab?.readerModeEnabled ?? false },
                        set: { enabled in
                            model.activeTab?.setReaderMode(
                                enabled,
                                theme: settings.readerTheme,
                                font: settings.readerFont,
                                fontSize: settings.readerFontSize
                            )
                        }
                    ))
                }

                Section("Appearance") {
                    Picker("Theme", selection: $settings.readerTheme) {
                        ForEach(ReaderTheme.allCases) { theme in
                            Text(theme.title).tag(theme)
                        }
                    }
                    .pickerStyle(.segmented)

                    Picker("Font", selection: $settings.readerFont) {
                        ForEach(ReaderFont.allCases) { font in
                            Text(font.title).tag(font)
                        }
                    }
                    .pickerStyle(.segmented)

                    VStack(alignment: .leading) {
                        Text("Font Size: \(Int(settings.readerFontSize)) pt")
                        Slider(value: $settings.readerFontSize, in: 14...30, step: 1)
                    }
                }
            }
            .onChange(of: settings.readerTheme) { _, _ in refreshIfEnabled() }
            .onChange(of: settings.readerFont) { _, _ in refreshIfEnabled() }
            .onChange(of: settings.readerFontSize) { _, _ in refreshIfEnabled() }
            .navigationTitle("Reader View")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func refreshIfEnabled() {
        guard let tab = model.activeTab, tab.readerModeEnabled else { return }
        tab.setReaderMode(true, theme: settings.readerTheme, font: settings.readerFont, fontSize: settings.readerFontSize)
    }
}

struct TranslateSheet: View {
    @ObservedObject var model: BrowserModel
    @Environment(\.dismiss) private var dismiss

    @State private var targetCode: String = "en"
    @State private var isTranslating: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                if model.activeMode == .parrotMax {
                    Section {
                        Label(
                            "Cloud translation is disabled in Parrot Mode to guarantee zero third-party data leakage.",
                            systemImage: "shield.lefthalf.filled"
                        )
                        .foregroundStyle(.secondary)
                    }
                } else {
                    Section("Target Language") {
                        Picker("Translate Page To", selection: $targetCode) {
                            ForEach(BrowserLanguage.all) { lang in
                                Text("\(lang.name) (\(lang.nativeName))").tag(lang.code)
                            }
                        }

                        Button {
                            guard let tab = model.activeTab else { return }
                            isTranslating = true
                            Task {
                                let ok = await tab.translatePage(targetLanguageCode: targetCode)
                                isTranslating = false
                                model.showToast(ok ? "Page translated" : "Translation unavailable")
                                if ok { dismiss() }
                            }
                        } label: {
                            HStack {
                                Label("Translate Page", systemImage: "character.bubble")
                                Spacer()
                                if isTranslating {
                                    ProgressView()
                                }
                            }
                        }
                        .disabled(isTranslating || model.activeTab?.url == nil)
                    }

                    if model.activeTab?.isTranslated == true {
                        Section {
                            Button("Restore Original Page", role: .destructive) {
                                model.activeTab?.restoreOriginalPage()
                                model.showToast("Restored original text")
                                dismiss()
                            }
                        }
                    }
                }
            }
            .navigationTitle("Translate Page")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                targetCode = model.settings.languageCode
            }
        }
    }
}

struct CommandPaletteSheet: View {
    @ObservedObject var model: BrowserModel
    @Environment(\.dismiss) private var dismiss

    @State private var query: String = ""

    private var matchingTabs: [BrowserTab] {
        model.tabs.filter { tab in
            query.isEmpty
                || tab.title.localizedCaseInsensitiveContains(query)
                || (tab.url?.absoluteString.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    private var matchingBookmarks: [BookmarkItem] {
        guard !query.isEmpty else { return Array(model.bookmarks.prefix(5)) }
        return model.bookmarks.filter {
            $0.title.localizedCaseInsensitiveContains(query) || $0.urlString.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if !query.isEmpty {
                    Section("Navigate") {
                        Button {
                            model.submitOmnibox(query)
                            dismiss()
                        } label: {
                            Label("Go to / Search \"\(query)\"", systemImage: "magnifyingglass")
                        }
                    }
                }

                Section("Open Tabs") {
                    ForEach(matchingTabs) { tab in
                        Button {
                            model.selectTab(tab)
                            dismiss()
                        } label: {
                            Label(tab.title, systemImage: tab.mode.sfSymbol)
                        }
                    }
                }

                if !matchingBookmarks.isEmpty {
                    Section("Bookmarks") {
                        ForEach(matchingBookmarks) { bm in
                            Button {
                                if let url = URL(string: bm.urlString) {
                                    model.activeTab?.load(url: url)
                                    dismiss()
                                }
                            } label: {
                                Label(bm.title, systemImage: "star")
                            }
                        }
                    }
                }

                Section("Quick Actions") {
                    Button {
                        _ = model.pasteAndGo()
                        dismiss()
                    } label: {
                        Label("Paste and Go", systemImage: "doc.on.clipboard")
                    }
                    Button {
                        model.activeSheet = .sendTab
                    } label: {
                        Label("Send Tab to Device", systemImage: "paperplane")
                    }
                    Button {
                        _ = model.createTab(mode: .parrotMax, url: nil, select: true)
                        dismiss()
                    } label: {
                        Label("New Parrot Mode Tab", systemImage: "shield.lefthalf.filled")
                    }
                    Button {
                        model.toggleSplitView()
                        dismiss()
                    } label: {
                        Label("Toggle Split View", systemImage: "rectangle.split.2x1")
                    }
                    Button {
                        model.activeSheet = .settings
                    } label: {
                        Label("Open Settings", systemImage: "gearshape")
                    }
                }
            }
            .searchable(text: $query, prompt: "Search tabs, bookmarks, or commands")
            .navigationTitle("Command Palette")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct PageToolsMenuSheet: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var settings: BrowserSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let tab = model.activeTab {
                    Section("Page Display") {
                        HStack {
                            Label("Page Zoom", systemImage: "textformat.size")
                            Spacer()
                            Button {
                                let next = max(0.5, tab.zoomLevel - 0.1)
                                tab.applyZoom(next)
                                settings.setZoom(next, forHost: tab.url?.host)
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.plain)

                            Text("\(Int(tab.zoomLevel * 100))%")
                                .font(.subheadline.monospacedDigit())
                                .frame(width: 48)

                            Button {
                                let next = min(2.5, tab.zoomLevel + 0.1)
                                tab.applyZoom(next)
                                settings.setZoom(next, forHost: tab.url?.host)
                            } label: {
                                Image(systemName: "plus.circle")
                            }
                            .buttonStyle(.plain)
                        }

                        Button {
                            let next: SiteContentMode = (tab.contentMode == .desktop) ? .mobile : .desktop
                            tab.applyContentMode(next)
                            settings.setContentMode(next, forHost: tab.url?.host)
                            dismiss()
                        } label: {
                            Label(
                                tab.contentMode == .desktop ? "Request Mobile Website" : "Request Desktop Website",
                                systemImage: tab.contentMode == .desktop ? "iphone" : "desktopcomputer"
                            )
                        }

                        Toggle(isOn: Binding(
                            get: { tab.forceDarkEnabled },
                            set: { enabled in
                                tab.setForceDark(enabled)
                                settings.setForceDark(enabled, forHost: tab.url?.host)
                            }
                        )) {
                            Label("Force Dark Mode", systemImage: "moon.stars")
                        }

                        Button {
                            model.activeSheet = .readerOptions
                        } label: {
                            Label("Reader Mode Options", systemImage: "doc.plaintext")
                        }

                        Button {
                            model.activeSheet = .translate
                        } label: {
                            Label("Translate Page", systemImage: "character.bubble")
                        }

                        Button {
                            model.isFindBarVisible = true
                            dismiss()
                        } label: {
                            Label("Find in Page", systemImage: "magnifyingglass")
                        }

                        Toggle(isOn: $model.isFullscreenChromeHidden) {
                            Label("Fullscreen Reading", systemImage: "arrow.up.left.and.arrow.down.right")
                        }
                    }

                    Section("Actions & Export") {
                        Button {
                            _ = model.pasteAndGo()
                            dismiss()
                        } label: {
                            Label("Paste and Go", systemImage: "doc.on.clipboard")
                        }

                        Button {
                            model.activeSheet = .sendTab
                        } label: {
                            Label("Send Tab to Device", systemImage: "paperplane")
                        }
                        Button {
                            model.toggleBookmarkForActiveTab()
                            dismiss()
                        } label: {
                            Label(
                                model.isBookmarked(tab.url) ? "Remove Bookmark" : "Add Bookmark",
                                systemImage: model.isBookmarked(tab.url) ? "star.fill" : "star"
                            )
                        }

                        Button {
                            model.addActiveTabToReadingList()
                            dismiss()
                        } label: {
                            Label("Add to Reading List", systemImage: "eyeglasses")
                        }

                        if let url = tab.url {
                            Button {
                                model.activeSheet = .qrGenerator(url: url.absoluteString, title: tab.title)
                            } label: {
                                Label("Create QR Code", systemImage: "qrcode")
                            }

                            Button {
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                    tab.printPage()
                                }
                            } label: {
                                Label("Print Page", systemImage: "printer")
                            }

                            Button {
                                Task {
                                    if let pdfURL = await tab.exportPDF() {
                                        dismiss()
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                            model.shareItems = [pdfURL]
                                        }
                                    }
                                }
                            } label: {
                                Label("Export as PDF", systemImage: "doc.richtext")
                            }

                            Button {
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                    model.shareItems = [url]
                                }
                            } label: {
                                Label("Share Link", systemImage: "square.and.arrow.up")
                            }
                        }

                        if let host = tab.url?.host, !host.isEmpty {
                            Toggle(isOn: Binding(
                                get: { !settings.isHostAllowlisted(host) },
                                set: { _ in settings.toggleAllowlist(host: host) }
                            )) {
                                Label("Tracker Shield on \(host)", systemImage: "shield.lefthalf.filled")
                            }
                        }
                    }
                }

                Section("Browser Tools") {
                    Button { model.activeSheet = .bookmarksHistory } label: {
                        Label("Bookmarks & History", systemImage: "book")
                    }
                    Button { model.activeSheet = .sidePanel } label: {
                        Label("Notes & Reading List", systemImage: "note.text")
                    }
                    Button { model.activeSheet = .downloads } label: {
                        Label("Downloads", systemImage: "arrow.down.circle")
                    }
                    Button { model.activeSheet = .passwordVault } label: {
                        Label("Password Vault", systemImage: "key.fill")
                    }
                    Button { model.activeSheet = .qrScanner } label: {
                        Label("Scan QR Code", systemImage: "qrcode.viewfinder")
                    }
                    Button { model.activeSheet = .commandPalette } label: {
                        Label("Command Palette", systemImage: "command")
                    }
                    Button { model.activeSheet = .settings } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
            }
            .navigationTitle("ParrotWeb Menu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
