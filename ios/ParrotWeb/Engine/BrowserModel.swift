import Combine
import Foundation
import SwiftUI
import UIKit
import WebKit

@MainActor
final class BrowserModel: ObservableObject {
    let settings: BrowserSettings
    let persistence: PersistenceStore
    let passwordVault: PasswordVaultStore
    let downloadManager: DownloadManager
    let sendTabService: SendTabService
    let accountStore: AccountStore

    @Published var tabs: [BrowserTab] = []
    @Published var activeTabID: UUID? {
        didSet { bindActiveTabUpdates() }
    }
    @Published var splitSecondaryTabID: UUID?
    @Published var splitRatio: CGFloat = 0.5
    @Published var isSplitViewActive: Bool = false

    @Published var workspaces: [Workspace] = []
    @Published var activeWorkspaceID: UUID
    @Published var tabGroups: [TabGroup] = []
    @Published var recentlyClosed: [ClosedTabRecord] = []

    @Published var bookmarks: [BookmarkItem] = []
    @Published var readingList: [ReadingListItem] = []
    @Published var history: [HistoryEntry] = []
    @Published var notes: [String: String] = [:]

    @Published var isSidebarVisible: Bool = true
    @Published var isSidePanelOpen: Bool = false
    @Published var sidePanelTab: SidePanelTab = .notes
    @Published var isFindBarVisible: Bool = false
    @Published var isFullscreenChromeHidden: Bool = false
    @Published var isTabSwitcherPresented: Bool = false
    @Published var omniboxText: String = ""
    @Published var shouldFocusOmnibox: Bool = false

    @Published var activeSheet: AppSheet?
    @Published var popupWebViews: [WKWebView] = []
    var activePopupWebView: WKWebView? { popupWebViews.last }
    @Published var tappedImageURL: URL?
    @Published var tappedImageAlt: String = ""
    @Published var jsAlert: JSAlertRequest?
    @Published var permissionPrompt: PermissionPromptRequest?
    @Published var shareItems: [Any]?
    @Published var toastMessage: String?

    private var incognitoDataStore: WKWebsiteDataStore = .nonPersistent()
    private var parrotMaxDataStore: WKWebsiteDataStore = .nonPersistent()
    private var standardRuleList: WKContentRuleList?
    private var strictRuleList: WKContentRuleList?
    private var cancellables: Set<AnyCancellable> = []
    private var activeTabCancellable: AnyCancellable?

    var activeTab: BrowserTab? {
        tabs.first(where: { $0.id == activeTabID }) ?? tabs.first
    }

    var secondaryTab: BrowserTab? {
        guard isSplitViewActive, let splitSecondaryTabID else { return nil }
        return tabs.first(where: { $0.id == splitSecondaryTabID })
    }

    var activeMode: BrowsingMode {
        activeTab?.mode ?? .normal
    }

    var workspaceTabs: [BrowserTab] {
        tabs.filter { $0.workspaceID == activeWorkspaceID }
    }

    var activeWorkspace: Workspace {
        workspaces.first(where: { $0.id == activeWorkspaceID }) ?? workspaces[0]
    }

    init(
        settings: BrowserSettings? = nil,
        persistence: PersistenceStore = PersistenceStore(),
        passwordVault: PasswordVaultStore? = nil,
        downloadManager: DownloadManager? = nil,
        sendTabService: SendTabService? = nil,
        accountStore: AccountStore? = nil
    ) {
        self.settings = settings ?? BrowserSettings()
        self.persistence = persistence
        self.passwordVault = passwordVault ?? PasswordVaultStore()
        self.downloadManager = downloadManager ?? DownloadManager()
        self.sendTabService = sendTabService ?? SendTabService()
        self.accountStore = accountStore ?? AccountStore()

        let defaultWorkspace = Workspace.makeDefault()
        self.workspaces = [defaultWorkspace]
        self.activeWorkspaceID = defaultWorkspace.id

        self.bookmarks = persistence.loadBookmarks()
        self.readingList = persistence.loadReadingList()
        self.history = persistence.loadHistory()
        self.notes = persistence.loadNotes()

        restoreSession()
        bindActiveTabUpdates()
        observeSettings()
        self.accountStore.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
        self.sendTabService.start()

        Task {
            await recompileContentBlockers()
        }
    }

    private func bindActiveTabUpdates() {
        activeTabCancellable?.cancel()
        activeTabCancellable = activeTab?.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
    }

    private func observeSettings() {
        settings.$adBlockEnabled
            .combineLatest(settings.$adBlockAllowlist)
            .dropFirst()
            .sink { [weak self] _, _ in
                Task { @MainActor in
                    await self?.recompileContentBlockers()
                }
            }
            .store(in: &cancellables)
    }

    func dataStore(for mode: BrowsingMode) -> WKWebsiteDataStore {
        switch mode {
        case .normal: return .default()
        case .incognito: return incognitoDataStore
        case .parrotMax: return parrotMaxDataStore
        }
    }

    func contentRuleList(for mode: BrowsingMode) -> WKContentRuleList? {
        switch mode {
        case .parrotMax:
            return strictRuleList
        case .normal, .incognito:
            return settings.adBlockEnabled ? standardRuleList : nil
        }
    }

    func recompileContentBlockers() async {
        standardRuleList = await ContentBlockerEngine.compileRuleList(strict: false, allowlist: settings.adBlockAllowlist)
        strictRuleList = await ContentBlockerEngine.compileRuleList(strict: true, allowlist: [])
        for tab in tabs {
            tab.updateContentRuleList(contentRuleList(for: tab.mode))
        }
    }

    // MARK: - Session Restore & Save

    private func restoreSession() {
        switch settings.startupBehavior {
        case .restoreSession:
            if let saved = persistence.loadSession() {
                if !saved.workspaces.isEmpty {
                    self.workspaces = saved.workspaces
                    self.activeWorkspaceID = saved.activeWorkspaceID ?? saved.workspaces[0].id
                }
                self.tabGroups = saved.tabGroups
                self.recentlyClosed = saved.recentlyClosed

                for item in saved.tabs {
                    let url = item.urlString.flatMap { URL(string: $0) }
                    let tab = makeTab(
                        id: item.id,
                        mode: .normal,
                        workspaceID: item.workspaceID,
                        url: url,
                        title: item.title,
                        isPinned: item.isPinned,
                        groupID: item.groupID,
                        zoomLevel: item.zoomLevel,
                        contentMode: item.contentMode
                    )
                    tabs.append(tab)
                }
                if let restoredActive = saved.activeTabID, tabs.contains(where: { $0.id == restoredActive }) {
                    activeTabID = restoredActive
                } else {
                    activeTabID = tabs.first?.id
                }
            }
            if tabs.isEmpty {
                _ = createTab(mode: settings.defaultBrowsingMode, url: nil, select: true)
            }
        case .openNewTab:
            _ = createTab(mode: settings.defaultBrowsingMode, url: nil, select: true)
        case .openHomepage:
            let homeURL = URLResolver.resolve(
                input: settings.customHomepageURL,
                mode: settings.defaultBrowsingMode,
                searchEngine: settings.searchEngine,
                customSearchTemplate: settings.customSearchTemplate,
                httpsOnly: settings.httpsOnlyEnabled
            )
            _ = createTab(mode: settings.defaultBrowsingMode, url: homeURL, select: true)
        }
        syncOmniboxFromActiveTab()
    }

    func saveSession() {
        let normalTabs = tabs.filter { $0.mode == .normal }.map { tab in
            PersistedTabState(
                id: tab.id,
                urlString: tab.url?.absoluteString,
                title: tab.title,
                isPinned: tab.isPinned,
                groupID: tab.groupID,
                workspaceID: tab.workspaceID,
                zoomLevel: tab.zoomLevel,
                contentMode: tab.contentMode
            )
        }
        let persistedActive = normalTabs.contains(where: { $0.id == activeTabID }) ? activeTabID : normalTabs.first?.id
        let session = PersistedSession(
            tabs: normalTabs,
            activeTabID: persistedActive,
            workspaces: workspaces,
            activeWorkspaceID: activeWorkspaceID,
            tabGroups: tabGroups,
            recentlyClosed: Array(recentlyClosed.prefix(25))
        )
        persistence.saveSession(session)
        publishLocalDeviceSnapshots()
    }

    func moveTab(fromID: UUID, toID: UUID) {
        guard fromID != toID,
              let fromIdx = tabs.firstIndex(where: { $0.id == fromID }),
              let toIdx = tabs.firstIndex(where: { $0.id == toID }) else { return }
        let moved = tabs.remove(at: fromIdx)
        tabs.insert(moved, at: toIdx)
        saveSession()
    }

    @discardableResult
    func createTabGroup(name: String, colorHex: String) -> TabGroup {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let group = TabGroup(
            name: clean.isEmpty ? "Group" : String(clean.prefix(40)),
            colorHex: colorHex.hasPrefix("#") ? colorHex : AccentPreset.blue.hex,
            isCollapsed: false,
            workspaceID: activeWorkspaceID
        )
        tabGroups.append(group)
        saveSession()
        return group
    }

    func assignTab(_ tab: BrowserTab, toGroup groupID: UUID?) {
        tab.groupID = groupID
        saveSession()
    }

    func toggleTabGroupCollapse(id: UUID) {
        guard let idx = tabGroups.firstIndex(where: { $0.id == id }) else { return }
        tabGroups[idx].isCollapsed.toggle()
        saveSession()
    }

    func deleteTabGroup(id: UUID) {
        for tab in tabs where tab.groupID == id {
            tab.groupID = nil
        }
        tabGroups.removeAll { $0.id == id }
        saveSession()
    }

    func tabGroup(for tab: BrowserTab) -> TabGroup? {
        guard let gid = tab.groupID else { return nil }
        return tabGroups.first(where: { $0.id == gid })
    }

    func publishLocalDeviceSnapshots() {
        let openTabs: [SyncedTabItem] = tabs
            .filter { $0.mode == .normal }
            .compactMap { tab in
                guard let urlStr = tab.url?.absoluteString,
                      urlStr.lowercased().hasPrefix("http://") || urlStr.lowercased().hasPrefix("https://") else {
                    return nil
                }
                let grp = tabGroup(for: tab)
                return SyncedTabItem(
                    id: tab.id.uuidString,
                    title: tab.title,
                    url: urlStr,
                    groupName: grp?.name,
                    groupColor: grp?.colorHex
                )
            }

        let tabsResp = TabsSnapshotResponse(
            ok: true,
            deviceName: sendTabService.deviceName,
            platform: sendTabService.devicePlatform,
            tabs: openTabs
        )
        let pcSnapshot = PCSettingsSnapshot(
            version: 1,
            searchEngine: settings.searchEngine.rawValue,
            customSearchTemplate: settings.customSearchTemplate,
            themeMode: settings.themeMode.rawValue,
            accentPreset: settings.accentPreset.rawValue,
            customAccentHex: settings.customAccentHex,
            adBlockEnabled: settings.adBlockEnabled,
            adBlockAllowlist: settings.adBlockAllowlist,
            httpsOnlyEnabled: settings.httpsOnlyEnabled,
            defaultZoom: settings.defaultZoom,
            languageCode: settings.languageCode,
            selectedAppIconID: settings.selectedAppIconID,
            bookmarks: bookmarks.prefix(300).map {
                PCSettingsSnapshot.SyncBookmark(title: $0.title, urlString: $0.urlString, folder: $0.folder)
            },
            quickDials: settings.quickDials.prefix(30).map {
                PCSettingsSnapshot.SyncQuickDial(title: $0.title, urlString: $0.urlString, sfSymbol: $0.sfSymbol)
            }
        )
        let histItems = history.prefix(200).map {
            SyncedHistoryItem(title: $0.title, urlString: $0.urlString, host: $0.host)
        }
        let exportResp = DeviceExportResponse(
            ok: true,
            deviceName: sendTabService.deviceName,
            platform: sendTabService.devicePlatform,
            snapshot: pcSnapshot,
            openTabs: openTabs,
            history: histItems
        )
        let encoder = JSONEncoder()
        sendTabService.updateExportSnapshots(
            tabsData: try? encoder.encode(tabsResp),
            deviceExportData: try? encoder.encode(exportResp)
        )
    }

    func applyDeviceExport(
        _ bundle: DeviceExportResponse,
        importSettings: Bool,
        importBookmarks: Bool,
        importQuickDials: Bool,
        importHistory: Bool,
        importOpenTabs: Bool,
        importAllowlist: Bool
    ) {
        var addedBookmarks = 0
        var addedHistory = 0
        var addedTabs = 0

        if let snap = bundle.snapshot {
            let bmBefore = bookmarks.count
            applyPCSettingsSnapshot(
                snap,
                importSettings: importSettings,
                importBookmarks: importBookmarks,
                importQuickDials: importQuickDials,
                importAllowlist: importAllowlist
            )
            addedBookmarks = max(0, bookmarks.count - bmBefore)
        }
        if importHistory, let hist = bundle.history, !hist.isEmpty {
            let existing = Set(history.map(\.urlString))
            for item in hist where !existing.contains(item.urlString) {
                let host = item.host ?? (URL(string: item.urlString)?.host ?? "")
                history.append(HistoryEntry(title: item.title, urlString: item.urlString, host: host, visitedAt: Date()))
                addedHistory += 1
            }
            persistence.saveHistory(history)
        }
        if importOpenTabs, let openTabs = bundle.openTabs, !openTabs.isEmpty {
            for t in openTabs.prefix(20) {
                if let url = URL(string: t.url) {
                    _ = createTab(mode: .normal, url: url, select: false)
                    addedTabs += 1
                }
            }
        }
        let summaryParts: [String] = [
            addedTabs > 0 ? "\(addedTabs) tab(s)" : nil,
            addedBookmarks > 0 ? "\(addedBookmarks) bookmark(s)" : nil,
            addedHistory > 0 ? "\(addedHistory) history" : nil
        ].compactMap { $0 }
        let detail = summaryParts.isEmpty ? "settings" : summaryParts.joined(separator: ", ")
        showToast("Imported \(detail) from \(bundle.deviceName ?? "Device")")
    }

    // MARK: - Tab Management

    private func makeTab(
        id: UUID = UUID(),
        mode: BrowsingMode,
        workspaceID: UUID,
        url: URL?,
        title: String = "New Tab",
        isPinned: Bool = false,
        groupID: UUID? = nil,
        zoomLevel: Double? = nil,
        contentMode: SiteContentMode? = nil
    ) -> BrowserTab {
        let tab = BrowserTab(
            id: id,
            mode: mode,
            workspaceID: workspaceID,
            dataStore: dataStore(for: mode),
            contentRuleList: contentRuleList(for: mode),
            initialURL: url,
            title: title,
            isPinned: isPinned,
            groupID: groupID,
            zoomLevel: zoomLevel ?? settings.defaultZoom,
            contentMode: contentMode ?? (settings.requestDesktopDefault ? .desktop : .auto)
        )

        tab.onOpenNewTab = { [weak self] linkURL, linkMode in
            _ = self?.createTab(mode: linkMode, url: linkURL, select: true)
        }
        tab.onOpenPopupWebView = { [weak self] popupWebView in
            self?.popupWebViews.append(popupWebView)
        }
        tab.onClosePopupWebView = { [weak self] popupWebView in
            self?.popupWebViews.removeAll { $0 === popupWebView }
        }
        tab.onImageTapped = { [weak self] imageURL, alt in
            self?.tappedImageURL = imageURL
            self?.tappedImageAlt = alt
        }
        tab.onJSAlert = { [weak self] alert in
            self?.jsAlert = alert
        }
        tab.onPermissionPrompt = { [weak self] prompt in
            self?.permissionPrompt = prompt
        }
        tab.onAttachDownload = { [weak self] download, sourceURL in
            self?.downloadManager.attach(download, sourceURL: sourceURL)
            self?.showToast("Download started")
        }
        tab.onRequestSettings = { [weak self] in
            self?.settings ?? BrowserSettings()
        }
        tab.onDidCommitNavigation = { [weak self] committedTab, committedURL, committedTitle in
            self?.handleNavigationCommitted(tab: committedTab, url: committedURL, title: committedTitle)
        }
        tab.onContextAction = { [weak self] action in
            self?.handleContextMenuAction(action)
        }
        tab.onWebContentProcessDidTerminate = { [weak self] terminatedTab in
            guard let self else { return }
            let isVisible = (terminatedTab.id == self.activeTabID)
                || (self.isSplitViewActive && terminatedTab.id == self.splitSecondaryTabID)
            if isVisible {
                terminatedTab.reloadIfNeededAfterTermination()
            }
        }

        return tab
    }

    @discardableResult
    func createTab(mode: BrowsingMode? = nil, url: URL? = nil, select: Bool = true, groupID: UUID? = nil) -> BrowserTab {
        let resolvedMode = mode ?? activeMode
        let sanitized = url.map { URLResolver.sanitizeURL($0, mode: resolvedMode, httpsOnly: settings.httpsOnlyEnabled) }
        let tab = makeTab(mode: resolvedMode, workspaceID: activeWorkspaceID, url: sanitized, groupID: groupID)
        if settings.newTabPosition == .nextToCurrent,
           let activeID = activeTabID,
           let currentIndex = tabs.firstIndex(where: { $0.id == activeID }) {
            tabs.insert(tab, at: min(currentIndex + 1, tabs.count))
        } else {
            tabs.append(tab)
        }
        if select {
            activeTabID = tab.id
            syncOmniboxFromActiveTab()
        }
        saveSession()
        return tab
    }

    func selectTab(_ tab: BrowserTab) {
        activeTabID = tab.id
        if tab.workspaceID != activeWorkspaceID {
            activeWorkspaceID = tab.workspaceID
        }
        isFullscreenChromeHidden = false
        tab.expandChrome()
        tab.reloadIfNeededAfterTermination()
        syncOmniboxFromActiveTab()
        saveSession()
    }

    func selectTabAtIndex(_ index: Int) {
        let list = workspaceTabs
        guard index >= 0 && index < list.count else { return }
        selectTab(list[index])
    }

    func switchAdjacentTab(step: Int) {
        let list = workspaceTabs
        guard list.count > 1, let currentID = activeTabID,
              let idx = list.firstIndex(where: { $0.id == currentID }) else { return }
        let nextIndex = (idx + step + list.count) % list.count
        selectTab(list[nextIndex])
    }

    func closeTab(_ tab: BrowserTab) {
        if let urlString = tab.url?.absoluteString, tab.mode == .normal {
            recentlyClosed.insert(
                ClosedTabRecord(
                    title: tab.title,
                    urlString: urlString,
                    mode: tab.mode,
                    workspaceID: tab.workspaceID
                ),
                at: 0
            )
            if recentlyClosed.count > 25 {
                recentlyClosed.removeLast(recentlyClosed.count - 25)
            }
        }

        let closedMode = tab.mode
        if splitSecondaryTabID == tab.id {
            splitSecondaryTabID = nil
            isSplitViewActive = false
        }

        guard let index = tabs.firstIndex(where: { $0.id == tab.id }) else { return }
        tabs.remove(at: index)

        // Reset ephemeral data store when last tab of an ephemeral mode closes.
        if closedMode == .incognito && !tabs.contains(where: { $0.mode == .incognito }) {
            incognitoDataStore = .nonPersistent()
        } else if closedMode == .parrotMax && !tabs.contains(where: { $0.mode == .parrotMax }) {
            parrotMaxDataStore = .nonPersistent()
        }

        if tabs.isEmpty {
            _ = createTab(mode: .normal, url: nil, select: true)
        } else if activeTabID == tab.id {
            let nextIndex = min(index, tabs.count - 1)
            let nextTab = tabs[nextIndex]
            activeTabID = nextTab.id
            nextTab.reloadIfNeededAfterTermination()
            syncOmniboxFromActiveTab()
        }
        saveSession()
    }

    func openTabSwitcher() {
        activeTab?.captureSnapshot()
        isTabSwitcherPresented = true
    }

    func closeAllTabs(in mode: BrowsingMode) {
        let targets = tabs.filter { $0.mode == mode }
        for tab in targets {
            closeTab(tab)
        }
    }

    func closeActiveTab() {
        guard let activeTab else { return }
        closeTab(activeTab)
    }

    func reopenLastClosedTab() {
        guard !recentlyClosed.isEmpty else {
            showToast("No recently closed tabs")
            return
        }
        let record = recentlyClosed.removeFirst()
        let url = URL(string: record.urlString)
        _ = createTab(mode: record.mode, url: url, select: true)
        saveSession()
    }

    func togglePin(_ tab: BrowserTab) {
        tab.isPinned.toggle()
        saveSession()
    }

    func toggleSplitView() {
        if isSplitViewActive {
            isSplitViewActive = false
            splitSecondaryTabID = nil
        } else {
            let other = workspaceTabs.first(where: { $0.id != activeTabID }) ?? createTab(mode: activeMode, url: nil, select: false)
            splitSecondaryTabID = other.id
            isSplitViewActive = true
        }
    }

    func openInSplitView(url: URL) {
        let secondary = createTab(mode: activeMode, url: url, select: false)
        splitSecondaryTabID = secondary.id
        isSplitViewActive = true
    }

    // MARK: - Navigation & Omnibox

    func submitOmnibox(_ rawText: String) {
        guard let tab = activeTab else { return }
        guard let resolved = URLResolver.resolve(
            input: rawText,
            mode: tab.mode,
            searchEngine: settings.searchEngine,
            customSearchTemplate: settings.customSearchTemplate,
            httpsOnly: settings.httpsOnlyEnabled
        ) else { return }
        tab.load(url: resolved)
        omniboxText = resolved.absoluteString
    }

    func syncOmniboxFromActiveTab() {
        omniboxText = activeTab?.url?.absoluteString ?? ""
    }

    @discardableResult
    func pasteAndGo(from rawString: String? = nil) -> Bool {
        let candidate = (rawString ?? UIPasteboard.general.string ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !candidate.isEmpty else {
            showToast("Clipboard is empty")
            return false
        }
        if handlePairingQR(candidate) {
            return true
        }
        submitOmnibox(candidate)
        return true
    }

    func sendItemToDevice(url: URL, title: String, device: DiscoveredDevice) {
        Task {
            let ok = await sendTabService.sendTab(url: url, title: title, to: device)
            showToast(ok ? "Sent to \(device.name)" : "Could not reach \(device.name)")
        }
    }

    func presentSendTabSheet(url: URL? = nil, title: String? = nil) {
        activeSheet = .sendTab(url: url, title: title)
    }

    @discardableResult
    func handlePairingQR(_ raw: String) -> Bool {
        guard let device = SendTabService.parsePairingURI(raw) else { return false }
        sendTabService.addManualDevice(host: device.host, port: device.port, name: device.name, token: device.token)
        showToast("Paired with \(device.name)")
        activeSheet = .sendTab()
        return true
    }

    private func handleNavigationCommitted(tab: BrowserTab, url: URL, title: String) {
        if tab.id == activeTabID {
            omniboxText = url.absoluteString
        }
        // Strict privacy isolation: never record history for Incognito or Parrot Mode.
        if tab.mode == .normal {
            recordHistory(title: title, url: url)
            saveSession()
        }
    }

    func handleContextMenuAction(_ action: ContextMenuAction) {
        switch action {
        case .openInNewTab(let url):
            _ = createTab(mode: activeMode, url: url, select: true)
        case .openInIncognito(let url):
            _ = createTab(mode: .incognito, url: url, select: true)
        case .openInParrotMode(let url):
            _ = createTab(mode: .parrotMax, url: url, select: true)
        case .openInSplitView(let url):
            openInSplitView(url: url)
        case .copyLink(let url):
            UIPasteboard.general.string = url.absoluteString
            showToast("Link copied")
        case .shareURL(let url):
            shareItems = [url]
        case .createQRCode(let url, let title):
            activeSheet = .qrGenerator(url: url.absoluteString, title: title)
        case .saveImage(let url):
            Task {
                await saveImageToPhotos(from: url)
            }
        case .sendToDevice(let url, let title):
            activeSheet = .sendTab(url: url, title: title)
        }
    }

    private func saveImageToPhotos(from url: URL) async {
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            if let image = UIImage(data: data) {
                UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
                showToast("Image saved to Photos")
                return
            }
        } catch {}
        UIPasteboard.general.string = url.absoluteString
        showToast("Image URL copied")
    }

    // MARK: - Workspaces & Tab Groups

    func createWorkspace(name: String, sfSymbol: String = "folder", accentHex: String = AccentPreset.blue.hex) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let ws = Workspace(name: trimmed, sfSymbol: sfSymbol, accentHex: accentHex)
        workspaces.append(ws)
        activeWorkspaceID = ws.id
        _ = createTab(mode: .normal, url: nil, select: true)
        saveSession()
    }

    func switchWorkspace(_ workspace: Workspace) {
        activeWorkspaceID = workspace.id
        if let first = tabs.first(where: { $0.workspaceID == workspace.id }) {
            activeTabID = first.id
        } else {
            _ = createTab(mode: .normal, url: nil, select: true)
        }
        syncOmniboxFromActiveTab()
        saveSession()
    }

    func toggleTabGroupCollapsed(_ groupID: UUID) {
        guard let idx = tabGroups.firstIndex(where: { $0.id == groupID }) else { return }
        tabGroups[idx].isCollapsed.toggle()
        saveSession()
    }

    // MARK: - Bookmarks, Reading List, History & Notes

    func isBookmarked(_ url: URL?) -> Bool {
        guard let target = url?.absoluteString else { return false }
        return bookmarks.contains(where: { $0.urlString == target })
    }

    func toggleBookmarkForActiveTab(folder: String = "Favorites") {
        guard let tab = activeTab, let url = tab.url else { return }
        if let idx = bookmarks.firstIndex(where: { $0.urlString == url.absoluteString }) {
            bookmarks.remove(at: idx)
            showToast("Bookmark removed")
        } else {
            bookmarks.insert(
                BookmarkItem(title: tab.title, urlString: url.absoluteString, folder: folder),
                at: 0
            )
            showToast("Bookmarked")
        }
        persistence.saveBookmarks(bookmarks)
    }

    func addBookmark(title: String, urlString: String, folder: String) {
        bookmarks.insert(BookmarkItem(title: title, urlString: urlString, folder: folder), at: 0)
        persistence.saveBookmarks(bookmarks)
    }

    func removeBookmark(id: UUID) {
        bookmarks.removeAll { $0.id == id }
        persistence.saveBookmarks(bookmarks)
    }

    func addActiveTabToReadingList() {
        guard let tab = activeTab, let url = tab.url else { return }
        if !readingList.contains(where: { $0.urlString == url.absoluteString }) {
            readingList.insert(
                ReadingListItem(
                    title: tab.title,
                    urlString: url.absoluteString,
                    excerpt: URLResolver.displayHost(for: url)
                ),
                at: 0
            )
            persistence.saveReadingList(readingList)
            showToast("Added to Reading List")
        } else {
            showToast("Already in Reading List")
        }
    }

    func toggleReadingListRead(id: UUID) {
        guard let idx = readingList.firstIndex(where: { $0.id == id }) else { return }
        readingList[idx].isRead.toggle()
        persistence.saveReadingList(readingList)
    }

    func removeReadingListItem(id: UUID) {
        readingList.removeAll { $0.id == id }
        persistence.saveReadingList(readingList)
    }

    func recordHistory(title: String, url: URL) {
        let entry = HistoryEntry(
            title: title.isEmpty ? URLResolver.displayHost(for: url) : title,
            urlString: url.absoluteString,
            host: URLResolver.displayHost(for: url),
            visitedAt: Date()
        )
        if let first = history.first, first.urlString == entry.urlString,
           Date().timeIntervalSince(first.visitedAt) < 15 {
            return
        }
        history.insert(entry, at: 0)
        if history.count > 2000 {
            history.removeLast(history.count - 2000)
        }
        persistence.saveHistory(history)
    }

    func clearHistory(range: HistoryClearRange) {
        history = PersistenceStore.filterHistory(history, removingRange: range)
        persistence.saveHistory(history)
        showToast("History cleared")
    }

    func noteKey(for host: String?) -> String {
        if let host, !host.isEmpty { return host.lowercased() }
        return "global"
    }

    func noteText(for key: String) -> String {
        notes[key] ?? ""
    }

    func setNoteText(_ text: String, for key: String) {
        notes[key] = text
        persistence.saveNotes(notes)
    }

    // MARK: - Default Browser External URL Handling & PC Settings Sync

    func handleIncomingExternalURL(_ url: URL) {
        let scheme = (url.scheme ?? "").lowercased()
        if scheme == "parrotweb-pair" {
            _ = handlePairingQR(url.absoluteString)
            return
        }
        if scheme == "parrotweb" {
            if let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
               let rawTarget = comps.queryItems?.first(where: { $0.name == "url" })?.value,
               let target = URL(string: rawTarget),
               let targetScheme = target.scheme?.lowercased(),
               targetScheme == "http" || targetScheme == "https" {
                _ = createTab(mode: activeMode, url: target, select: true)
            }
            return
        }
        if scheme == "http" || scheme == "https" {
            _ = createTab(mode: activeMode, url: url, select: true)
        }
    }

    func applyPCSettingsSnapshot(
        _ snapshot: PCSettingsSnapshot,
        importSettings: Bool,
        importBookmarks: Bool,
        importQuickDials: Bool,
        importAllowlist: Bool
    ) {
        if importSettings {
            if let eng = snapshot.searchEngine, let parsed = SearchEngine(rawValue: eng.lowercased()) {
                settings.searchEngine = parsed
            }
            if let custom = snapshot.customSearchTemplate, !custom.isEmpty {
                settings.customSearchTemplate = custom
            }
            if let tm = snapshot.themeMode, let parsed = ThemeMode(rawValue: tm.lowercased()) {
                settings.themeMode = parsed
            }
            if let ap = snapshot.accentPreset, let parsed = AccentPreset(rawValue: ap.lowercased()) {
                settings.accentPreset = parsed
            }
            if let hex = snapshot.customAccentHex {
                settings.customAccentHex = hex
            }
            if let adBlock = snapshot.adBlockEnabled {
                settings.adBlockEnabled = adBlock
            }
            if let httpsOnly = snapshot.httpsOnlyEnabled {
                settings.httpsOnlyEnabled = httpsOnly
            }
            if let zoom = snapshot.defaultZoom, zoom >= 0.5 && zoom <= 2.5 {
                settings.defaultZoom = zoom
            }
            if let lang = snapshot.languageCode, !lang.isEmpty {
                settings.languageCode = lang
            }
            if let iconID = snapshot.selectedAppIconID, !iconID.isEmpty {
                settings.selectedAppIconID = iconID
            }
        }

        if importAllowlist, let list = snapshot.adBlockAllowlist {
            let merged = Array(Set(settings.adBlockAllowlist + list.map { $0.lowercased() })).sorted()
            settings.adBlockAllowlist = merged
        }

        if importBookmarks, let incoming = snapshot.bookmarks, !incoming.isEmpty {
            let existingURLs = Set(bookmarks.map(\.urlString))
            for bm in incoming where !existingURLs.contains(bm.urlString) {
                bookmarks.append(BookmarkItem(title: bm.title, urlString: bm.urlString, folder: bm.folder))
            }
            persistence.saveBookmarks(bookmarks)
        }

        if importQuickDials, let incoming = snapshot.quickDials, !incoming.isEmpty {
            let existingURLs = Set(settings.quickDials.map(\.urlString))
            for dial in incoming where !existingURLs.contains(dial.urlString) {
                settings.quickDials.append(QuickDialItem(title: dial.title, urlString: dial.urlString, sfSymbol: dial.sfSymbol ?? "globe"))
            }
        }
        showToast("Synced from ParrotWeb PC")
    }

    // MARK: - Website Data Clearing

    func clearWebsiteData(includeHistory: Bool) async {
        await clearSpecificWebsiteData(cache: true, cookies: true, history: includeHistory, siteData: true)
    }

    func clearSpecificWebsiteData(cache: Bool, cookies: Bool, history: Bool, siteData: Bool) async {
        var types: Set<String> = []
        if cache {
            types.insert(WKWebsiteDataTypeDiskCache)
            types.insert(WKWebsiteDataTypeMemoryCache)
            types.insert(WKWebsiteDataTypeOfflineWebApplicationCache)
        }
        if cookies {
            types.insert(WKWebsiteDataTypeCookies)
        }
        if siteData {
            types.insert(WKWebsiteDataTypeLocalStorage)
            types.insert(WKWebsiteDataTypeSessionStorage)
            types.insert(WKWebsiteDataTypeIndexedDBDatabases)
            types.insert(WKWebsiteDataTypeWebSQLDatabases)
        }
        if !types.isEmpty {
            await WKWebsiteDataStore.default().removeData(ofTypes: types, modifiedSince: .distantPast)
        }
        if cookies || siteData {
            incognitoDataStore = .nonPersistent()
            parrotMaxDataStore = .nonPersistent()
        }
        if history {
            clearHistory(range: .allTime)
        }
        showToast("Selected browsing data cleared")
    }

    func showToast(_ message: String) {
        toastMessage = message
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if self.toastMessage == message {
                self.toastMessage = nil
            }
        }
    }
}
