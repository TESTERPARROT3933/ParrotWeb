import SwiftUI
import UniformTypeIdentifiers

struct TabSwitcherView: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var settings: BrowserSettings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedMode: BrowsingMode = .normal
    @State private var isShowingSyncedTab: Bool = false
    @State private var syncedDeviceTabs: [(device: DiscoveredDevice, tabs: [SyncedTabItem])] = []
    @State private var isLoadingSyncedTabs: Bool = false
    @State private var draggedTabID: UUID?
    @State private var showingNewGroupAlert: Bool = false
    @State private var newGroupName: String = ""
    @State private var pendingGroupTabID: UUID?
    @State private var searchQuery: String = ""
    @State private var isSearching: Bool = false
    @State private var confirmCloseAll: Bool = false

    private var isCompact: Bool {
        horizontalSizeClass != .regular
    }

    private var filteredTabs: [BrowserTab] {
        model.tabs.filter { tab in
            guard tab.mode == selectedMode else { return false }
            if !searchQuery.isEmpty {
                let q = searchQuery.lowercased()
                return tab.title.lowercased().contains(q)
                    || (tab.url?.absoluteString.lowercased().contains(q) ?? false)
            }
            return true
        }
    }

    private var normalTabCount: Int {
        model.tabs.filter { $0.mode == .normal }.count
    }

    private var activeAccent: Color {
        ThemePalette.modeTint(for: selectedMode, accent: settings.accentColor)
    }

    var body: some View {
        ZStack {
            backdropColor
                .ignoresSafeArea()

            VStack(spacing: 0) {
                if isCompact {
                    compactTopBar
                        .padding(.horizontal, 14)
                        .padding(.top, 10)
                        .padding(.bottom, 10)
                } else {
                    regularTopBar
                        .padding(.horizontal, 18)
                        .padding(.top, 12)
                        .padding(.bottom, 14)
                }

                if isSearching {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                        TextField("Search tabs", text: $searchQuery)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        if !searchQuery.isEmpty {
                            Button { searchQuery = "" } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .liquidGlassCapsule(tint: activeAccent, tintOpacity: 0.06)
                    .frame(maxWidth: 420)
                    .padding(.horizontal, isCompact ? 14 : 18)
                    .padding(.bottom, 10)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                if isShowingSyncedTab {
                    syncedTabsContent
                } else if filteredTabs.isEmpty {
                    Spacer()
                    emptyState
                    Spacer()
                } else {
                    GeometryReader { geo in
                        let horizontalPadding: CGFloat = isCompact ? 14 : 20
                        let spacing: CGFloat = isCompact ? 12 : 16
                        let colCount: Int = {
                            if isCompact { return 2 }
                            return geo.size.width >= 900 ? 4 : 3
                        }()
                        let totalSpacing = spacing * CGFloat(colCount - 1) + (horizontalPadding * 2)
                        let cardWidth = max(120, floor((geo.size.width - totalSpacing) / CGFloat(colCount)))
                        let previewHeight = isCompact
                            ? floor(cardWidth * 1.05)
                            : floor(cardWidth * 0.64)
                        let gridCols = Array(repeating: GridItem(.fixed(cardWidth), spacing: spacing, alignment: .top), count: colCount)

                        ScrollView {
                            LazyVGrid(columns: gridCols, spacing: spacing) {
                                ForEach(filteredTabs) { tab in
                                    tabCard(tab, width: cardWidth, previewHeight: previewHeight)
                                }
                            }
                            .padding(.horizontal, horizontalPadding)
                            .padding(.top, 6)
                            .padding(.bottom, isCompact ? 20 : 28)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .layoutPriority(1)
                }

                if !isShowingSyncedTab && !model.recentlyClosed.isEmpty && selectedMode == .normal {
                    recentlyClosedStrip
                        .fixedSize(horizontal: false, vertical: true)
                }

                if isCompact {
                    compactBottomBar
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 12)
                }
            }
        }
        .onAppear {
            selectedMode = model.activeMode
            model.activeTab?.captureSnapshot()
        }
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
        .confirmationDialog(
            "Close all \(selectedMode.title) tabs?",
            isPresented: $confirmCloseAll,
            titleVisibility: .visible
        ) {
            Button("Close All \(filteredTabs.count) Tabs", role: .destructive) {
                model.closeAllTabs(in: selectedMode)
            }
            if !model.recentlyClosed.isEmpty {
                Button("Reopen Last Closed Tab") {
                    model.reopenLastClosedTab()
                    dismiss()
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var backdropColor: Color {
        switch selectedMode {
        case .normal:
            return colorScheme == .dark ? Color(hex: "#15141A") : Color(hex: "#EEF1F5")
        case .incognito:
            return Color(hex: "#161124")
        case .parrotMax:
            return Color(hex: "#0A1914")
        }
    }

    // MARK: - Compact (iPhone / Mobile) Top & Bottom Bars

    private var compactTopBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                modePillSegment(mode: .normal, label: nil, countBadge: normalTabCount)
                modePillSegment(mode: .incognito, label: "Private", countBadge: nil)
                modePillSegment(mode: .parrotMax, label: "Parrot", countBadge: nil)
                syncedPillSegment
            }
            .padding(3)
            .frame(maxWidth: .infinity)
            .liquidGlassCapsule(tint: activeAccent, tintOpacity: 0.05)

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isSearching.toggle()
                    if !isSearching { searchQuery = "" }
                }
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(isSearching ? activeAccent : .primary)
                    .frame(width: 38, height: 38)
                    .liquidGlassCapsule(tint: isSearching ? activeAccent : .clear, tintOpacity: isSearching ? 0.14 : 0.04)
            }
            .buttonStyle(.plain)
        }
    }

    private var compactBottomBar: some View {
        HStack(spacing: 12) {
            Button {
                confirmCloseAll = true
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .liquidGlassCapsule()
            }
            .buttonStyle(.plain)
            .disabled(filteredTabs.isEmpty && model.recentlyClosed.isEmpty)

            Spacer()

            Button {
                _ = model.createTab(mode: selectedMode, url: nil, select: true)
                dismiss()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .semibold))
                    Text("New Tab")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(.primary)
                .padding(.horizontal, 20)
                .frame(height: 44)
                .liquidGlassCapsule(tint: activeAccent, tintOpacity: 0.08)
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                dismiss()
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(activeAccent, in: Circle())
                    .shadow(color: activeAccent.opacity(0.35), radius: 8, y: 2)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Regular (iPad) Top Bar

    private var regularTopBar: some View {
        LiquidGlassGroup(spacing: 10) {
        HStack(spacing: 10) {
            Button {
                confirmCloseAll = true
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: 38, height: 38)
                    .liquidGlassCapsule()
            }
            .buttonStyle(.plain)
            .disabled(filteredTabs.isEmpty && model.recentlyClosed.isEmpty)

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isSearching.toggle()
                    if !isSearching { searchQuery = "" }
                }
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(isSearching ? activeAccent : .primary)
                    .frame(width: 38, height: 38)
                    .liquidGlassCapsule(tint: isSearching ? activeAccent : .clear, tintOpacity: isSearching ? 0.14 : 0.04)
            }
            .buttonStyle(.plain)

            Spacer(minLength: 8)

            HStack(spacing: 4) {
                modePillSegment(mode: .normal, label: nil, countBadge: normalTabCount)
                modePillSegment(mode: .incognito, label: "Private", countBadge: nil)
                modePillSegment(mode: .parrotMax, label: "Parrot", countBadge: nil)
                syncedPillSegment
            }
            .padding(4)
            .liquidGlassCapsule(tint: activeAccent, tintOpacity: 0.05)

            Spacer(minLength: 8)

            Button {
                _ = model.createTab(mode: selectedMode, url: nil, select: true)
                dismiss()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 38, height: 38)
                    .liquidGlassCapsule()
            }
            .buttonStyle(.plain)

            Button {
                dismiss()
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(activeAccent, in: Circle())
                    .shadow(color: activeAccent.opacity(0.35), radius: 8, y: 2)
            }
            .buttonStyle(.plain)
        }
        }
    }

    private var syncedPillSegment: some View {
        Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                isShowingSyncedTab = true
            }
            refreshSyncedTabs()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isShowingSyncedTab ? settings.accentColor : .secondary)
                Text("Sync")
                    .font(.system(size: isCompact ? 12 : 13, weight: isShowingSyncedTab ? .semibold : .medium))
                    .foregroundStyle(isShowingSyncedTab ? .primary : .secondary)
                    .lineLimit(1)
            }
            .frame(minWidth: isCompact ? 0 : 84, maxWidth: isCompact ? .infinity : nil, minHeight: 32)
            .padding(.horizontal, isCompact ? 6 : 10)
            .background {
                if isShowingSyncedTab {
                    Capsule()
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.1))
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func refreshSyncedTabs() {
        isLoadingSyncedTabs = true
        Task {
            var results: [(device: DiscoveredDevice, tabs: [SyncedTabItem])] = []
            for dev in model.sendTabService.allDevices {
                if let resp = await model.sendTabService.fetchTabsSnapshot(from: dev),
                   let tabs = resp.tabs {
                    results.append((dev, tabs))
                }
            }
            syncedDeviceTabs = results
            isLoadingSyncedTabs = false
        }
    }

    private var syncedTabsContent: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack {
                    Text("Synced Tabs (Same Wi-Fi)")
                        .font(.headline)
                    Spacer()
                    Button {
                        refreshSyncedTabs()
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                if isLoadingSyncedTabs {
                    ProgressView("Checking nearby ParrotWeb devices...")
                        .padding(.top, 40)
                } else if syncedDeviceTabs.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "laptopcomputer.and.ipad")
                            .font(.system(size: 38, weight: .light))
                            .foregroundStyle(.secondary)
                        Text("No Synced Tabs Yet")
                            .font(.headline)
                        Text("Open ParrotWeb on your PC on the same Wi-Fi (paired via Send Tab) to view and open your PC's live tabs here.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 340)
                    }
                    .padding(.top, 48)
                } else {
                    ForEach(syncedDeviceTabs, id: \.device.id) { entry in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Image(systemName: entry.device.sfSymbol)
                                    .foregroundStyle(settings.accentColor)
                                Text(entry.device.name)
                                    .font(.subheadline.weight(.semibold))
                                Text("(\(entry.tabs.count))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                if !entry.tabs.isEmpty {
                                    Button("Open All") {
                                        for t in entry.tabs.prefix(15) {
                                            if let u = URL(string: t.url) {
                                                _ = model.createTab(mode: .normal, url: u, select: false)
                                            }
                                        }
                                        dismiss()
                                    }
                                    .font(.caption.weight(.semibold))
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                            }

                            if entry.tabs.isEmpty {
                                Text("No open web tabs on this device.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                ForEach(entry.tabs) { t in
                                    Button {
                                        if let u = URL(string: t.url) {
                                            _ = model.createTab(mode: .normal, url: u, select: true)
                                            dismiss()
                                        }
                                    } label: {
                                        HStack(spacing: 10) {
                                            FaviconView(url: URL(string: t.url), fallbackSymbol: "globe", size: 18)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(t.title)
                                                    .font(.subheadline.weight(.medium))
                                                    .foregroundStyle(.primary)
                                                    .lineLimit(1)
                                                Text(t.url)
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }
                                            Spacer()
                                            if let gName = t.groupName, !gName.isEmpty {
                                                Text(gName)
                                                    .font(.caption2.weight(.semibold))
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(Color(hex: t.groupColor ?? "#3B82F6").opacity(0.2), in: Capsule())
                                            }
                                        }
                                        .padding(10)
                                        .liquidGlass(cornerRadius: 12, tint: settings.accentColor, tintOpacity: 0.04)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(14)
                        .liquidGlass(cornerRadius: 18, tint: settings.accentColor, tintOpacity: 0.05)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
    }

    private func modePillSegment(mode: BrowsingMode, label: String?, countBadge: Int?) -> some View {
        let isSelected = !isShowingSyncedTab && selectedMode == mode
        let tint = ThemePalette.modeTint(for: mode, accent: settings.accentColor)
        return Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                isShowingSyncedTab = false
                selectedMode = mode
            }
        } label: {
            HStack(spacing: 4) {
                if let countBadge {
                    ZStack {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(isSelected ? Color.primary : Color.secondary, lineWidth: 1.4)
                            .frame(width: 20, height: 18)
                        Text("\(countBadge)")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                    }
                } else {
                    Image(systemName: mode.sfSymbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isSelected ? tint : .secondary)
                    if let label {
                        Text(label)
                            .font(.system(size: isCompact ? 12 : 13, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? .primary : .secondary)
                            .lineLimit(1)
                    }
                }
            }
            .frame(minWidth: isCompact ? 0 : 88, maxWidth: isCompact ? .infinity : nil, minHeight: 32)
            .padding(.horizontal, isCompact ? 6 : 10)
            .background {
                if isSelected {
                    Capsule()
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.1))
                }
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Strict Uniform-Size Tab Card

    private func tabCard(_ tab: BrowserTab, width: CGFloat, previewHeight: CGFloat) -> some View {
        let isActive = tab.id == model.activeTabID
        let tint = ThemePalette.modeTint(for: tab.mode, accent: settings.accentColor)
        let headerHeight: CGFloat = 38

        return VStack(spacing: 0) {
            // Fixed-height Card Header: Favicon + Title + Close X
            HStack(spacing: 7) {
                if tab.url == nil {
                    Image("ParrotLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 15, height: 15)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                } else {
                    FaviconView(
                        url: tab.url,
                        explicitImage: tab.faviconImage,
                        fallbackSymbol: tab.mode.sfSymbol,
                        size: 15,
                        allowThirdPartyFallback: tab.mode != .parrotMax
                    )
                }

                Text(tab.url == nil ? "Start Page" : tab.title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 4)

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        model.closeTab(tab)
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .frame(width: width, height: headerHeight)
            .background(colorScheme == .dark ? Color(hex: "#1F1E25") : Color(uiColor: .secondarySystemGroupedBackground))

            // Fixed-size Preview via .overlay so scaledToFill() NEVER alters card dimensions!
            Color(uiColor: .tertiarySystemGroupedBackground)
                .frame(width: width, height: previewHeight)
                .overlay {
                    if let img = tab.snapshotImage, tab.url != nil {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                    } else {
                        newTabMiniPreview(for: tab, tint: tint)
                    }
                }
                .clipped()
        }
        .frame(width: width, height: headerHeight + previewHeight)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    isActive
                        ? LinearGradient(
                            colors: [tint, tint.opacity(0.65), Color.white.opacity(0.75)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        : LinearGradient(
                            colors: [Color.white.opacity(0.16), Color.white.opacity(0.05)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                    lineWidth: isActive ? 2.5 : 0.8
                )
        )
        .shadow(color: isActive ? tint.opacity(0.28) : Color.black.opacity(0.18), radius: isActive ? 10 : 5, y: 3)
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onTapGesture {
            model.selectTab(tab)
            dismiss()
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
            let workspaceGroups = model.tabGroups.filter { $0.workspaceID == model.activeWorkspaceID }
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
            Button(tab.isPinned ? "Unpin Tab" : "Pin Tab") { model.togglePin(tab) }
            if let tabURL = tab.url {
                let devices = model.sendTabService.allDevices
                if !devices.isEmpty {
                    Menu {
                        ForEach(devices) { device in
                            Button {
                                model.sendItemToDevice(url: tabURL, title: tab.title, device: device)
                            } label: {
                                Label(device.name, systemImage: device.sfSymbol)
                            }
                        }
                        Divider()
                        Button {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                model.presentSendTabSheet(url: tabURL, title: tab.title)
                            }
                        } label: {
                            Label("All Devices & Pair...", systemImage: "wifi")
                        }
                    } label: {
                        Label("Send Tab to Device", systemImage: "paperplane")
                    }
                } else {
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            model.presentSendTabSheet(url: tabURL, title: tab.title)
                        }
                    } label: {
                        Label("Send Tab to Device", systemImage: "paperplane")
                    }
                }
            }
            if !isCompact {
                Button("Open in Split View") {
                    model.splitSecondaryTabID = tab.id
                    model.isSplitViewActive = true
                    dismiss()
                }
            }
            Button("Close Tab", role: .destructive) { model.closeTab(tab) }
        }
    }

    private func newTabMiniPreview(for tab: BrowserTab, tint: Color) -> some View {
        ZStack {
            if tab.mode == .normal, let custom = settings.cachedCustomWallpaper {
                Image(uiImage: custom)
                    .resizable()
                    .scaledToFill()
                    .overlay(Color.black.opacity(settings.wallpaperDimAmount))
            } else {
                LinearGradient(
                    colors: tab.mode == .normal
                        ? settings.wallpaperPreset.gradientColors
                        : (tab.mode == .incognito
                            ? [Color(hex: "#191326"), Color(hex: "#251A3B")]
                            : [Color(hex: "#081C15"), Color(hex: "#103528")]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

            VStack(spacing: 8) {
                if tab.url == nil {
                    Image("ParrotLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 26, height: 26)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    HStack(spacing: 5) {
                        ForEach(settings.quickDials.prefix(4)) { item in
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.white.opacity(0.18))
                                .frame(width: 22, height: 22)
                                .overlay(
                                    FaviconView(url: URL(string: item.urlString), fallbackSymbol: item.sfSymbol, size: 12)
                                )
                        }
                    }
                } else {
                    FaviconView(
                        url: tab.url,
                        explicitImage: tab.faviconImage,
                        fallbackSymbol: tab.mode.sfSymbol,
                        size: 26,
                        allowThirdPartyFallback: tab.mode != .parrotMax
                    )
                    Text(URLResolver.displayHost(for: tab.url))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.white.opacity(0.82))
                        .lineLimit(1)
                }
            }
            .padding(8)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: selectedMode.sfSymbol)
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(activeAccent)
            Text("No \(selectedMode.title) Tabs")
                .font(.headline)
            Button {
                _ = model.createTab(mode: selectedMode, url: nil, select: true)
                dismiss()
            } label: {
                Label("New \(selectedMode.shortTitle) Tab", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .tint(activeAccent)
        }
    }

    private var recentlyClosedStrip: some View {
        VStack(spacing: 0) {
            Divider().opacity(0.35)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Label("Recently Closed:", systemImage: "clock.arrow.circlepath")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ForEach(model.recentlyClosed.prefix(5)) { record in
                        Button {
                            if let url = URL(string: record.urlString) {
                                _ = model.createTab(mode: record.mode, url: url, select: true)
                                dismiss()
                            }
                        } label: {
                            HStack(spacing: 5) {
                                FaviconView(url: URL(string: record.urlString), fallbackSymbol: "globe", size: 12)
                                Text(record.title)
                                    .font(.caption)
                                    .lineLimit(1)
                                    .frame(maxWidth: 130, alignment: .leading)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .liquidGlassCapsule()
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .frame(height: 50)
        }
    }
}
