import SwiftUI

struct NewTabHomeView: View {
    @ObservedObject var tab: BrowserTab
    @ObservedObject var model: BrowserModel
    @ObservedObject var settings: BrowserSettings
    var topInset: CGFloat = 0
    var bottomInset: CGFloat = 0

    @State private var searchText: String = ""
    @State private var showingAddShortcut: Bool = false
    @State private var editingShortcut: QuickDialItem?
    @State private var newShortcutTitle: String = ""
    @State private var newShortcutURL: String = ""

    var body: some View {
        let modeTint = ThemePalette.modeTint(for: tab.mode, accent: settings.accentColor)
        let lang = settings.effectiveLanguageCode

        ZStack {
            wallpaperBackground

            ScrollView {
                VStack(spacing: 24) {
                    if settings.showNewTabLogo || tab.mode != .normal {
                        VStack(spacing: 10) {
                            if tab.mode == .normal {
                                let logoAsset = settings.syncAppIconToHomeLogo
                                    ? AppIconOption.option(forID: settings.selectedAppIconID).previewAssetName
                                    : "ParrotLogo"
                                Image(logoAsset)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 68, height: 68)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
                            } else {
                                Image(systemName: tab.mode.sfSymbol)
                                    .font(.system(size: 44, weight: .light))
                                    .foregroundStyle(modeTint)
                            }

                            Text(tab.mode == .normal ? "ParrotWeb" : tab.mode.title)
                                .font(.title.weight(.bold))
                                .foregroundStyle(.white)

                            if tab.mode != .normal {
                                Text(tab.mode.subtitle)
                                    .font(.subheadline)
                                    .foregroundStyle(.white.opacity(0.78))
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 24)
                            }
                        }
                        .padding(.top, 38)
                    } else {
                        Spacer().frame(height: 24)
                    }

                    if settings.showNewTabSearchBar {
                        // Search / URL bar with Paste & Go and QR Scanner
                        HStack(spacing: 10) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(.white.opacity(0.75))

                            TextField(L10n.t("search_or_url", lang: lang), text: $searchText)
                                .foregroundStyle(.white)
                                .tint(modeTint)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.default)
                                .submitLabel(.go)
                                .environment(\.layoutDirection, .leftToRight)
                                .onSubmit { openQuery(searchText) }

                            Button {
                                _ = model.pasteAndGo()
                            } label: {
                                Image(systemName: "doc.on.clipboard")
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                            .buttonStyle(.plain)

                            Button {
                                model.activeSheet = .qrScanner
                            } label: {
                                Image(systemName: "qrcode.viewfinder")
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 13)
                        .liquidGlassCapsule(tint: modeTint, tintOpacity: settings.glassIntensity)
                        .frame(maxWidth: 540)
                        .padding(.horizontal, 20)
                    }

                    if settings.showQuickDial {
                        // Quick Dial grid with real favicons + add/edit/reorder/delete
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text(L10n.t("quick_dial", lang: lang))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white.opacity(0.9))
                                Spacer()
                                Button {
                                    editingShortcut = nil
                                    newShortcutTitle = ""
                                    newShortcutURL = ""
                                    showingAddShortcut = true
                                } label: {
                                    Label(L10n.t("add", lang: lang), systemImage: "plus")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(modeTint)
                                }
                                .buttonStyle(.plain)
                            }

                            let gridSize = settings.quickDialGridSize
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: gridSize.minItemWidth), spacing: 12)], spacing: 12) {
                                ForEach(Array(settings.quickDials.enumerated()), id: \.element.id) { index, item in
                                    Button {
                                        openQuery(item.urlString)
                                    } label: {
                                        VStack(spacing: 8) {
                                            ZStack {
                                                RoundedRectangle(cornerRadius: 12)
                                                    .fill(Color.white.opacity(0.14))
                                                    .frame(width: gridSize.iconBoxSize, height: gridSize.iconBoxSize)
                                                FaviconView(
                                                    url: URL(string: item.urlString),
                                                    fallbackSymbol: item.sfSymbol,
                                                    size: gridSize.iconBoxSize * 0.55,
                                                    allowThirdPartyFallback: tab.mode != .parrotMax
                                                )
                                            }
                                            Text(item.title)
                                                .font(.caption.weight(.medium))
                                                .foregroundStyle(.white)
                                                .lineLimit(1)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 11)
                                        .liquidGlass(cornerRadius: 16, tint: modeTint, tintOpacity: settings.glassIntensity * 0.65)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button {
                                            editingShortcut = item
                                            newShortcutTitle = item.title
                                            newShortcutURL = item.urlString
                                            showingAddShortcut = true
                                        } label: {
                                            Label("Edit Shortcut", systemImage: "pencil")
                                        }
                                        if index > 0 {
                                            Button {
                                                settings.quickDials.swapAt(index, index - 1)
                                            } label: {
                                                Label("Move Earlier", systemImage: "arrow.left")
                                            }
                                        }
                                        if index < settings.quickDials.count - 1 {
                                            Button {
                                                settings.quickDials.swapAt(index, index + 1)
                                            } label: {
                                                Label("Move Later", systemImage: "arrow.right")
                                            }
                                        }
                                        Button("Remove Shortcut", role: .destructive) {
                                            settings.quickDials.removeAll { $0.id == item.id }
                                        }
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: 620)
                        .padding(.horizontal, 20)
                    }

                    if tab.mode == .parrotMax {
                        HStack(spacing: 12) {
                            Image(systemName: "shield.lefthalf.filled")
                                .font(.title3)
                                .foregroundStyle(modeTint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Parrot Mode Active")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                Text("Strict tracker blocking, HTTPS-Only upgrade, ephemeral storage, and tracking parameter removal enabled.")
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.75))
                            }
                        }
                        .padding(14)
                        .background(modeTint.opacity(0.18), in: RoundedRectangle(cornerRadius: 14))
                        .frame(maxWidth: 620)
                        .padding(.horizontal, 20)
                    }
                }
                .padding(.top, topInset)
                .padding(.bottom, max(40, bottomInset + 20))
            }
        }
        .alert(editingShortcut == nil ? "Add Quick Dial" : "Edit Quick Dial", isPresented: $showingAddShortcut) {
            TextField("Title", text: $newShortcutTitle)
            TextField("https://example.com", text: $newShortcutURL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Cancel", role: .cancel) {
                editingShortcut = nil
                newShortcutTitle = ""
                newShortcutURL = ""
            }
            Button(editingShortcut == nil ? "Add" : "Save") {
                let title = newShortcutTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                let url = newShortcutURL.trimmingCharacters(in: .whitespacesAndNewlines)
                if !title.isEmpty && !url.isEmpty {
                    if let existing = editingShortcut,
                       let idx = settings.quickDials.firstIndex(where: { $0.id == existing.id }) {
                        settings.quickDials[idx].title = title
                        settings.quickDials[idx].urlString = url
                    } else {
                        settings.quickDials.append(QuickDialItem(title: title, urlString: url, sfSymbol: "globe"))
                    }
                }
                editingShortcut = nil
                newShortcutTitle = ""
                newShortcutURL = ""
            }
        }
    }

    @ViewBuilder
    private var wallpaperBackground: some View {
        if tab.mode == .normal, let customImage = settings.cachedCustomWallpaper {
            Color.black
                .overlay {
                    Image(uiImage: customImage)
                        .resizable()
                        .scaledToFill()
                        .blur(radius: settings.wallpaperBlurRadius)
                }
                .overlay(Color.black.opacity(settings.wallpaperDimAmount))
                .clipped()
                .allowsHitTesting(false)
                .ignoresSafeArea()
        } else {
            LinearGradient(
                colors: backgroundColors(for: tab.mode),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .allowsHitTesting(false)
            .ignoresSafeArea()
        }
    }

    private func openQuery(_ query: String) {
        guard let url = URLResolver.resolve(
            input: query,
            mode: tab.mode,
            searchEngine: settings.searchEngine,
            customSearchTemplate: settings.customSearchTemplate,
            httpsOnly: settings.httpsOnlyEnabled
        ) else { return }
        tab.load(url: url)
        if tab.id == model.activeTabID {
            model.omniboxText = url.absoluteString
        }
    }

    private func backgroundColors(for mode: BrowsingMode) -> [Color] {
        switch mode {
        case .normal:
            return settings.wallpaperPreset.gradientColors
        case .incognito:
            return [Color(hex: "#191326"), Color(hex: "#251A3B"), Color(hex: "#100C18")]
        case .parrotMax:
            return [Color(hex: "#081C15"), Color(hex: "#103528"), Color(hex: "#07120E")]
        }
    }
}
