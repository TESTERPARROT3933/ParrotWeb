import SwiftUI

struct IPadBrowserShell: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var settings: BrowserSettings
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isOmniboxFocused: Bool

    var body: some View {
        let mode = model.activeMode
        let modeTint = ThemePalette.modeTint(for: mode, accent: settings.accentColor)
        let chromeBg = ThemePalette.chromeBackground(for: mode, colorScheme: colorScheme, highContrast: settings.highContrast)

        VStack(spacing: 0) {
            if settings.tabBarStyle == .horizontal {
                horizontalTabStrip(modeTint: modeTint, chromeBg: chromeBg)
            }

            topOmniboxBar(mode: mode, modeTint: modeTint, chromeBg: chromeBg)

            if let tab = model.activeTab, tab.isLoading {
                ProgressView(value: tab.estimatedProgress)
                    .progressViewStyle(.linear)
                    .tint(modeTint)
                    .frame(height: 2)
            }

            HStack(spacing: 0) {
                if settings.tabBarStyle == .sidebar && model.isSidebarVisible {
                    verticalSidebar(modeTint: modeTint, chromeBg: chromeBg)
                        .frame(width: 256)
                    Divider()
                }

                webWorkspaceArea(modeTint: modeTint)

                if model.isSidePanelOpen {
                    Divider()
                    SidePanelView(model: model)
                        .frame(width: 320)
                }
            }
        }
        .background(chromeBg.ignoresSafeArea())
        .onChange(of: model.shouldFocusOmnibox) { _, shouldFocus in
            if shouldFocus {
                isOmniboxFocused = true
                model.shouldFocusOmnibox = false
            }
        }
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
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 6) {
                Button {
                    model.activeTab?.goBack()
                } label: {
                    Image(systemName: ThemePalette.backSymbol(isRTL: settings.isRTL))
                }
                .disabled(!(model.activeTab?.canGoBack ?? false))

                Button {
                    model.activeTab?.goForward()
                } label: {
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
            .buttonStyle(.plain)

            // Mode menu pill
            Menu {
                Button {
                    _ = model.createTab(mode: .normal, url: nil, select: true)
                } label: {
                    Label("New Normal Tab", systemImage: BrowsingMode.normal.sfSymbol)
                }
                Button {
                    _ = model.createTab(mode: .incognito, url: nil, select: true)
                } label: {
                    Label("New Incognito Tab", systemImage: BrowsingMode.incognito.sfSymbol)
                }
                Button {
                    _ = model.createTab(mode: .parrotMax, url: nil, select: true)
                } label: {
                    Label("New Parrot Mode Tab", systemImage: BrowsingMode.parrotMax.sfSymbol)
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: mode.sfSymbol)
                    Text(mode.shortTitle)
                        .font(.caption.weight(.semibold))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(modeTint.opacity(0.18), in: Capsule())
                .foregroundStyle(modeTint)
            }

            // Address Bar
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

                if !model.omniboxText.isEmpty && isOmniboxFocused {
                    Button {
                        model.omniboxText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                // Inline quick actions
                Button {
                    model.activeSheet = .readerOptions
                } label: {
                    Image(systemName: "doc.plaintext")
                        .foregroundStyle(model.activeTab?.readerModeEnabled == true ? modeTint : .secondary)
                }
                .buttonStyle(.plain)

                Button {
                    model.activeSheet = .translate
                } label: {
                    Image(systemName: "character.bubble")
                        .foregroundStyle(model.activeTab?.isTranslated == true ? modeTint : .secondary)
                }
                .buttonStyle(.plain)

                Button {
                    model.toggleBookmarkForActiveTab()
                } label: {
                    Image(systemName: model.isBookmarked(model.activeTab?.url) ? "star.fill" : "star")
                        .foregroundStyle(model.isBookmarked(model.activeTab?.url) ? modeTint : .secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(ThemePalette.omniboxBackground(for: mode, colorScheme: colorScheme), in: RoundedRectangle(cornerRadius: 12))

            // Right utility actions
            HStack(spacing: 12) {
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
                    model.activeSheet = .commandPalette
                } label: {
                    Image(systemName: "magnifyingglass")
                }

                Button {
                    model.activeSheet = .bookmarksHistory
                } label: {
                    Image(systemName: "book")
                }

                Button {
                    model.activeSheet = .downloads
                } label: {
                    Image(systemName: "arrow.down.circle")
                }

                Button {
                    model.activeSheet = .pageMenu
                } label: {
                    Image(systemName: "ellipsis.circle")
                }

                Button {
                    model.activeSheet = .settings
                } label: {
                    Image(systemName: "gearshape")
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(chromeBg)
    }

    // MARK: - Horizontal Tab Strip

    private func horizontalTabStrip(modeTint: Color, chromeBg: Color) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(model.workspaceTabs) { tab in
                    let isActive = tab.id == model.activeTabID
                    HStack(spacing: 6) {
                        Image(systemName: tab.mode.sfSymbol)
                            .font(.caption2)
                            .foregroundStyle(ThemePalette.modeTint(for: tab.mode, accent: settings.accentColor))
                        Text(tab.title)
                            .font(.caption.weight(isActive ? .semibold : .regular))
                            .lineLimit(1)
                            .frame(maxWidth: 140, alignment: .leading)
                        if !tab.isPinned {
                            Button {
                                model.closeTab(tab)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        isActive ? modeTint.opacity(0.2) : Color.primary.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 8)
                    )
                    .onTapGesture {
                        model.selectTab(tab)
                    }
                }

                Button {
                    _ = model.createTab(mode: model.activeMode, url: nil, select: true)
                } label: {
                    Image(systemName: "plus")
                        .padding(6)
                        .background(Color.primary.opacity(0.08), in: Circle())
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
            // Workspaces strip
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(model.workspaces) { ws in
                        let isSelected = ws.id == model.activeWorkspaceID
                        Button {
                            model.switchWorkspace(ws)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: ws.sfSymbol)
                                Text(ws.name)
                            }
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                isSelected ? Color(hex: ws.accentHex).opacity(0.22) : Color.primary.opacity(0.06),
                                in: Capsule()
                            )
                            .foregroundStyle(isSelected ? Color(hex: ws.accentHex) : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    let pinned = model.workspaceTabs.filter { $0.isPinned }
                    if !pinned.isEmpty {
                        Text("Pinned")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.top, 6)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 6)], spacing: 6) {
                            ForEach(pinned) { tab in
                                Button {
                                    model.selectTab(tab)
                                } label: {
                                    VStack(spacing: 4) {
                                        Image(systemName: tab.mode.sfSymbol)
                                        Text(tab.title)
                                            .font(.caption2)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(8)
                                    .background(
                                        tab.id == model.activeTabID ? modeTint.opacity(0.2) : Color.primary.opacity(0.06),
                                        in: RoundedRectangle(cornerRadius: 8)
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
                        .padding(.horizontal, 10)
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
                    _ = model.createTab(mode: .normal, url: nil, select: true)
                } label: {
                    Label("New Tab", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(modeTint.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
                        .foregroundStyle(modeTint)
                }
                .buttonStyle(.plain)

                Button {
                    model.activeSheet = .tabSwitcher
                } label: {
                    Image(systemName: "square.grid.2x2")
                        .padding(8)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
            .padding(10)
        }
        .background(chromeBg)
    }

    private func sidebarTabRow(tab: BrowserTab, modeTint: Color) -> some View {
        let isActive = tab.id == model.activeTabID
        return HStack(spacing: 8) {
            Image(systemName: tab.mode.sfSymbol)
                .font(.caption)
                .foregroundStyle(ThemePalette.modeTint(for: tab.mode, accent: settings.accentColor))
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
            Button {
                model.closeTab(tab)
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            isActive ? modeTint.opacity(0.18) : Color.clear,
            in: RoundedRectangle(cornerRadius: 8)
        )
        .padding(.horizontal, 6)
        .contentShape(Rectangle())
        .onTapGesture {
            model.selectTab(tab)
        }
        .contextMenu {
            Button(tab.isPinned ? "Unpin Tab" : "Pin Tab") { model.togglePin(tab) }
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
                        Rectangle().fill(Color.primary.opacity(0.08))
                        Capsule()
                            .fill(modeTint.opacity(0.7))
                            .frame(width: 4, height: 42)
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
