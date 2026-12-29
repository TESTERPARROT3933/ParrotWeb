import SwiftUI

struct IPadBrowserShell: View {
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
            // Top toolbar container pinned strictly inside safeAreaLayoutGuide with clipsToBounds (.clipped())
            // so the tab strip NEVER overlaps the iPadOS status bar clock/battery mid-animation.
            VStack(spacing: 0) {
                if settings.tabBarStyle == .horizontal {
                    horizontalTabStrip(modeTint: modeTint, chromeBg: chromeBg)
                        .opacity(isCollapsed ? 0 : 1)
                        .animation(settings.reducedMotion ? nil : .easeOut(duration: 0.14), value: isCollapsed)
                        .offset(y: isCollapsed ? -36 : 0)
                        .frame(height: isCollapsed ? 0 : nil, alignment: .bottom)
                        .clipped()
                }

                if isCollapsed, let tab = model.activeTab {
                    collapsedDomainBar(tab: tab, mode: mode, modeTint: modeTint, chromeBg: chromeBg)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                } else {
                    topOmniboxBar(mode: mode, modeTint: modeTint, chromeBg: chromeBg)
                        .transition(.opacity)
                }
            }
            .background(chromeBg)
            .clipped()
            .animation(settings.reducedMotion ? nil : .easeInOut(duration: 0.24), value: isCollapsed)

            if let tab = model.activeTab, tab.isLoading {
                ProgressView(value: tab.estimatedProgress)
                    .progressViewStyle(.linear)
                    .tint(modeTint)
                    .frame(height: 2)
            }

            HStack(spacing: 0) {
                if !isCollapsed && settings.tabBarStyle == .sidebar && model.isSidebarVisible {
                    verticalSidebar(modeTint: modeTint, chromeBg: chromeBg)
                        .frame(width: 248)
                    Divider()
                }

                webWorkspaceArea(modeTint: modeTint)

                if !isCollapsed && model.isSidePanelOpen {
                    Divider()
                    SidePanelView(model: model)
                        .frame(width: 312)
                }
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

    // MARK: - Firefox-Style Safe-Area Collapsed Domain Pill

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
                        .foregroundStyle(.primary.opacity(0.92))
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

    // MARK: - Top Omnibox Bar

    private func topOmniboxBar(mode: BrowsingMode, modeTint: Color, chromeBg: Color) -> some View {
        HStack(spacing: 10) {
            if settings.tabBarStyle == .sidebar {
                Button {
                    withAnimation(settings.reducedMotion ? nil : .easeInOut(duration: 0.2)) {
                        model.isSidebarVisible.toggle()
                    }
                } label: {
                    Image(systemName: "sidebar.leading")
                        .font(.system(size: 16, weight: .medium))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 10) {
                Button { model.activeTab?.goBack() } label: {
                    Image(systemName: ThemePalette.backSymbol(isRTL: settings.isRTL))
                }
                .disabled(!(model.activeTab?.canGoBack ?? false))

                Button { model.activeTab?.goForward() } label: {
                    Image(systemName: ThemePalette.forwardSymbol(isRTL: settings.isRTL))
                }
                .disabled(!(model.activeTab?.canGoForward ?? false))

                Button {
                    if model.activeTab?.isLoading == true {
                        model.activeTab?.stopLoading()
                    } else {
                        model.activeTab?.reload()
                    }
                } label: {
                    Image(systemName: model.activeTab?.isLoading == true ? "xmark" : "arrow.clockwise")
                }
            }
            .font(.system(size: 15, weight: .medium))
            .buttonStyle(.plain)

            // Mode switcher pill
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
                HStack(spacing: 4) {
                    Image(systemName: mode.sfSymbol)
                    if mode != .normal {
                        Text(mode.shortTitle)
                            .font(.caption.weight(.semibold))
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(modeTint.opacity(0.16), in: Capsule())
                .foregroundStyle(modeTint)
            }

            // Clean centered omnibox with Paste & Go
            HStack(spacing: 8) {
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
                    Button { model.toggleBookmarkForActiveTab() } label: {
                        Image(systemName: model.isBookmarked(model.activeTab?.url) ? "star.fill" : "star")
                            .font(.system(size: 14))
                            .foregroundStyle(model.isBookmarked(model.activeTab?.url) ? modeTint : .secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Color.primary.opacity(isOmniboxFocused ? 0.25 : 0.08), lineWidth: 1))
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

            // Streamlined right actions
            HStack(spacing: 12) {
                Button {
                    model.activeSheet = .sendTab
                } label: {
                    Image(systemName: "paperplane")
                }

                Button {
                    model.toggleSplitView()
                } label: {
                    Image(systemName: "rectangle.split.2x1")
                        .foregroundStyle(model.isSplitViewActive ? modeTint : .primary)
                }

                Button {
                    withAnimation(settings.reducedMotion ? nil : .easeInOut(duration: 0.2)) {
                        model.isSidePanelOpen.toggle()
                    }
                } label: {
                    Image(systemName: "sidebar.trailing")
                        .foregroundStyle(model.isSidePanelOpen ? modeTint : .primary)
                }

                Button {
                    model.activeTab?.captureSnapshot()
                    model.activeSheet = .tabSwitcher
                } label: {
                    Image(systemName: "square.grid.2x2")
                }

                Button {
                    model.activeSheet = .pageMenu
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
            .font(.system(size: 16, weight: .medium))
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(chromeBg)
    }

    // MARK: - Horizontal Tab Strip

    private func horizontalTabStrip(modeTint: Color, chromeBg: Color) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(model.workspaceTabs) { tab in
                    let isActive = tab.id == model.activeTabID
                    HStack(spacing: 6) {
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
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        isActive ? modeTint.opacity(0.18) : Color.primary.opacity(0.05),
                        in: RoundedRectangle(cornerRadius: 9)
                    )
                    .onTapGesture {
                        model.selectTab(tab)
                    }
                }

                Button {
                    _ = model.createTab(mode: model.activeMode, url: nil, select: true)
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.semibold))
                        .padding(6)
                        .background(Color.primary.opacity(0.07), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.top, 6)
            .padding(.bottom, 2)
        }
        .background(chromeBg)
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
            Button("Send Tab to Device") {
                model.selectTab(tab)
                model.activeSheet = .sendTab
            }
            Button("Open in Split View") {
                model.splitSecondaryTabID = tab.id
                model.isSplitViewActive = true
            }
            Button("Close Tab", role: .destructive) { model.closeTab(tab) }
        }
    }

    // MARK: - Split View Workspace

    private func webWorkspaceArea(modeTint: Color) -> some View {
        GeometryReader { geo in
            if model.isSplitViewActive, let primary = model.activeTab, let secondary = model.secondaryTab {
                let dividerWidth: CGFloat = 10
                let available = max(geo.size.width - dividerWidth, 200)
                let leftWidth = available * model.splitRatio
                let rightWidth = available - leftWidth

                HStack(spacing: 0) {
                    WebPaneView(tab: primary, model: model, settings: settings, isPrimary: true)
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

                    WebPaneView(tab: secondary, model: model, settings: settings, isPrimary: false)
                        .frame(width: rightWidth)
                }
            } else if let primary = model.activeTab {
                WebPaneView(tab: primary, model: model, settings: settings, isPrimary: true)
            }
        }
    }
}
