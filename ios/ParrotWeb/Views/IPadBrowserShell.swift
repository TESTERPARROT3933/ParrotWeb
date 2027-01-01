import SwiftUI
import UniformTypeIdentifiers

struct IPadBrowserShell: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var settings: BrowserSettings
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isOmniboxFocused: Bool
    @State private var isEditingOmnibox: Bool = false
    @State private var draggedTabID: UUID?
    @State private var showingNewGroupAlert: Bool = false
    @State private var newGroupName: String = ""
    @State private var pendingGroupTabID: UUID?

    private var collapseProgress: CGFloat {
        guard let tab = model.activeTab, tab.url != nil, !isOmniboxFocused, !isEditingOmnibox else { return 0 }
        if tab.isInWebFullscreen { return 0 }
        if model.isFullscreenChromeHidden { return 1 }
        guard settings.autoCollapseToolbarOnScroll else { return 0 }
        return tab.chromeCollapseProgress
    }

    private var isCollapsed: Bool {
        collapseProgress >= 0.85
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
        let tabBarOpacity = Double(max(0, 1 - progress * 1.65))
        let fullBarOpacity = Double(max(0, 1 - progress * 1.5))
        let compactBarOpacity = Double(max(0, (progress - 0.35) / 0.65))
        let tabStripH = settings.toolbarDensity.iPadTabStripHeight
        let barH = settings.toolbarDensity.iPadBarHeight
        let isHorizontalTabs = (settings.tabBarStyle == .horizontal)
        let isInWebFS = (model.activeTab?.isInWebFullscreen ?? false)
        let expandedTopChromeInset: CGFloat = isInWebFS
            ? 0
            : ((isHorizontalTabs ? (tabStripH + 18) : 0) + (barH + 14) + 4)
        let pageThemeSwiftColor = model.activeTab?.pageThemeColor.map { Color(uiColor: $0) }

        GeometryReader { geo in
            let topSafeInset = geo.safeAreaInsets.top
            HStack(spacing: 0) {
                if !isCollapsed && !isHorizontalTabs && model.isSidebarVisible {
                    verticalSidebar(modeTint: modeTint, chromeBg: chromeBg)
                        .frame(width: 248)
                    Divider()
                }

                // Full-bleed web canvas with floating Liquid Glass capsules overlaid directly on top (zero black box)
                ZStack(alignment: .top) {
                    webWorkspaceArea(modeTint: modeTint, topChromeInset: expandedTopChromeInset)
                        .ignoresSafeArea(.container, edges: [.top, .bottom])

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

                    // Floating Liquid Glass chrome overlaid directly over the live full-bleed webpage
                    if !isInWebFS {
                        VStack(spacing: 0) {
                            VStack(spacing: 0) {
                                if isHorizontalTabs {
                                    horizontalTabStrip(modeTint: modeTint, chromeBg: chromeBg)
                                        .frame(height: max(0, (tabStripH + 18) * (1 - progress)))
                                        .offset(y: -(tabStripH + 18) * progress)
                                        .opacity(tabBarOpacity)
                                        .clipped()
                                }

                                topOmniboxBar(mode: mode, modeTint: modeTint, chromeBg: chromeBg)
                                    .frame(height: max(0, (barH + 14) * (1 - progress)))
                                    .offset(y: -(barH + 14) * 0.35 * progress)
                                    .opacity(fullBarOpacity)
                                    .allowsHitTesting(progress < 0.5)
                                    .clipped()
                            }
                            .clipped()

                            if let tab = model.activeTab, tab.isLoading {
                                ProgressView(value: tab.estimatedProgress)
                                    .progressViewStyle(.linear)
                                    .tint(modeTint)
                                    .frame(height: 2)
                                    .padding(.horizontal, 18)
                                    .opacity(fullBarOpacity)
                            }
                        }
                        .background(Color.clear)
                    }

                    // Firefox-style floating Liquid Glass domain pill positioned strictly BELOW the status bar
                    if let tab = model.activeTab, !isInWebFS, progress > 0.3 {
                        LiquidGlassGroup {
                            collapsedDomainBar(tab: tab, mode: mode, modeTint: modeTint)
                        }
                        .padding(.top, 6)
                        .opacity(compactBarOpacity)
                        .scaleEffect(CGFloat(0.94 + (0.06 * compactBarOpacity)))
                        .allowsHitTesting(progress >= 0.5)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if !isCollapsed && model.isSidePanelOpen {
                    Divider()
                    SidePanelView(model: model)
                        .frame(width: 312)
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

    // MARK: - Firefox-Style Theme-Tinted Liquid Glass Collapsed Domain Pill (Below Status Bar)

    private func collapsedDomainBar(tab: BrowserTab, mode: BrowsingMode, modeTint: Color) -> some View {
        Button {
            model.isFullscreenChromeHidden = false
            tab.expandChrome()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: mode == .normal ? (tab.isSecure ? "lock.fill" : "exclamationmark.triangle") : mode.sfSymbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(mode == .normal ? (tab.isSecure ? modeTint : Color.orange) : modeTint)
                Text(URLResolver.displayHost(for: tab.url))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .environment(\.layoutDirection, .leftToRight)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .liquidGlassCapsule(
                tint: modeTint,
                tintOpacity: max(0.14, settings.glassIntensity * 1.15),
                interactive: true
            )
            .contentShape(Capsule())
            .contentShape(.contextMenuPreview, Capsule())
            .padding(.horizontal, 16)
            .frame(maxWidth: 320)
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

    // MARK: - Top Floating Liquid Glass Pills (Left Nav | Centered Omnibox | Right Utilities)

    private func topOmniboxBar(mode: BrowsingMode, modeTint: Color, chromeBg: Color) -> some View {
        let extraPinned = settings.pinnedToolbarActions.filter { action in
            action != .translate && action != .readerMode && action != .splitView
        }
        return LiquidGlassGroup(spacing: 10) {
        HStack(spacing: 10) {
            // Left floating glass navigation pill: Sidebar, Back, Forward, Reload
            // NOTE: Keep `interactive: false` on multi-button container capsules so iOS 26 GlassEffect
            // never intercepts wide finger touches meant for child buttons (Apple Pencil only hid the bug).
            HStack(spacing: 0) {
                if settings.tabBarStyle == .sidebar {
                    Button {
                        withAnimation(settings.reducedMotion ? nil : .easeInOut(duration: 0.2)) {
                            model.isSidebarVisible.toggle()
                        }
                    } label: {
                        Image(systemName: "sidebar.leading")
                            .foregroundStyle(model.isSidebarVisible ? modeTint : .primary)
                            .frame(width: 34, height: 34)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Sidebar")
                }

                Button { model.activeTab?.goBack() } label: {
                    Image(systemName: ThemePalette.backSymbol(isRTL: settings.isRTL))
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .disabled(!(model.activeTab?.canGoBack ?? false))
                .accessibilityLabel("Back")

                Button { model.activeTab?.goForward() } label: {
                    Image(systemName: ThemePalette.forwardSymbol(isRTL: settings.isRTL))
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .disabled(!(model.activeTab?.canGoForward ?? false))
                .accessibilityLabel("Forward")

                Button {
                    if model.activeTab?.isLoading == true {
                        model.activeTab?.stopLoading()
                    } else {
                        model.activeTab?.reload()
                    }
                } label: {
                    Image(systemName: model.activeTab?.isLoading == true ? "xmark" : "arrow.clockwise")
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(model.activeTab?.isLoading == true ? "Stop" : "Reload")
            }
            .font(.system(size: 14.5, weight: .medium))
            .buttonStyle(.plain)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .liquidGlassCapsule(
                tint: modeTint,
                tintOpacity: max(0.08, settings.glassIntensity * 0.7),
                interactive: false
            )
            .fixedSize(horizontal: true, vertical: false)

            // Centered floating glass Omnibox pill: mode badge, lock/shield, domain/URL, Reader, Translate, Bookmark
            HStack(spacing: 8) {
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
                    HStack(spacing: 3) {
                        Image(systemName: mode.sfSymbol)
                            .font(.system(size: 11, weight: .semibold))
                        if mode != .normal {
                            Text(mode.shortTitle)
                                .font(.caption2.weight(.semibold))
                        }
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(modeTint.opacity(0.16), in: Capsule())
                    .foregroundStyle(modeTint)
                }

                Button {
                    model.activeSheet = .certificate
                } label: {
                    Image(systemName: (model.activeTab?.isSecure ?? true) ? "lock.fill" : "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle((model.activeTab?.isSecure ?? true) ? modeTint : .orange)
                }
                .buttonStyle(.plain)

                if let count = model.activeTab?.blockedCount, count > 0 {
                    HStack(spacing: 2) {
                        Image(systemName: "shield.fill")
                        Text("\(count)")
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(modeTint)
                }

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
                            .font(.subheadline.weight(.medium))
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
                        Label("Paste & Go", systemImage: "doc.on.clipboard")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8)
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
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .frame(width: 28, height: 28)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Copy URL")
                    }

                    Button { model.activeSheet = .readerOptions } label: {
                        Image(systemName: "doc.plaintext")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle((model.activeTab?.readerModeEnabled ?? false) ? modeTint : .secondary)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Reader Mode")

                    Button { model.activeSheet = .translate } label: {
                        Image(systemName: "translate")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle((model.activeTab?.isTranslated ?? false) ? modeTint : .secondary)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Translate")

                    Button { model.toggleBookmarkForActiveTab() } label: {
                        Image(systemName: model.isBookmarked(model.activeTab?.url) ? "star.fill" : "star")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(model.isBookmarked(model.activeTab?.url) ? modeTint : .secondary)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Bookmark")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(minWidth: 160, maxWidth: .infinity)
            .layoutPriority(1)
            .liquidGlassCapsule(
                tint: modeTint,
                tintOpacity: isEditingOmnibox ? max(0.20, settings.glassIntensity * 1.35) : max(0.11, settings.glassIntensity * 0.85),
                interactive: false
            )

            // Right floating glass utility pill: extra pinned actions, Split View, Side Panel, Tabs, More, Account
            // Keep `interactive: false` on multi-button container capsule so finger taps hit buttons reliably.
            HStack(spacing: 0) {
                ForEach(extraPinned) { action in
                    pinnedActionButton(action, modeTint: modeTint)
                }

                Button {
                    model.toggleSplitView()
                } label: {
                    Image(systemName: "rectangle.split.2x1")
                        .foregroundStyle(model.isSplitViewActive ? modeTint : .primary)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Split View")

                Button {
                    withAnimation(settings.reducedMotion ? nil : .easeInOut(duration: 0.2)) {
                        model.isSidePanelOpen.toggle()
                    }
                } label: {
                    Image(systemName: "sidebar.trailing")
                        .foregroundStyle(model.isSidePanelOpen ? modeTint : .primary)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Side Panel")

                Button {
                    model.openTabSwitcher()
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.85), lineWidth: 1.6)
                            .frame(width: 21, height: 21)
                        Text("\(min(99, model.workspaceTabs.count))")
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                    }
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("Tabs")

                Button {
                    model.activeSheet = .pageMenu
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("More")

                Button {
                    model.activeSheet = .account
                } label: {
                    AccountAvatarView(account: model.accountStore.activeAccount, size: 24)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Account")
            }
            .font(.system(size: 15, weight: .medium))
            .buttonStyle(.plain)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .liquidGlassCapsule(
                tint: modeTint,
                tintOpacity: max(0.08, settings.glassIntensity * 0.7),
                interactive: false
            )
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        }
    }

    @ViewBuilder
    private func pinnedActionButton(_ action: ToolbarQuickAction, modeTint: Color) -> some View {
        switch action {
        case .translate:
            Button { model.activeSheet = .translate } label: {
                Image(systemName: action.sfSymbol)
                    .foregroundStyle((model.activeTab?.isTranslated ?? false) ? modeTint : .primary)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
        case .readerMode:
            Button { model.activeSheet = .readerOptions } label: {
                Image(systemName: action.sfSymbol)
                    .foregroundStyle((model.activeTab?.readerModeEnabled ?? false) ? modeTint : .primary)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
        case .forceDark:
            Button {
                guard let tab = model.activeTab else { return }
                let next = !tab.forceDarkEnabled
                tab.setForceDark(next)
                settings.setForceDark(next, forHost: tab.url?.host)
            } label: {
                Image(systemName: action.sfSymbol)
                    .foregroundStyle((model.activeTab?.forceDarkEnabled ?? false) ? modeTint : .primary)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
        case .sendTab:
            Button { model.activeSheet = .sendTab() } label: {
                Image(systemName: action.sfSymbol)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
        case .downloads:
            Button { model.activeSheet = .downloads } label: {
                Image(systemName: action.sfSymbol)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
        case .splitView:
            Button { model.toggleSplitView() } label: {
                Image(systemName: action.sfSymbol)
                    .foregroundStyle(model.isSplitViewActive ? modeTint : .primary)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
        }
    }

    // MARK: - Horizontal Tab Strip (with Tab Groups & Drag-to-Reorder)

    private func horizontalTabStrip(modeTint: Color, chromeBg: Color) -> some View {
        let workspaceGroups = model.tabGroups.filter { $0.workspaceID == model.activeWorkspaceID }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                // Collapsible Tab Group pills
                ForEach(workspaceGroups) { group in
                    let groupColor = Color(hex: group.colorHex)
                    let count = model.workspaceTabs.filter { $0.groupID == group.id }.count
                    Button {
                        withAnimation(settings.reducedMotion ? nil : .easeInOut(duration: 0.18)) {
                            model.toggleTabGroupCollapse(id: group.id)
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(groupColor)
                                .frame(width: 7, height: 7)
                            Text(group.name)
                                .font(.caption2.weight(.semibold))
                                .lineLimit(1)
                            Text("\(count)")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.secondary)
                            Image(systemName: group.isCollapsed ? "chevron.right" : "chevron.down")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(groupColor.opacity(0.18), in: Capsule())
                        .overlay(Capsule().stroke(groupColor.opacity(0.45), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(group.isCollapsed ? "Expand Group" : "Collapse Group") {
                            model.toggleTabGroupCollapse(id: group.id)
                        }
                        Button("Delete Group", role: .destructive) {
                            model.deleteTabGroup(id: group.id)
                        }
                    }
                }

                ForEach(model.workspaceTabs) { tab in
                    let group = model.tabGroup(for: tab)
                    if group?.isCollapsed != true || tab.id == model.activeTabID {
                        let isActive = tab.id == model.activeTabID
                        let tabTint = group.map { Color(hex: $0.colorHex) } ?? modeTint
                        HStack(spacing: 6) {
                            if let group {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(Color(hex: group.colorHex))
                                    .frame(width: 3, height: 14)
                            }
                            FaviconView(
                                url: tab.url,
                                explicitImage: tab.faviconImage,
                                fallbackSymbol: tab.mode.sfSymbol,
                                size: 14,
                                allowThirdPartyFallback: tab.mode != .parrotMax
                            )
                            Text(tab.title)
                                .font(.caption.weight(isActive ? .semibold : .regular))
                                .lineLimit(1)
                                .frame(maxWidth: 148, alignment: .leading)
                            if !tab.isPinned {
                                Button { model.closeTab(tab) } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 24, height: 24)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .liquidGlassCapsule(
                            tint: isActive ? tabTint : modeTint,
                            tintOpacity: isActive ? max(0.20, settings.glassIntensity * 1.35) : max(0.06, settings.glassIntensity * 0.42),
                            interactive: false
                        )
                        .overlay {
                            if let group {
                                Capsule()
                                    .stroke(Color(hex: group.colorHex).opacity(isActive ? 0.65 : 0.3), lineWidth: 1)
                            }
                        }
                        .onTapGesture {
                            model.selectTab(tab)
                        }
                        .onDrag {
                            draggedTabID = tab.id
                            return NSItemProvider(object: tab.id.uuidString as NSString)
                        }
                        .onDrop(of: [UTType.text], delegate: TabReorderDropDelegate(
                            targetTabID: tab.id,
                            draggedTabID: $draggedTabID,
                            onMove: { fromID, toID in
                                withAnimation(settings.reducedMotion ? nil : .easeInOut(duration: 0.16)) {
                                    model.moveTab(fromID: fromID, toID: toID)
                                }
                            }
                        ))
                        .contextMenu {
                            Button {
                                pendingGroupTabID = tab.id
                                newGroupName = ""
                                showingNewGroupAlert = true
                            } label: {
                                Label("Add to New Tab Group", systemImage: "folder.badge.plus")
                            }

                            if !workspaceGroups.isEmpty {
                                Menu("Move to Group") {
                                    ForEach(workspaceGroups) { g in
                                        Button(g.name) {
                                            model.assignTab(tab, toGroup: g.id)
                                        }
                                    }
                                }
                            }

                            if tab.groupID != nil {
                                Button("Remove from Group") {
                                    model.assignTab(tab, toGroup: nil)
                                }
                            }

                            Divider()

                            Button {
                                tab.isPinned.toggle()
                                model.saveSession()
                            } label: {
                                Label(tab.isPinned ? "Unpin Tab" : "Pin Tab", systemImage: tab.isPinned ? "pin.slash" : "pin")
                            }

                            if let tabURL = tab.url {
                                sendTabContextMenuItem(url: tabURL, title: tab.title)
                            }

                            Button("Close Tab", role: .destructive) {
                                model.closeTab(tab)
                            }
                        }
                    }
                }

                Button {
                    _ = model.createTab(mode: model.activeMode, url: nil, select: true)
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.semibold))
                        .padding(7)
                        .liquidGlassCircle(
                            tint: modeTint,
                            tintOpacity: max(0.08, settings.glassIntensity * 0.7),
                            interactive: true
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 4)
        }
        .background(Color.clear)
        .alert("New Tab Group", isPresented: $showingNewGroupAlert) {
            TextField("Group Name", text: $newGroupName)
            Button("Cancel", role: .cancel) {
                pendingGroupTabID = nil
                newGroupName = ""
            }
            Button("Create") {
                let palette = AccentPreset.allCases
                let colorHex = palette[model.tabGroups.count % palette.count].hex
                let created = model.createTabGroup(name: newGroupName, colorHex: colorHex)
                if let tid = pendingGroupTabID, let target = model.tabs.first(where: { $0.id == tid }) {
                    model.assignTab(target, toGroup: created.id)
                }
                pendingGroupTabID = nil
                newGroupName = ""
            }
        }
    }

    // MARK: - Vertical Sidebar

    private func verticalSidebar(modeTint: Color, chromeBg: Color) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image("ParrotLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 22, height: 22)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                Text("ParrotWeb")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button { model.activeSheet = .commandPalette } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(model.workspaces) { ws in
                        let isSelected = ws.id == model.activeWorkspaceID
                        Button { model.switchWorkspace(ws) } label: {
                            HStack(spacing: 4) {
                                Image(systemName: ws.sfSymbol)
                                Text(ws.name)
                            }
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                isSelected ? Color(hex: ws.accentHex).opacity(0.2) : Color.primary.opacity(0.06),
                                in: Capsule()
                            )
                            .foregroundStyle(isSelected ? Color(hex: ws.accentHex) : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 5) {
                    let pinned = model.workspaceTabs.filter { $0.isPinned }
                    if !pinned.isEmpty {
                        Text("Pinned")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 12)
                            .padding(.top, 8)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 6)], spacing: 6) {
                            ForEach(pinned) { tab in
                                Button { model.selectTab(tab) } label: {
                                    VStack(spacing: 5) {
                                        FaviconView(
                                            url: tab.url,
                                            explicitImage: tab.faviconImage,
                                            fallbackSymbol: tab.mode.sfSymbol,
                                            size: 18,
                                            allowThirdPartyFallback: tab.mode != .parrotMax
                                        )
                                        Text(tab.title)
                                            .font(.caption2)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(8)
                                    .background(
                                        tab.id == model.activeTabID ? modeTint.opacity(0.2) : Color.primary.opacity(0.05),
                                        in: RoundedRectangle(cornerRadius: 10)
                                    )
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button("Unpin Tab") { model.togglePin(tab) }
                                    if let tabURL = tab.url {
                                        sendTabContextMenuItem(url: tabURL, title: tab.title)
                                    }
                                    Button("Close Tab", role: .destructive) { model.closeTab(tab) }
                                }
                            }
                        }
                        .padding(.horizontal, 10)
                    }

                    Text("Tabs")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 12)
                        .padding(.top, 8)

                    ForEach(model.workspaceTabs.filter { !$0.isPinned }) { tab in
                        sidebarTabRow(tab: tab, modeTint: modeTint)
                    }
                }
                .padding(.bottom, 12)
            }

            Divider()

            HStack(spacing: 8) {
                Button {
                    _ = model.createTab(mode: model.activeMode, url: nil, select: true)
                } label: {
                    Label("New Tab", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(modeTint.opacity(0.16), in: RoundedRectangle(cornerRadius: 9))
                        .foregroundStyle(modeTint)
                }
                .buttonStyle(.plain)

                Button { model.activeSheet = .settings } label: {
                    Image(systemName: "gearshape")
                        .padding(8)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(.plain)
            }
            .padding(10)
        }
        .background(chromeBg)
    }

    private func sidebarTabRow(tab: BrowserTab, modeTint: Color) -> some View {
        let isActive = tab.id == model.activeTabID
        return HStack(spacing: 9) {
            FaviconView(
                url: tab.url,
                explicitImage: tab.faviconImage,
                fallbackSymbol: tab.mode.sfSymbol,
                size: 16,
                allowThirdPartyFallback: tab.mode != .parrotMax
            )
            VStack(alignment: .leading, spacing: 1) {
                Text(tab.title)
                    .font(.subheadline.weight(isActive ? .semibold : .regular))
                    .lineLimit(1)
                if let url = tab.url {
                    Text(URLResolver.displayHost(for: url))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            Button { model.closeTab(tab) } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            isActive ? modeTint.opacity(0.16) : Color.clear,
            in: RoundedRectangle(cornerRadius: 9)
        )
        .padding(.horizontal, 8)
        .contentShape(Rectangle())
        .onTapGesture {
            model.selectTab(tab)
        }
        .contextMenu {
            Button(tab.isPinned ? "Unpin Tab" : "Pin Tab") { model.togglePin(tab) }
            if let tabURL = tab.url {
                sendTabContextMenuItem(url: tabURL, title: tab.title)
            }
            Button("Open in Split View") {
                model.splitSecondaryTabID = tab.id
                model.isSplitViewActive = true
            }
            Button("Close Tab", role: .destructive) { model.closeTab(tab) }
        }
    }

    @ViewBuilder
    private func sendTabContextMenuItem(url: URL, title: String) -> some View {
        let devices = model.sendTabService.allDevices
        if !devices.isEmpty {
            Menu {
                ForEach(devices) { device in
                    Button {
                        model.sendItemToDevice(url: url, title: title, device: device)
                    } label: {
                        Label(device.name, systemImage: device.sfSymbol)
                    }
                }
                Divider()
                Button {
                    model.presentSendTabSheet(url: url, title: title)
                } label: {
                    Label("All Devices & Pair...", systemImage: "wifi")
                }
            } label: {
                Label("Send Tab to Device", systemImage: "paperplane")
            }
        } else {
            Button {
                model.presentSendTabSheet(url: url, title: title)
            } label: {
                Label("Send Tab to Device", systemImage: "paperplane")
            }
        }
    }

    // MARK: - Split View Workspace

    private func webWorkspaceArea(modeTint: Color, topChromeInset: CGFloat) -> some View {
        GeometryReader { geo in
            if model.isSplitViewActive, let primary = model.activeTab, let secondary = model.secondaryTab {
                let dividerWidth: CGFloat = 10
                let available = max(geo.size.width - dividerWidth, 200)
                let leftWidth = available * model.splitRatio
                let rightWidth = available - leftWidth

                HStack(spacing: 0) {
                    WebPaneView(tab: primary, model: model, settings: settings, isPrimary: true, topChromeInset: topChromeInset)
                        .frame(width: leftWidth)

                    ZStack {
                        Rectangle().fill(Color.primary.opacity(0.06))
                        Capsule()
                            .fill(modeTint.opacity(0.7))
                            .frame(width: 4, height: 40)
                    }
                    .frame(width: dividerWidth)
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                let nextRatio = (leftWidth + value.translation.width) / available
                                model.splitRatio = min(max(nextRatio, 0.25), 0.75)
                            }
                    )

                    WebPaneView(tab: secondary, model: model, settings: settings, isPrimary: false, topChromeInset: topChromeInset)
                        .frame(width: rightWidth)
                }
            } else if let primary = model.activeTab {
                WebPaneView(tab: primary, model: model, settings: settings, isPrimary: true, topChromeInset: topChromeInset)
            }
        }
    }
}

struct TabReorderDropDelegate: DropDelegate {
    let targetTabID: UUID
    @Binding var draggedTabID: UUID?
    let onMove: (UUID, UUID) -> Void

    func dropEntered(info: DropInfo) {
        guard let dragged = draggedTabID, dragged != targetTabID else { return }
        onMove(dragged, targetTabID)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggedTabID = nil
        return true
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }
}
