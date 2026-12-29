import SwiftUI

struct IPhoneBrowserShell: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var settings: BrowserSettings
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isOmniboxFocused: Bool

    private var isCollapsed: Bool {
        guard let tab = model.activeTab, tab.url != nil else { return false }
        return (tab.isChromeCollapsed || model.isFullscreenChromeHidden) && !isOmniboxFocused
    }

    var body: some View {
        let mode = model.activeMode
        let modeTint = ThemePalette.modeTint(for: mode, accent: settings.accentColor)
        let chromeBg = ThemePalette.chromeBackground(for: mode, colorScheme: colorScheme, highContrast: settings.highContrast)

        VStack(spacing: 0) {
            if settings.compactBarPosition == .top {
                VStack(spacing: 0) {
                    if isCollapsed, let tab = model.activeTab {
                        collapsedDomainBar(tab: tab, mode: mode, modeTint: modeTint, chromeBg: chromeBg)
                            .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    } else {
                        compactChrome(mode: mode, modeTint: modeTint, chromeBg: chromeBg)
                            .transition(.opacity)
                    }
                }
                .background(chromeBg)
                .clipped()
                .animation(settings.reducedMotion ? nil : .easeInOut(duration: 0.24), value: isCollapsed)
                Divider()
            }

            if let tab = model.activeTab {
                WebPaneView(tab: tab, model: model, settings: settings, isPrimary: true)
            }

            if settings.compactBarPosition == .bottom {
                Divider()
                VStack(spacing: 0) {
                    if isCollapsed, let tab = model.activeTab {
                        collapsedDomainBar(tab: tab, mode: mode, modeTint: modeTint, chromeBg: chromeBg)
                            .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    } else {
                        compactChrome(mode: mode, modeTint: modeTint, chromeBg: chromeBg)
                            .transition(.opacity)
                    }
                }
                .background(chromeBg)
                .clipped()
                .animation(settings.reducedMotion ? nil : .easeInOut(duration: 0.24), value: isCollapsed)
            }
        }
        .background(chromeBg.ignoresSafeArea())
        .onChange(of: isOmniboxFocused) { _, focused in
            if focused {
                model.isFullscreenChromeHidden = false
                model.activeTab?.expandChrome()
            }
        }
        .onChange(of: model.shouldFocusOmnibox) { _, shouldFocus in
            if shouldFocus {
                model.isFullscreenChromeHidden = false
                model.activeTab?.expandChrome()
                isOmniboxFocused = true
                model.shouldFocusOmnibox = false
            }
        }
    }

    private func collapsedDomainBar(tab: BrowserTab, mode: BrowsingMode, modeTint: Color, chromeBg: Color) -> some View {
        HStack {
            Spacer()
            Button {
                model.isFullscreenChromeHidden = false
                tab.expandChrome()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: mode == .normal ? (tab.isSecure ? "lock.fill" : "exclamationmark.triangle") : mode.sfSymbol)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(tab.isSecure ? Color.secondary : Color.orange)
                    Text(URLResolver.displayHost(for: tab.url))
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                        .environment(\.layoutDirection, .leftToRight)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 4)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
            }
            .buttonStyle(.plain)
            Spacer()
        }
        .padding(.vertical, 4)
        .background(chromeBg)
    }

    private func compactChrome(mode: BrowsingMode, modeTint: Color, chromeBg: Color) -> some View {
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

                TextField("Search or enter website", text: $model.omniboxText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .submitLabel(.go)
                    .focused($isOmniboxFocused)
                    .environment(\.layoutDirection, .leftToRight)
                    .onSubmit {
                        model.submitOmnibox(model.omniboxText)
                        isOmniboxFocused = false
                    }

                if isOmniboxFocused {
                    Button {
                        if model.pasteAndGo() {
                            isOmniboxFocused = false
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
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(isOmniboxFocused ? 0.25 : 0.08), lineWidth: 1))
            .contextMenu {
                Button {
                    _ = model.pasteAndGo()
                } label: {
                    Label("Paste and Go", systemImage: "doc.on.clipboard")
                }
                if let urlString = model.activeTab?.url?.absoluteString {
                    Button {
                        UIPasteboard.general.string = urlString
                        model.showToast("URL copied")
                    } label: {
                        Label("Copy URL", systemImage: "doc.on.doc")
                    }
                }
            }
            .gesture(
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
                    model.activeTab?.captureSnapshot()
                    model.activeSheet = .tabSwitcher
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
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(chromeBg)
    }
}
