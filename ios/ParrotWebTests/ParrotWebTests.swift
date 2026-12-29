import XCTest
@testable import ParrotWeb

final class ParrotWebTests: XCTestCase {

    // MARK: - URL & Search Resolution

    func testURLResolutionForDomainsAndQueries() {
        let domainURL = URLResolver.resolve(
            input: "example.com/docs",
            mode: .normal,
            searchEngine: .google
        )
        XCTAssertEqual(domainURL?.absoluteString, "https://example.com/docs")

        let localhostURL = URLResolver.resolve(
            input: "localhost:3000/test",
            mode: .normal,
            searchEngine: .google
        )
        XCTAssertEqual(localhostURL?.absoluteString, "http://localhost:3000/test")

        let searchURL = URLResolver.resolve(
            input: "swiftui wkwebview",
            mode: .normal,
            searchEngine: .brave
        )
        XCTAssertEqual(searchURL?.host, "search.brave.com")
        XCTAssertTrue(searchURL?.absoluteString.contains("swiftui%20wkwebview") == true)

        let customURL = URLResolver.resolve(
            input: "privacy browser",
            mode: .normal,
            searchEngine: .custom,
            customSearchTemplate: "https://kagi.com/search?q={query}"
        )
        XCTAssertEqual(customURL?.absoluteString, "https://kagi.com/search?q=privacy%20browser")
    }

    func testParrotModePrivacyTransformations() {
        // Parrot Mode forces DuckDuckGo search
        let searchURL = URLResolver.resolve(
            input: "weather today",
            mode: .parrotMax,
            searchEngine: .google
        )
        XCTAssertEqual(searchURL?.host, "duckduckgo.com")

        // Parrot Mode upgrades HTTP to HTTPS and strips tracking parameters
        let dirtyURL = URLResolver.resolve(
            input: "http://example.com/article?id=42&utm_source=twitter&fbclid=abc123&gclid=xyz",
            mode: .parrotMax,
            searchEngine: .google
        )
        XCTAssertEqual(dirtyURL?.scheme, "https")
        XCTAssertEqual(dirtyURL?.absoluteString, "https://example.com/article?id=42")
    }

    func testHTTPSOnlyLeavesLocalhostUntouched() {
        let local = URL(string: "http://localhost:8080/api")!
        XCTAssertEqual(URLResolver.upgradeToHTTPSIfNeeded(local).scheme, "http")

        let lanIP = URLResolver.resolve(input: "192.168.0.111:45892/health", mode: .normal, searchEngine: .google, httpsOnly: true)
        XCTAssertEqual(lanIP?.scheme, "http")
        XCTAssertEqual(lanIP?.absoluteString, "http://192.168.0.111:45892/health")

        let ipv6 = URLResolver.resolve(input: "[::1]:8080", mode: .normal, searchEngine: .google)
        XCTAssertEqual(ipv6?.scheme, "http")

        let remote = URL(string: "http://example.org/page")!
        XCTAssertEqual(URLResolver.upgradeToHTTPSIfNeeded(remote).scheme, "https")
    }

    // MARK: - Persistence (Tabs, Workspaces, Bookmarks, Reading List, History)

    func testPersistenceStoreRoundTrip() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ParrotWebTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = PersistenceStore(baseDirectory: tempDir)
        let ws = Workspace(name: "Work", sfSymbol: "briefcase", accentHex: AccentPreset.blue.hex)
        let group = TabGroup(name: "Docs", colorHex: AccentPreset.purple.hex, isCollapsed: false, workspaceID: ws.id)
        let tabState = PersistedTabState(
            id: UUID(),
            urlString: "https://developer.apple.com",
            title: "Apple Developer",
            isPinned: true,
            groupID: group.id,
            workspaceID: ws.id,
            zoomLevel: 1.15,
            contentMode: .desktop
        )
        let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)
        let closed = ClosedTabRecord(
            title: "GitHub",
            urlString: "https://github.com",
            mode: .normal,
            closedAt: fixedDate,
            workspaceID: ws.id
        )

        let session = PersistedSession(
            tabs: [tabState],
            activeTabID: tabState.id,
            workspaces: [ws],
            activeWorkspaceID: ws.id,
            tabGroups: [group],
            recentlyClosed: [closed]
        )
        store.saveSession(session)
        let loadedSession = store.loadSession()
        XCTAssertEqual(loadedSession, session)

        let bookmark = BookmarkItem(title: "MDN", urlString: "https://developer.mozilla.org", folder: "Dev", createdAt: fixedDate)
        store.saveBookmarks([bookmark])
        XCTAssertEqual(store.loadBookmarks(), [bookmark])

        let readingItem = ReadingListItem(title: "Article", urlString: "https://example.com/a", excerpt: "example.com", addedAt: fixedDate)
        store.saveReadingList([readingItem])
        XCTAssertEqual(store.loadReadingList(), [readingItem])

        store.saveNotes(["example.com": "Remember this page"])
        XCTAssertEqual(store.loadNotes()["example.com"], "Remember this page")
    }

    func testHistoryTimeRangeClearing() {
        let now = Date()
        let recent = HistoryEntry(title: "Recent", urlString: "https://a.com", host: "a.com", visitedAt: now.addingTimeInterval(-600))
        let yesterday = HistoryEntry(title: "Yesterday", urlString: "https://b.com", host: "b.com", visitedAt: now.addingTimeInterval(-90000))
        let old = HistoryEntry(title: "Old", urlString: "https://c.com", host: "c.com", visitedAt: now.addingTimeInterval(-800000))

        let entries = [recent, yesterday, old]

        let afterHour = PersistenceStore.filterHistory(entries, removingRange: .lastHour, now: now)
        XCTAssertEqual(afterHour.map(\.title), ["Yesterday", "Old"])

        let afterWeek = PersistenceStore.filterHistory(entries, removingRange: .last7Days, now: now)
        XCTAssertEqual(afterWeek.map(\.title), ["Old"])

        let afterAll = PersistenceStore.filterHistory(entries, removingRange: .allTime, now: now)
        XCTAssertTrue(afterAll.isEmpty)
    }

    // MARK: - Content Blocker Rule Generation

    func testContentBlockerRulesGeneration() throws {
        let standardJSON = ContentBlockerEngine.buildRulesJSON(strict: false, allowlist: ["example.com"])
        let standardData = try XCTUnwrap(standardJSON.data(using: .utf8))
        let standardParsed = try XCTUnwrap(try JSONSerialization.jsonObject(with: standardData) as? [[String: Any]])
        XCTAssertGreaterThanOrEqual(standardParsed.count, ContentBlockerEngine.standardTrackerDomains.count)

        let firstTrigger = try XCTUnwrap(standardParsed.first?["trigger"] as? [String: Any])
        let unlessDomains = try XCTUnwrap(firstTrigger["unless-domain"] as? [String])
        XCTAssertEqual(unlessDomains, ["*example.com"])

        let strictJSON = ContentBlockerEngine.buildRulesJSON(strict: true, allowlist: [])
        let strictData = try XCTUnwrap(strictJSON.data(using: .utf8))
        let strictParsed = try XCTUnwrap(try JSONSerialization.jsonObject(with: strictData) as? [[String: Any]])
        XCTAssertGreaterThan(strictParsed.count, standardParsed.count)

        let actionTypes = strictParsed.compactMap { ($0["action"] as? [String: Any])?["type"] as? String }
        XCTAssertTrue(actionTypes.contains("make-https"))
        XCTAssertTrue(actionTypes.contains("block-cookies"))
    }

    // MARK: - Privacy Mode Isolation

    @MainActor
    func testPrivacyModeIsolation() {
        let suiteName = "ParrotWebTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ParrotWebIsolation-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let model = BrowserModel(
            settings: BrowserSettings(defaults: defaults),
            persistence: PersistenceStore(baseDirectory: tempDir)
        )

        XCTAssertTrue(model.dataStore(for: .normal).isPersistent)
        XCTAssertFalse(model.dataStore(for: .incognito).isPersistent)
        XCTAssertFalse(model.dataStore(for: .parrotMax).isPersistent)
        XCTAssertTrue(model.dataStore(for: .incognito) !== model.dataStore(for: .parrotMax))

        let incognitoTab = model.createTab(mode: .incognito, url: URL(string: "https://example.com"), select: true)
        let parrotTab = model.createTab(mode: .parrotMax, url: URL(string: "https://duckduckgo.com"), select: true)
        XCTAssertEqual(incognitoTab.mode, .incognito)
        XCTAssertEqual(parrotTab.mode, .parrotMax)

        // Ephemeral tabs must never be persisted into session.json
        model.saveSession()
        let saved = model.persistence.loadSession()
        XCTAssertFalse(saved?.tabs.contains(where: { $0.id == incognitoTab.id }) ?? false)
        XCTAssertFalse(saved?.tabs.contains(where: { $0.id == parrotTab.id }) ?? false)
    }

    // MARK: - RTL & Password Generator

    func testRTLLanguageDetection() {
        XCTAssertTrue(BrowserLanguage.isRTLCode("ar"))
        XCTAssertTrue(BrowserLanguage.isRTLCode("ar-SA"))
        XCTAssertTrue(BrowserLanguage.isRTLCode("he"))
        XCTAssertTrue(BrowserLanguage.isRTLCode("fa"))
        XCTAssertTrue(BrowserLanguage.isRTLCode("ur"))
        XCTAssertFalse(BrowserLanguage.isRTLCode("en"))
        XCTAssertFalse(BrowserLanguage.isRTLCode("ja"))
    }

    func testStrongPasswordGenerator() {
        let pw1 = PasswordVaultStore.generateStrongPassword(length: 24, includeSymbols: true)
        let pw2 = PasswordVaultStore.generateStrongPassword(length: 24, includeSymbols: true)
        XCTAssertEqual(pw1.count, 24)
        XCTAssertEqual(pw2.count, 24)
        XCTAssertNotEqual(pw1, pw2)
    }

    // MARK: - Send Tab, Paste & Go, and Wallpaper Settings

    func testSendTabPairingURIAndHTTPParsing() throws {
        let device = try XCTUnwrap(SendTabService.parsePairingURI(
            "parrotweb-pair://192.168.1.25:45892?name=Windows%20PC&platform=Windows&token=secret99"
        ))
        XCTAssertEqual(device.host, "192.168.1.25")
        XCTAssertEqual(device.port, 45892)
        XCTAssertEqual(device.name, "Windows PC")
        XCTAssertEqual(device.platform, "Windows")
        XCTAssertEqual(device.token, "secret99")

        XCTAssertNil(SendTabService.parsePairingURI("https://example.com"))

        let httpRequest = "POST /send-tab HTTP/1.1\r\nHost: localhost\r\n\r\n{\"url\":\"https://apple.com\",\"title\":\"Apple\",\"senderName\":\"My PC\",\"senderPlatform\":\"Windows\"}"
        let parsed = try XCTUnwrap(SendTabService.parseIncomingHTTPRequest(Data(httpRequest.utf8)))
        XCTAssertEqual(parsed.url, "https://apple.com")
        XCTAssertEqual(parsed.title, "Apple")
        XCTAssertEqual(parsed.senderName, "My PC")

        let unsafeRequest = "POST /send-tab HTTP/1.1\r\nHost: localhost\r\n\r\n{\"url\":\"javascript:alert(1)\",\"title\":\"Bad\",\"senderName\":\"PC\",\"senderPlatform\":\"Windows\"}"
        XCTAssertNil(SendTabService.parseIncomingHTTPRequest(Data(unsafeRequest.utf8)))
    }

    @MainActor
    func testPasteAndGoAndWallpaperSettings() {
        let suiteName = "ParrotWebPasteGo.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ParrotWebPasteGo-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let settings = BrowserSettings(defaults: defaults)
        settings.wallpaperDimAmount = 0.5
        settings.wallpaperBlurRadius = 6.0
        XCTAssertEqual(settings.wallpaperDimAmount, 0.5)
        XCTAssertEqual(settings.wallpaperBlurRadius, 6.0)

        let model = BrowserModel(
            settings: settings,
            persistence: PersistenceStore(baseDirectory: tempDir)
        )
        XCTAssertTrue(model.pasteAndGo(from: "apple.com"))
        XCTAssertEqual(model.activeTab?.url?.absoluteString, "https://apple.com")
        XCTAssertFalse(model.pasteAndGo(from: "   "))
    }

    // MARK: - Non-Google Web Login / OAuth / SSO Detection

    func testNonGoogleOAuthAndLoginURLDetection() {
        let authURLs = [
            "https://www.facebook.com/v19.0/dialog/oauth?client_id=123",
            "https://discord.com/oauth2/authorize?client_id=456&response_type=code",
            "https://x.com/i/flow/login",
            "https://access.line.me/oauth2/v2.1/authorize",
            "https://login.live.com/oauth20_authorize.srf",
            "https://company.okta.com/app/saml",
            "https://tenant.auth0.com/authorize?redirect_uri=https://app.example.com",
            "https://sso.university.edu/idp/profile/SAML2",
            "https://id.twitch.tv/oauth2/authorize",
            "https://example.com/sign-in",
            "about:blank"
        ]
        for raw in authURLs {
            let url = URL(string: raw)!
            XCTAssertTrue(URLResolver.isOAuthURL(url), "Expected OAuth/login URL to be detected: \(raw)")
        }

        let normalURLs = [
            "https://en.wikipedia.org/wiki/Swift",
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
            "https://github.com/apple/swift"
        ]
        for raw in normalURLs {
            let url = URL(string: raw)!
            XCTAssertFalse(URLResolver.isOAuthURL(url), "Did not expect normal URL to be treated as OAuth: \(raw)")
        }

        // Facebook Login SDK must not be blocked in standard mode
        XCTAssertFalse(ContentBlockerEngine.standardTrackerDomains.contains("connect\\.facebook\\.net"))
    }
}
