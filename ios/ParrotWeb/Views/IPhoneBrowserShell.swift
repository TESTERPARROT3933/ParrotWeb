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
                model.isFullscreenChromeHidden = false
                model.activeTab?.expandChrome()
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
                        isEditingOmnibox = true
                        DispatchQueue.main.async {
                            isOmniboxFocused = true
                        }
                    } label: {
                        Text(model.omniboxText.isEmpty ? L10n.t("search_or_url", lang: settings.effectiveLanguageCode) : model.omniboxText)
                            .foregroundStyle(model.omniboxText.isEmpty ? .secondary : .primary)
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
                tint: isEditingOmnibox ? modeTint : .clear,
                tintOpacity: isEditingOmnibox ? max(0.1, settings.glassIntensity) : settings.glassIntensity * 0.4,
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
