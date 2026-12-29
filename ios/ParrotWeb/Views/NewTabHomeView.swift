import SwiftUI

struct NewTabHomeView: View {
    @ObservedObject var tab: BrowserTab
    @ObservedObject var model: BrowserModel
    @ObservedObject var settings: BrowserSettings

    @State private var searchText: String = ""
    @State private var showingAddShortcut: Bool = false
    @State private var newShortcutTitle: String = ""
    @State private var newShortcutURL: String = ""

    var body: some View {
        let modeTint = ThemePalette.modeTint(for: tab.mode, accent: settings.accentColor)

        ZStack {
            LinearGradient(
                colors: backgroundColors(for: tab.mode),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 26) {
                    VStack(spacing: 10) {
                        Image(systemName: tab.mode == .normal ? "safari" : tab.mode.sfSymbol)
                            .font(.system(size: 44, weight: .light))
                            .foregroundStyle(modeTint)

                        Text(tab.mode == .normal ? "ParrotWeb" : tab.mode.title)
                            .font(.largeTitle.weight(.bold))
                            .foregroundStyle(.white)

                        Text(tab.mode.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.75))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                    }
                    .padding(.top, 36)

                    // Search / URL input card
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.white.opacity(0.7))

                        TextField("Search or enter URL", text: $searchText)
                            .foregroundStyle(.white)
                            .tint(modeTint)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .submitLabel(.go)
                            .environment(\.layoutDirection, .leftToRight)
                            .onSubmit {
                                openQuery(searchText)
                            }

                        Button {
                            model.activeSheet = .qrScanner
                        } label: {
                            Image(systemName: "qrcode.viewfinder")
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                    .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                    .frame(maxWidth: 560)
                    .padding(.horizontal, 20)

                    // Quick Dial grid
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Quick Dial")
                                .font(.headline)
                                .foregroundStyle(.white)
                            Spacer()
                            Button {
                                showingAddShortcut = true
                            } label: {
                                Label("Add", systemImage: "plus")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(modeTint)
                            }
                            .buttonStyle(.plain)
                        }

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 14)], spacing: 14) {
                            ForEach(settings.quickDials) { item in
                                Button {
                                    openQuery(item.urlString)
                                } label: {
                                    VStack(spacing: 8) {
                                        Image(systemName: item.sfSymbol)
                                            .font(.title3)
                                            .foregroundStyle(modeTint)
                                            .frame(width: 44, height: 44)
                                            .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                                        Text(item.title)
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button("Remove Shortcut", role: .destructive) {
                                        settings.quickDials.removeAll { $0.id == item.id }
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: 640)
                    .padding(.horizontal, 20)

                    if tab.mode == .parrotMax {
                        HStack(spacing: 12) {
                            Image(systemName: "shield.lefthalf.filled")
                                .font(.title2)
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
                        .background(modeTint.opacity(0.16), in: RoundedRectangle(cornerRadius: 14))
                        .frame(maxWidth: 640)
                        .padding(.horizontal, 20)
                    }
                }
                .padding(.bottom, 40)
            }
        }
        .alert("Add Quick Dial", isPresented: $showingAddShortcut) {
            TextField("Title", text: $newShortcutTitle)
            TextField("https://example.com", text: $newShortcutURL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Cancel", role: .cancel) {
                newShortcutTitle = ""
                newShortcutURL = ""
            }
            Button("Add") {
                let title = newShortcutTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                let url = newShortcutURL.trimmingCharacters(in: .whitespacesAndNewlines)
                if !title.isEmpty && !url.isEmpty {
                    settings.quickDials.append(QuickDialItem(title: title, urlString: url, sfSymbol: "globe"))
                }
                newShortcutTitle = ""
                newShortcutURL = ""
            }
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
