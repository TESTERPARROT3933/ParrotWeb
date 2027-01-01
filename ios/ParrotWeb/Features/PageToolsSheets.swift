import SwiftUI
#if canImport(Translation)
import Translation
#endif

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
    @State private var searchQuery: String = ""
    @State private var isTranslating: Bool = false
    @State private var showNativeTranslation: Bool = false
    @State private var nativeTranslationText: String = ""

    private var filteredLanguages: [BrowserLanguage] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return BrowserLanguage.all }
        return BrowserLanguage.all.filter {
            $0.name.localizedCaseInsensitiveContains(q)
                || $0.nativeName.localizedCaseInsensitiveContains(q)
                || $0.code.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        NavigationStack {
            translateBody
                .navigationTitle(L10n.t("translate_page", lang: model.settings.effectiveLanguageCode))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(L10n.t("done", lang: model.settings.effectiveLanguageCode)) { dismiss() }
                    }
                }
                .onAppear {
                    let pref = model.settings.preferredTranslateTargetCode
                    targetCode = (pref == L10n.systemLanguageCode) ? model.settings.effectiveLanguageCode : pref
                }
        }
    }

    @ViewBuilder
    private var translateBody: some View {
        let listView = List {
            if let detected = model.activeTab?.detectedLanguageCode, !detected.isEmpty {
                Section("Detected Page Language") {
                    let info = BrowserLanguage.language(for: detected)
                    LabeledContent("Source", value: "\(info.name) (\(detected))")
                }
            }

            if let host = model.activeTab?.url?.host, !host.isEmpty {
                Section("Site Preference (\(host))") {
                    Picker("Rule", selection: Binding(
                        get: { model.settings.translationRule(forHost: host) },
                        set: { model.settings.setTranslationRule($0, forHost: host) }
                    )) {
                        ForEach(SiteTranslationRule.allCases) { rule in
                            Text(rule.title).tag(rule)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }

            Section("OS-Level On-Device Translation") {
                Button {
                    Task {
                        let snippet = await model.activeTab?.selectedOrExcerptTextForTranslation() ?? ""
                        if snippet.isEmpty {
                            model.showToast("No text found on page")
                        } else {
                            nativeTranslationText = snippet
                            showNativeTranslation = true
                        }
                    }
                } label: {
                    Label("Translate Selection / Snippet with iOS", systemImage: "translate")
                }
                .disabled(model.activeTab?.url == nil)
            }

            if model.activeMode == .parrotMax {
                Section("Full-Page Translation") {
                    Label(
                        "Cloud full-page translation is disabled in Parrot Mode. Use iOS On-Device Translation above.",
                        systemImage: "shield.lefthalf.filled"
                    )
                    .foregroundStyle(.secondary)
                }
            } else {
                Section("Full-Page Translation (\(BrowserLanguage.all.count) Languages)") {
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
                            Label(
                                "Translate Page to \(BrowserLanguage.language(for: targetCode).name)",
                                systemImage: "character.bubble"
                            )
                            Spacer()
                            if isTranslating { ProgressView() }
                        }
                    }
                    .disabled(isTranslating || model.activeTab?.url == nil)

                    if model.activeTab?.isTranslated == true {
                        Button(L10n.t("restore_original", lang: model.settings.effectiveLanguageCode), role: .destructive) {
                            model.activeTab?.restoreOriginalPage()
                            model.showToast("Restored original text")
                            dismiss()
                        }
                    }
                }

                Section("Choose Language") {
                    ForEach(filteredLanguages) { lang in
                        Button {
                            targetCode = lang.code
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(lang.name)
                                        .foregroundStyle(.primary)
                                    Text(lang.nativeName)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if targetCode.caseInsensitiveCompare(lang.code) == .orderedSame {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(model.settings.accentColor)
                                }
                            }
                        }
                    }
                }
            }
        }
        .searchable(text: $searchQuery, prompt: "Search \(BrowserLanguage.all.count) languages")

        #if canImport(Translation)
        if #available(iOS 17.4, *) {
            listView.translationPresentation(isPresented: $showNativeTranslation, text: nativeTranslationText)
        } else {
            listView
        }
        #else
        listView
        #endif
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
                        model.activeSheet = .sendTab()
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
                            model.activeSheet = .sendTab()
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
