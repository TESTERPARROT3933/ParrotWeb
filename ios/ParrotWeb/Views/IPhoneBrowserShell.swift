import SwiftUI

struct IPhoneBrowserShell: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var settings: BrowserSettings
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isOmniboxFocused: Bool
    @State private var isEditingOmnibox: Bool = false

    private var collapseProgress: CGFloat {
        guard let tab = model.activeTab, tab.url != nil, !isOmniboxFocused, !isEditingOmnibox else { return 0 }
        if tab.isInWebFullscreen { return 0 }
        if model.isFullscreenChromeHidden { return 1 }
        guard settings.autoCollapseToolbarOnScroll else { return 0 }
        return tab.chromeCollapseProgress
    }

    private var unfocusedOmniboxText: String {
        if let url = model.activeTab?.url {
            let host = URLResolver.displayHost(for: url)
            if !host.isEmpty { return host }
        }
        return model.omniboxText
    }

    var body: some View {
        let mode = model.activeMode
        let modeTint = ThemePalette.modeTint(for: mode, accent: settings.accentColor)
        let chromeBg = ThemePalette.chromeBackground(for: mode, colorScheme: colorScheme, highContrast: settings.highContrast)
        let progress = collapseProgress
        let glassTintOpacity = max(0.10, settings.glassIntensity)
        let fullBarOpacity = Double(max(0, 1 - progress * 1.5))
        let compactBarOpacity = Double(max(0, (progress - 0.35) / 0.65))
        let isTopBar = (settings.compactBarPosition == .top)
        let isInWebFS = (model.activeTab?.isInWebFullscreen ?? false)
        let expandedChromeInset: CGFloat = isInWebFS ? 0 : 108
        let pageThemeSwiftColor = model.activeTab?.pageThemeColor.map { Color(uiColor: $0) }

        GeometryReader { geo in
            let topSafeInset = geo.safeAreaInsets.top
            ZStack(alignment: isTopBar ? .top : .bottom) {
                // Full-bleed WebView behind floating Liquid Glass capsules (zero black box)
                if let tab = model.activeTab {
                    WebPaneView(
                        tab: tab,
                        model: model,
                        settings: settings,
                        isPrimary: true,
                        topChromeInset: isTopBar ? expandedChromeInset : 0,
                        bottomChromeInset: isTopBar ? 0 : expandedChromeInset
                    )
                    .ignoresSafeArea(.container, edges: [.top, .bottom])
                }

                // Subtle top-edge gradient scrim behind status bar (fades smoothly to .clear)
                if !isInWebFS {
                    StatusBarGlassBackdrop(
                        mode: mode,
                        accent: settings.accentColor,
                        colorScheme: colorScheme,
                        intensity: glassTintOpacity,
                        height: topSafeInset,
                        pageTint: pageThemeSwiftColor
                    )
                }

                // Floating Liquid Glass omnibox & action capsules overlaid directly on top of the web canvas
                if !isInWebFS {
                    compactChrome(mode: mode, modeTint: modeTint, chromeBg: chromeBg)
                        .opacity(fullBarOpacity)
                        .allowsHitTesting(progress < 0.5)
                        .frame(height: max(0, 108 * (1 - progress)))
                        .clipped()
                        .background(Color.clear)
                }

                // Floating theme-tinted Liquid Glass domain pill positioned strictly outside status bar / home indicator
                if let tab = model.activeTab, !isInWebFS, progress > 0.3 {
                    LiquidGlassGroup {
                        collapsedDomainBar(tab: tab, mode: mode, modeTint: modeTint)
                    }
                    .padding(.top, isTopBar ? 6 : 0)
                    .padding(.bottom, isTopBar ? 0 : 8)
                    .opacity(compactBarOpacity)
                    .scaleEffect(CGFloat(0.94 + (0.06 * compactBarOpacity)))
                    .allowsHitTesting(progress >= 0.5)
                }
            }
        }
        .animation((settings.reducedMotion || isInWebFS) ? nil : .interactiveSpring(response: 0.24, dampingFraction: 0.9), value: progress)
        .onChange(of: model.shouldFocusOmnibox) { _, shouldFocus in
            if shouldFocus {
                model.isFullscreenChromeHidden = false
                model.activeTab?.expandChrome()
                model.syncOmniboxFromActiveTab()
                isEditingOmnibox = true
                DispatchQueue.main.async {
                    isOmniboxFocused = true
                }
                model.shouldFocusOmnibox = false
            }
        }
        .onChange(of: isOmniboxFocused) { _, focused in
            if !focused {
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
                Image(systemName: mode == .normal ? (tab.isSecure ? "lock.fill" : "exclamationmark.triangle") : mode.sfSymbol)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(mode == .normal ? (tab.isSecure ? modeTint : Color.orange) : modeTint)
                Text(URLResolver.displayHost(for: tab.url))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .environment(\.layoutDirection, .leftToRight)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 5)
            .liquidGlassCapsule(
                tint: modeTint,
                tintOpacity: max(0.14, settings.glassIntensity * 1.15),
                interactive: true
            )
            .contentShape(Capsule())
            .contentShape(.contextMenuPreview, Capsule())
            .padding(.horizontal, 16)
            .frame(maxWidth: 300)
        }
        .buttonStyle(.plain)
        .contextMenu {
            if let urlString = tab.url?.absoluteString {
                Button {
                    UIPasteboard.general.string = urlString
                    model.showToast("URL copied")
                } label: {
                    Label("Copy URL", systemImage: "doc.on.doc")
                }
            }
            Button {
                _ = model.pasteAndGo()
            } label: {
                Label("Paste and Go", systemImage: "doc.on.clipboard")
            }
            if let url = tab.url {
                Button {
                    model.shareItems = [url]
                } label: {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
            }
        }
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

            // Clean Address Bar pill with reliable long-press Copy URL, visible Copy tool, normal keyboard & swipe tab switching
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
                            isOmniboxFocused = true
                        }
                        .onSubmit {
                            model.submitOmnibox(model.omniboxText)
                            isOmniboxFocused = false
                            isEditingOmnibox = false
                        }
                } else {
                    Button {
                        model.syncOmniboxFromActiveTab()
                        isEditingOmnibox = true
                        DispatchQueue.main.async {
                            isOmniboxFocused = true
                        }
                    } label: {
                        Text(unfocusedOmniboxText.isEmpty ? L10n.t("search_or_url", lang: settings.effectiveLanguageCode) : unfocusedOmniboxText)
                            .foregroundStyle(unfocusedOmniboxText.isEmpty ? .secondary : .primary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 2)
                            .contentShape(Rectangle())
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        if let urlString = model.activeTab?.url?.absoluteString ?? (model.omniboxText.isEmpty ? nil : model.omniboxText) {
                            Button {
                                UIPasteboard.general.string = urlString
                                model.showToast("URL copied")
                            } label: {
                                Label("Copy URL", systemImage: "doc.on.doc")
                            }
                        }
                        Button {
                            _ = model.pasteAndGo()
                        } label: {
                            Label("Paste and Go", systemImage: "doc.on.clipboard")
                        }
                        if let url = model.activeTab?.url {
                            Button {
                                model.shareItems = [url]
                            } label: {
                                Label("Share", systemImage: "square.and.arrow.up")
                            }
                            Button {
                                model.activeSheet = .qrGenerator(url: url.absoluteString, title: model.activeTab?.title ?? url.host ?? "Page")
                            } label: {
                                Label("Create QR Code", systemImage: "qrcode")
                            }
                        }
                    }
                }

                if isEditingOmnibox {
                    if let urlString = model.activeTab?.url?.absoluteString ?? (model.omniboxText.isEmpty ? nil : model.omniboxText) {
                        Button {
                            UIPasteboard.general.string = urlString
                            model.showToast("URL copied")
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .background(modeTint.opacity(0.14), in: Capsule())
                                .foregroundStyle(modeTint)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Copy URL")
                    }

                    Button {
                        if model.pasteAndGo() {
                            isOmniboxFocused = false
                            isEditingOmnibox = false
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
                    if let urlString = model.activeTab?.url?.absoluteString, !urlString.isEmpty {
                        Button {
                            UIPasteboard.general.string = urlString
                            model.showToast("URL copied")
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Copy URL")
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
            .liquidGlassCapsule(
                tint: modeTint,
                tintOpacity: isEditingOmnibox ? max(0.18, settings.glassIntensity * 1.25) : max(0.09, settings.glassIntensity * 0.72),
                interactive: false
            )
            .simultaneousGesture(
                DragGesture(minimumDistance: 28)
                    .onEnded { value in
                        if abs(value.translation.width) > abs(value.translation.height) {
                            let step = value.translation.width < 0 ? 1 : -1
                            model.switchAdjacentTab(step: settings.isRTL ? -step : step)
                        }
                    }
            )

            // Compact floating Liquid Glass action capsule
            // Keep `interactive: false` on multi-button container capsule so wide finger taps reach child buttons.
            HStack(spacing: 4) {
                Button { model.activeTab?.goBack() } label: {
                    Image(systemName: ThemePalette.backSymbol(isRTL: settings.isRTL))
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .contentShape(Rectangle())
                }
                .disabled(!(model.activeTab?.canGoBack ?? false))

                Button { model.activeTab?.goForward() } label: {
                    Image(systemName: ThemePalette.forwardSymbol(isRTL: settings.isRTL))
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .contentShape(Rectangle())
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
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .contentShape(Rectangle())
                } primaryAction: {
                    _ = model.createTab(mode: mode, url: nil, select: true)
                }

                Button {
                    model.openTabSwitcher()
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.85), lineWidth: 1.5)
                            .frame(width: 21, height: 21)
                        Text("\(min(99, model.tabs.count))")
                            .font(.caption2.weight(.bold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .contentShape(Rectangle())
                }

                Button {
                    model.activeSheet = .pageMenu
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain)
            .font(.body)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .liquidGlassCapsule(
                tint: modeTint,
                tintOpacity: max(0.08, settings.glassIntensity * 0.72),
                interactive: false
            )
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        }
    }
}
