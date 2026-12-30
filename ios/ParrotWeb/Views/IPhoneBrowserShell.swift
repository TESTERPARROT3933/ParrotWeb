import SwiftUI

struct IPhoneBrowserShell: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var settings: BrowserSettings
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isOmniboxFocused: Bool
    @State private var isEditingOmnibox: Bool = false

    private var collapseProgress: CGFloat {
        guard let tab = model.activeTab, tab.url != nil, !isOmniboxFocused, !isEditingOmnibox else { return 0 }
        if model.isFullscreenChromeHidden { return 1 }
        guard settings.autoCollapseToolbarOnScroll else { return 0 }
        return tab.chromeCollapseProgress
    }

    private func beginEditingOmnibox() {
        model.isFullscreenChromeHidden = false
        model.activeTab?.expandChrome()
        model.syncOmniboxFromActiveTab()
        isEditingOmnibox = true
        DispatchQueue.main.async {
            isOmniboxFocused = true
        }
    }

    private func endEditingOmnibox() {
        isOmniboxFocused = false
        isEditingOmnibox = false
    }

    var body: some View {
        let mode = model.activeMode
        let modeTint = ThemePalette.modeTint(for: mode, accent: settings.accentColor)
        let chromeBg = ThemePalette.chromeBackground(for: mode, colorScheme: colorScheme, highContrast: settings.highContrast)
        let progress = collapseProgress
        let fullBarOpacity = Double(max(0, 1 - progress * 1.5))
        let compactBarOpacity = Double(max(0, (progress - 0.35) / 0.65))

        VStack(spacing: 0) {
            if settings.compactBarPosition == .top {
                ZStack {
                    compactChrome(mode: mode, modeTint: modeTint, chromeBg: chromeBg)
                        .opacity(fullBarOpacity)
                        .allowsHitTesting(progress < 0.5)

                    if let tab = model.activeTab, progress > 0.3 {
                        collapsedDomainBar(tab: tab, mode: mode, modeTint: modeTint)
                            .opacity(compactBarOpacity)
                            .allowsHitTesting(progress >= 0.5)
                    }
                }
                .frame(height: 96 - (70 * progress))
                .clipped()
                .background(.ultraThinMaterial)
                Divider()
            }

            if let tab = model.activeTab {
                WebPaneView(tab: tab, model: model, settings: settings, isPrimary: true)
                    .ignoresSafeArea(.container, edges: settings.compactBarPosition == .top ? [.bottom] : [])
            }

            if settings.compactBarPosition == .bottom {
                Divider()
                ZStack {
                    compactChrome(mode: mode, modeTint: modeTint, chromeBg: chromeBg)
                        .opacity(fullBarOpacity)
                        .allowsHitTesting(progress < 0.5)

                    if let tab = model.activeTab, progress > 0.3 {
                        collapsedDomainBar(tab: tab, mode: mode, modeTint: modeTint)
                            .opacity(compactBarOpacity)
                            .allowsHitTesting(progress >= 0.5)
                    }
                }
                .frame(height: 96 - (70 * progress))
                .clipped()
                .background(.ultraThinMaterial)
            }
        }
        .background(chromeBg.ignoresSafeArea())
        .animation(settings.reducedMotion ? nil : .interactiveSpring(response: 0.24, dampingFraction: 0.9), value: progress)
        .onChange(of: model.shouldFocusOmnibox) { _, shouldFocus in
            if shouldFocus {
                beginEditingOmnibox()
                model.shouldFocusOmnibox = false
            }
        }
        .onChange(of: isOmniboxFocused) { wasFocused, nowFocused in
            if wasFocused && !nowFocused {
                isEditingOmnibox = false
            }
        }
    }

    private func collapsedDomainBar(tab: BrowserTab, mode: BrowsingMode, modeTint: Color) -> some View {
        Button {
            model.isFullscreenChromeHidden = false
            tab.expandChrome()
        } label: {
            HStack(spacing: 5) {
                Spacer()
                Image(systemName: mode == .normal ? (tab.isSecure ? "lock.fill" : "exclamationmark.triangle") : mode.sfSymbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(tab.isSecure ? Color.secondary : Color.orange)
                Text(URLResolver.displayHost(for: tab.url))
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .environment(\.layoutDirection, .leftToRight)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func compactChrome(mode: BrowsingMode, modeTint: Color, chromeBg: Color) -> some View {
        LiquidGlassGroup(spacing: 8) {
        VStack(spacing: 8) {
            if let tab = model.activeTab, tab.isLoading {
                ProgressView(value: tab.estimatedProgress)
                    .progressViewStyle(.linear)
                    .tint(modeTint)
                    .frame(height: 2)
            }

            // Clean Address Bar pill with swipe tab switching & Paste & Go
            HStack(spacing: 8) {
                Button {
                    model.activeSheet = .certificate
                } label: {
                    Image(systemName: mode == .normal ? ((model.activeTab?.isSecure ?? true) ? "lock.fill" : "exclamationmark.triangle") : mode.sfSymbol)
                        .font(.caption)
                        .foregroundStyle(modeTint)
                }
                .buttonStyle(.plain)

                if isEditingOmnibox {
                    TextField(L10n.t("search_or_url", lang: settings.effectiveLanguageCode), text: $model.omniboxText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.default)
                        .submitLabel(.go)
                        .focused($isOmniboxFocused)
                        .environment(\.layoutDirection, .leftToRight)
                        .onAppear {
                            DispatchQueue.main.async {
                                isOmniboxFocused = true
                            }
                        }
                        .onSubmit {
                            model.submitOmnibox(model.omniboxText)
                            endEditingOmnibox()
                        }

                    if let currentURL = model.activeTab?.url?.absoluteString, !currentURL.isEmpty {
                        Button {
                            UIPasteboard.general.string = currentURL
                            model.showToast("URL copied")
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .background(Color.primary.opacity(0.08), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        if model.pasteAndGo() {
                            endEditingOmnibox()
                        }
                    } label: {
                        Image(systemName: "doc.on.clipboard")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(modeTint.opacity(0.18), in: Capsule())
                            .foregroundStyle(modeTint)
                    }
                    .buttonStyle(.plain)

                    if !model.omniboxText.isEmpty {
                        Button { model.omniboxText = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    Text(
                        model.activeTab?.url != nil
                            ? URLResolver.displayHost(for: model.activeTab?.url)
                            : L10n.t("search_or_url", lang: settings.effectiveLanguageCode)
                    )
                    .font(.subheadline)
                    .foregroundStyle(model.activeTab?.url != nil ? .primary : .secondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .environment(\.layoutDirection, .leftToRight)
                    .onTapGesture {
                        beginEditingOmnibox()
                    }

                    Button {
                        if model.activeTab?.isLoading == true {
                            model.activeTab?.stopLoading()
                        } else {
                            model.activeTab?.reload()
                        }
                    } label: {
                        Image(systemName: model.activeTab?.isLoading == true ? "xmark" : "arrow.clockwise")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .contentShape(Capsule())
            .contentShape(.contextMenuPreview, Capsule())
            .liquidGlassCapsule(tint: isEditingOmnibox ? modeTint : .clear, tintOpacity: isEditingOmnibox ? max(0.1, settings.glassIntensity) : settings.glassIntensity * 0.4, interactive: false)
            .contextMenu {
                if let url = model.activeTab?.url {
                    Button {
                        UIPasteboard.general.string = url.absoluteString
                        model.showToast("URL copied")
                    } label: {
                        Label("Copy URL", systemImage: "doc.on.doc")
                    }
                    Button {
                        model.shareItems = [url]
                    } label: {
                        Label("Share Link", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        model.activeSheet = .sendTab
                    } label: {
                        Label("Send Tab to Device", systemImage: "paperplane")
                    }
                    Button {
                        model.activeSheet = .qrGenerator(url: url.absoluteString, title: model.activeTab?.title ?? url.host ?? "Link")
                    } label: {
                        Label("Create QR Code", systemImage: "qrcode")
                    }
                    Divider()
                }
                Button {
                    _ = model.pasteAndGo()
                } label: {
                    Label("Paste and Go", systemImage: "doc.on.clipboard")
                }
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 32)
                    .onEnded { value in
                        if !isEditingOmnibox && !isOmniboxFocused && abs(value.translation.width) > abs(value.translation.height) * 1.4 {
                            let step = value.translation.width < 0 ? 1 : -1
                            model.switchAdjacentTab(step: settings.isRTL ? -step : step)
                        }
                    }
            )

            // Compact action bar
            HStack {
                Button { model.activeTab?.goBack() } label: {
                    Image(systemName: ThemePalette.backSymbol(isRTL: settings.isRTL))
                        .frame(maxWidth: .infinity)
                }
                .disabled(!(model.activeTab?.canGoBack ?? false))

                Button { model.activeTab?.goForward() } label: {
                    Image(systemName: ThemePalette.forwardSymbol(isRTL: settings.isRTL))
                        .frame(maxWidth: .infinity)
                }
                .disabled(!(model.activeTab?.canGoForward ?? false))

                Menu {
                    Button { _ = model.createTab(mode: .normal, url: nil, select: true) } label: {
                        Label("New Normal Tab", systemImage: BrowsingMode.normal.sfSymbol)
                    }
                    Button { _ = model.createTab(mode: .incognito, url: nil, select: true) } label: {
                        Label("New Incognito Tab", systemImage: BrowsingMode.incognito.sfSymbol)
                    }
                    Button { _ = model.createTab(mode: .parrotMax, url: nil, select: true) } label: {
                        Label("New Parrot Mode Tab", systemImage: BrowsingMode.parrotMax.sfSymbol)
                    }
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(modeTint)
                        .frame(maxWidth: .infinity)
                } primaryAction: {
                    _ = model.createTab(mode: mode, url: nil, select: true)
                }

                Button {
                    model.openTabSwitcher()
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 5)
                            .strokeBorder(Color.primary, lineWidth: 1.5)
                            .frame(width: 22, height: 22)
                        Text("\(model.tabs.count)")
                            .font(.caption2.weight(.bold))
                    }
                    .frame(maxWidth: .infinity)
                }

                Button {
                    model.activeSheet = .pageMenu
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.plain)
            .font(.body)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        }
    }
}
