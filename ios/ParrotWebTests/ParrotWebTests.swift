import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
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

    func testDisplayHostHidesPortNumberForIPAndDomains() {
        // Explicit IPv4 with port & path displays only the IP address without port
        let evalURL = URL(string: "http://61.19.103.154:8080/KpaosEvaluate")!
        XCTAssertEqual(URLResolver.displayHost(for: evalURL), "61.19.103.154")
        XCTAssertEqual(
            URLResolver.displayHost(for: URL(string: "http://61.19.103.154:8080/KpaosEvaluate/index.jsp?id=1")),
            "61.19.103.154"
        )
        // Navigation resolution still preserves the actual port
        let resolvedEval = URLResolver.resolve(
            input: "http://61.19.103.154:8080/KpaosEvaluate",
            mode: .normal,
            searchEngine: .google,
            httpsOnly: true
        )
        XCTAssertEqual(resolvedEval?.absoluteString, "http://61.19.103.154:8080/KpaosEvaluate")

        // Localhost, LAN IP, IPv6, and domains with www/ports all hide port and leading www.
        XCTAssertEqual(URLResolver.displayHost(for: URL(string: "http://localhost:3000/test")), "localhost")
        XCTAssertEqual(URLResolver.displayHost(for: URL(string: "http://192.168.0.111:45892/health")), "192.168.0.111")
        XCTAssertEqual(URLResolver.displayHost(for: URL(string: "https://www.msn.com/th-th/feed")), "msn.com")
        XCTAssertEqual(URLResolver.displayHost(for: URL(string: "https://portal.school.ac.th:8443/login")), "portal.school.ac.th")
        XCTAssertFalse(URLResolver.displayHost(for: URL(string: "http://[::1]:8080/api")).contains(":8080"))
        XCTAssertEqual(URLResolver.displayHost(for: nil), "")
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
            "https://www.instagram.com/accounts/login/",
            "https://www.instagram.com/accounts/onetap/?next=%2F",
            "https://www.instagram.com/challenge/",
            "https://accountscenter.instagram.com/",
            "https://auth.meta.com/login",
            "about:blank"
        ]
        for raw in authURLs {
            let url = URL(string: raw)!
            XCTAssertTrue(URLResolver.isOAuthURL(url), "Expected OAuth/login URL to be detected: \(raw)")
        }

        // Custom app deep-links (e.g. instagram://) must not trigger the error page overlay
        XCTAssertTrue(WebLoadError.shouldIgnore(NSError(domain: NSURLErrorDomain, code: NSURLErrorUnsupportedURL)))
        XCTAssertTrue(WebLoadError.shouldIgnore(NSError(domain: "WebKitErrorDomain", code: 101)))

        // WebAuthn Passkey fallback script rejects only options.publicKey with NotAllowedError without breaking PublicKeyCredential
        XCTAssertTrue(PageScripts.webAuthnFallbackJS.contains("__pwPasskeyFallbackInstalled"))
        XCTAssertTrue(PageScripts.webAuthnFallbackJS.contains("options.publicKey"))
        XCTAssertTrue(PageScripts.webAuthnFallbackJS.contains("NotAllowedError"))
        XCTAssertFalse(PageScripts.webAuthnFallbackJS.contains("value: undefined"))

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

    // MARK: - 30 Custom App Icons, Settings Backup, PC Sync, Default Browser & Localization

    func testThirtyCustomAppIconsCatalog() {
        XCTAssertEqual(AppIconOption.all.count, 37)
        XCTAssertEqual(Set(AppIconOption.all.map(\.id)).count, 37)
        XCTAssertEqual(AppIconOption.all.filter { $0.alternateIconName == nil }.count, 1)
        XCTAssertEqual(AppIconOption.all.filter { $0.alternateIconName != nil }.count, 36)
        XCTAssertEqual(AppIconOption.options(in: .classic).count, 10)
        XCTAssertEqual(AppIconOption.options(in: .gradientGlass).count, 6)
        XCTAssertEqual(AppIconOption.options(in: .artistic).count, 8)
        XCTAssertEqual(AppIconOption.options(in: .themed).count, 6)
        XCTAssertEqual(AppIconOption.options(in: .momoCute).count, 3)
        XCTAssertEqual(AppIconOption.options(in: .retroStyle).count, 4)
    }

    func testWebLoadErrorClassification() {
        let cancelled = NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled)
        XCTAssertTrue(WebLoadError.shouldIgnore(cancelled))

        let frameInterrupted = NSError(domain: "WebKitErrorDomain", code: 102)
        XCTAssertTrue(WebLoadError.shouldIgnore(frameInterrupted))

        let offline = WebLoadError.classify(
            NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet),
            failingURL: URL(string: "https://example.com")
        )
        XCTAssertEqual(offline.category, .offline)
        XCTAssertFalse(offline.canRetryOverHTTP)

        let dns = WebLoadError.classify(
            NSError(domain: NSURLErrorDomain, code: NSURLErrorCannotFindHost),
            failingURL: URL(string: "https://nonexistent.invalid")
        )
        XCTAssertEqual(dns.category, .dnsNotFound)

        let ssl = WebLoadError.classify(
            NSError(domain: NSURLErrorDomain, code: NSURLErrorServerCertificateUntrusted),
            failingURL: URL(string: "https://badssl.example.com")
        )
        XCTAssertEqual(ssl.category, .sslSecurity)
        XCTAssertTrue(ssl.canRetryOverHTTP)

        let timeout = WebLoadError.classify(
            NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut),
            failingURL: URL(string: "https://slow.example.com")
        )
        XCTAssertEqual(timeout.category, .timedOut)
    }

    @MainActor
    func testSettingsBackupExportImportAndPCSettingsSync() throws {
        let suiteName = "ParrotWebSync.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ParrotWebSync-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let settings = BrowserSettings(defaults: defaults)
        settings.selectedAppIconID = "matrix_terminal"
        settings.toolbarDensity = .compact
        settings.customAccentHex = "#FF6B00"
        settings.blockPopups = true

        let exported = try XCTUnwrap(settings.exportSettingsJSON())
        settings.resetToDefaults()
        XCTAssertEqual(settings.selectedAppIconID, "default")
        XCTAssertEqual(settings.toolbarDensity, .standard)

        XCTAssertTrue(settings.importSettingsJSON(exported))
        XCTAssertEqual(settings.selectedAppIconID, "matrix_terminal")
        XCTAssertEqual(settings.toolbarDensity, .compact)
        XCTAssertEqual(settings.customAccentHex, "#FF6B00")
        XCTAssertTrue(settings.blockPopups)

        let model = BrowserModel(settings: settings, persistence: PersistenceStore(baseDirectory: tempDir))
        let snapshot = PCSettingsSnapshot(
            version: 1,
            searchEngine: "brave",
            customSearchTemplate: nil,
            themeMode: "dark",
            accentPreset: "purple",
            customAccentHex: "",
            adBlockEnabled: true,
            adBlockAllowlist: ["news.ycombinator.com"],
            httpsOnlyEnabled: true,
            defaultZoom: 1.2,
            languageCode: "th",
            bookmarks: [PCSettingsSnapshot.SyncBookmark(title: "Parrot", urlString: "https://parrotweb.app", folder: "PC")],
            quickDials: [PCSettingsSnapshot.SyncQuickDial(title: "Rust", urlString: "https://rust-lang.org", sfSymbol: "globe")]
        )
        model.applyPCSettingsSnapshot(snapshot, importSettings: true, importBookmarks: true, importQuickDials: true, importAllowlist: true)
        XCTAssertEqual(settings.searchEngine, .brave)
        XCTAssertEqual(settings.themeMode, .dark)
        XCTAssertTrue(settings.httpsOnlyEnabled)
        XCTAssertTrue(settings.adBlockAllowlist.contains("news.ycombinator.com"))
        XCTAssertTrue(model.bookmarks.contains(where: { $0.urlString == "https://parrotweb.app" }))
        XCTAssertTrue(settings.quickDials.contains(where: { $0.urlString == "https://rust-lang.org" }))

        // Default Browser incoming URL handling
        let beforeCount = model.tabs.count
        model.handleIncomingExternalURL(URL(string: "https://swift.org")!)
        XCTAssertEqual(model.tabs.count, beforeCount + 1)
        XCTAssertEqual(model.activeTab?.url?.absoluteString, "https://swift.org")

        model.handleIncomingExternalURL(URL(string: "parrotweb://open?url=https%3A%2F%2Fapple.com")!)
        XCTAssertEqual(model.tabs.count, beforeCount + 2)
        XCTAssertEqual(model.activeTab?.url?.absoluteString, "https://apple.com")
    }

    func testLocalizationAndWorldLanguages() {
        XCTAssertGreaterThanOrEqual(BrowserLanguage.all.count, 60)
        XCTAssertEqual(L10n.t("settings", lang: "en"), "Settings")
        XCTAssertEqual(L10n.t("settings", lang: "ar"), "الإعدادات")
        XCTAssertEqual(L10n.t("settings", lang: "th"), "การตั้งค่า")
        XCTAssertEqual(L10n.t("settings", lang: "ja"), "設定")
    }

    // MARK: - ParrotWeb Account System & PC PBKDF2 Compatibility

    @MainActor
    func testAccountStoreCreationLockAndPCAccountSignIn() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ParrotWebAccounts-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = AccountStore(baseDirectory: tempDir)
        let createResult = store.createAccount(
            name: "Alice Parrot",
            emailOrHandle: "alice",
            password: "secret-password",
            accentHex: "#3B82F6"
        )
        guard case .success(let created) = createResult else {
            XCTFail("Expected account creation to succeed")
            return
        }
        XCTAssertEqual(created.handle, "@alice")
        XCTAssertTrue(created.hasPassword)
        XCTAssertTrue(ParrotPasswordHasher.verifyPassword("secret-password", hash: created.passwordHash, salt: created.passwordSalt))
        XCTAssertFalse(ParrotPasswordHasher.verifyPassword("wrong", hash: created.passwordHash, salt: created.passwordSalt))

        // Lock and unlock
        store.lockActiveAccount()
        XCTAssertTrue(store.isActiveAccountLocked)
        XCTAssertFalse(store.unlockActiveAccount(password: "wrong"))
        XCTAssertTrue(store.unlockActiveAccount(password: "secret-password"))
        XCTAssertFalse(store.isActiveAccountLocked)

        // Sign in with PC ParrotWeb account (verifying PC PBKDF2-HMAC-SHA256 hash)
        let pcHashed = ParrotPasswordHasher.hashPassword("pc-pass-123", saltHex: "00112233445566778899aabbccddeeff")
        let pcAccount = ParrotAccount(
            id: "parrot_pc_001",
            name: "Desktop User",
            email: "@desktop",
            handle: "@desktop",
            avatar: "DU",
            photoUrl: "",
            provider: "parrot",
            accent: "#8B5CF6",
            passwordHash: pcHashed.hash,
            passwordSalt: pcHashed.salt,
            hasPassword: true,
            createdAt: 1_700_000_000_000,
            lastUsedAt: 1_700_000_000_000,
            syncedFromPC: nil
        )
        XCTAssertEqual(store.signInWithPCAccount(pcAccount, password: "wrong"), .failure(.invalidPassword))
        guard case .success(let signedPC) = store.signInWithPCAccount(pcAccount, password: "pc-pass-123") else {
            XCTFail("Expected PC account sign-in to succeed")
            return
        }
        XCTAssertEqual(signedPC.syncedFromPC, true)
        XCTAssertEqual(store.activeAccount.id, "parrot_pc_001")

        // JSON export/import round-trip
        let exported = try XCTUnwrap(store.exportAccountJSON(id: signedPC.id))
        let secondStore = AccountStore(baseDirectory: tempDir.appendingPathComponent("second"))
        guard case .success(let reimported) = secondStore.importAccountJSON(exported, password: "pc-pass-123") else {
            XCTFail("Expected JSON account import to succeed")
            return
        }
        XCTAssertEqual(reimported.id, "parrot_pc_001")
    }

    // MARK: - Tab Groups, Tab Dragging, Device Export & Authentic Safari UA

    @MainActor
    func testTabGroupsDraggingDeviceExportAndSafariUA() {
        let suiteName = "ParrotWebTabs.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ParrotWebTabs-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let model = BrowserModel(
            settings: BrowserSettings(defaults: defaults),
            persistence: PersistenceStore(baseDirectory: tempDir)
        )
        let t1 = model.createTab(mode: .normal, url: URL(string: "https://apple.com"), select: false)
        let t2 = model.createTab(mode: .normal, url: URL(string: "https://swift.org"), select: false)

        // Drag reorder
        let idxBefore = model.tabs.firstIndex(where: { $0.id == t2.id })!
        model.moveTab(fromID: t2.id, toID: t1.id)
        let idxAfter = model.tabs.firstIndex(where: { $0.id == t2.id })!
        XCTAssertLessThan(idxAfter, idxBefore)

        // Tab Groups
        let group = model.createTabGroup(name: "Research", colorHex: "#3B82F6")
        model.assignTab(t1, toGroup: group.id)
        XCTAssertEqual(model.tabGroup(for: t1)?.name, "Research")
        model.toggleTabGroupCollapse(id: group.id)
        XCTAssertEqual(model.tabGroup(for: t1)?.isCollapsed, true)
        model.deleteTabGroup(id: group.id)
        XCTAssertNil(t1.groupID)

        // Device Export import
        let bundle = DeviceExportResponse(
            ok: true,
            deviceName: "Office PC",
            platform: "Windows",
            snapshot: nil,
            openTabs: [SyncedTabItem(id: "x1", title: "Rust", url: "https://rust-lang.org")],
            history: [SyncedHistoryItem(title: "MDN", urlString: "https://developer.mozilla.org", host: "developer.mozilla.org")]
        )
        let tabCountBefore = model.tabs.count
        model.applyDeviceExport(bundle, importSettings: false, importBookmarks: false, importQuickDials: false, importHistory: true, importOpenTabs: true, importAllowlist: false)
        XCTAssertEqual(model.tabs.count, tabCountBefore + 1)
        XCTAssertTrue(model.history.contains(where: { $0.urlString == "https://developer.mozilla.org" }))

        // Authentic Safari UA: Desktop uses Version/17.6 without Mobile/ (keeps Desktop YouTube + Meta passkey iframe working)
        let desktopUA = BrowserTab.authenticSafariUserAgent(for: .desktop)
        XCTAssertTrue(desktopUA.contains("Macintosh"))
        XCTAssertFalse(desktopUA.contains("Mobile/"))
        XCTAssertTrue(desktopUA.contains("Safari/605.1.15"))
        let mobileUA = BrowserTab.authenticSafariUserAgent(for: .mobile)
        XCTAssertTrue(mobileUA.contains("iPhone"))
        XCTAssertTrue(mobileUA.contains("Mobile/15E148"))
        XCTAssertTrue(mobileUA.contains("Safari/605.1.15"))

        // Switching YouTube between Mobile and Desktop mode adapts m.youtube.com <-> www.youtube.com cleanly
        let mobileYT = URL(string: "https://m.youtube.com/watch?v=dQw4w9WgXcQ")!
        let desktopYT = BrowserTab.adaptedURL(mobileYT, for: .desktop)
        XCTAssertEqual(desktopYT.host, "www.youtube.com")
        XCTAssertTrue(desktopYT.absoluteString.contains("app=desktop"))
        let backToMobileYT = BrowserTab.adaptedURL(URL(string: "https://www.youtube.com/watch?v=dQw4w9WgXcQ")!, for: .mobile)
        XCTAssertEqual(backToMobileYT.host, "m.youtube.com")

        // Color <-> Hex round-trip for SwiftUI ColorPicker accent chooser
        let orangeHex = Color(hex: "#FF6B00").toHexString()
        XCTAssertEqual(orangeHex, "#FF6B00")
    }

    func testUniversalQRCodeDecoderStandardInvertedAndColored() {
        let payload = "https://parrotweb.example/qr-test?mode=universal"
        let context = CIContext()
        let generator = CIFilter.qrCodeGenerator()
        generator.message = Data(payload.utf8)
        generator.correctionLevel = "H"
        guard let rawQR = generator.outputImage else {
            XCTFail("Failed to generate base QR image")
            return
        }
        let scaled = rawQR.transformed(by: CGAffineTransform(scaleX: 12, y: 12))

        // 1. Standard black-on-white QR code
        guard let standardCG = context.createCGImage(scaled, from: scaled.extent) else {
            XCTFail("Failed to render standard QR")
            return
        }
        XCTAssertEqual(QRCodeImageDecoder.decode(from: standardCG), payload)

        // 2. Inverted white-on-black QR code (dark mode screen)
        let invert = CIFilter.colorInvert()
        invert.inputImage = scaled
        if let invertedCI = invert.outputImage,
           let invertedCG = context.createCGImage(invertedCI, from: invertedCI.extent) {
            XCTAssertEqual(QRCodeImageDecoder.decode(from: invertedCG), payload)
        } else {
            XCTFail("Failed to render inverted QR")
        }

        // 3. Colored / styled QR code (indigo modules on soft light-blue background)
        let falseColor = CIFilter.falseColor()
        falseColor.inputImage = scaled
        falseColor.color0 = CIColor(red: 0.18, green: 0.25, blue: 0.65, alpha: 1.0)
        falseColor.color1 = CIColor(red: 0.85, green: 0.92, blue: 1.0, alpha: 1.0)
        if let coloredCI = falseColor.outputImage,
           let coloredCG = context.createCGImage(coloredCI, from: coloredCI.extent) {
            XCTAssertEqual(QRCodeImageDecoder.decode(from: coloredCG), payload)
        } else {
            XCTFail("Failed to render colored QR")
        }
    }

    @MainActor
    func testBackgroundTabTerminationPreservesURLTitleAndAutoReloadsOnSelect() {
        let suite = "test.bgterm.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ParrotWebBgTerm-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let model = BrowserModel(
            settings: BrowserSettings(defaults: defaults),
            persistence: PersistenceStore(baseDirectory: tempDir)
        )
        let activeTab = model.createTab(mode: .normal, url: URL(string: "https://example.com/active"), select: true)
        let bgURL = URL(string: "https://developer.apple.com/documentation/webkit")!
        let bgTab = model.createTab(mode: .normal, url: bgURL, select: false)
        bgTab.title = "WebKit Documentation"

        // Simulate iPadOS jetsam terminating idle background WebContent process
        bgTab.handleWebContentProcessTermination()

        // URL and title must remain preserved (never reset to nil / "New Tab")
        XCTAssertEqual(bgTab.url, bgURL)
        XCTAssertEqual(bgTab.title, "WebKit Documentation")
        XCTAssertTrue(bgTab.needsReloadAfterTermination)
        XCTAssertEqual(model.activeTabID, activeTab.id)

        // Selecting the background tab clears the pending reload flag and preserves its URL
        model.selectTab(bgTab)
        XCTAssertEqual(model.activeTabID, bgTab.id)
        XCTAssertEqual(bgTab.url, bgURL)
        XCTAssertFalse(bgTab.needsReloadAfterTermination)
    }

    @MainActor
    func testSendAnyTabWithoutSwitchingAndSendImageContextAction() {
        let suite = "test.sendtab.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ParrotWebSendTab-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let model = BrowserModel(
            settings: BrowserSettings(defaults: defaults),
            persistence: PersistenceStore(baseDirectory: tempDir)
        )
        let tabA = model.createTab(mode: .normal, url: URL(string: "https://example.com/current"), select: true)
        let tabBURL = URL(string: "https://wikipedia.org/wiki/Parrot")!
        let tabB = model.createTab(mode: .normal, url: tabBURL, select: false)
        tabB.title = "Parrot - Wikipedia"

        // Opening Send Tab for non-active tab B must NOT switch activeTab away from tab A
        model.presentSendTabSheet(url: tabB.url, title: tabB.title)
        XCTAssertEqual(model.activeTabID, tabA.id)
        if case .sendTab(let targetURL, let targetTitle) = model.activeSheet {
            XCTAssertEqual(targetURL, tabBURL)
            XCTAssertEqual(targetTitle, "Parrot - Wikipedia")
        } else {
            XCTFail("Expected AppSheet.sendTab with tab B URL and title")
        }

        // Send Image context action must open SendTabSheet targeted at the image URL without switching tabs
        let imgURL = URL(string: "https://cdn.example.com/photos/parrot.png")!
        model.handleContextMenuAction(.sendToDevice(imgURL, "parrot.png"))
        XCTAssertEqual(model.activeTabID, tabA.id)
        if case .sendTab(let targetURL, let targetTitle) = model.activeSheet {
            XCTAssertEqual(targetURL, imgURL)
            XCTAssertEqual(targetTitle, "parrot.png")
        } else {
            XCTFail("Expected AppSheet.sendTab with image URL and label")
        }
    }

    @MainActor
    func testLiquidGlassThemeBarTintAndDefaultIntensity() {
        let suite = "test.liquidglass.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let settings = BrowserSettings(defaults: defaults)
        XCTAssertGreaterThanOrEqual(settings.glassIntensity, 0.14)

        let normalChrome = ThemePalette.chromeBackground(for: .normal, colorScheme: .dark, highContrast: false)
        XCTAssertNotEqual(normalChrome, Color.black)

        let glassTint = ThemePalette.liquidGlassBarTint(for: .normal, accent: AccentPreset.green.color, intensity: settings.glassIntensity)
        XCTAssertNotEqual(glassTint.toHexString(), "#000000")

        let statusTintDark = ThemePalette.statusBarBackdropColor(for: .normal, accent: AccentPreset.green.color, colorScheme: .dark, intensity: settings.glassIntensity)
        let statusTintLight = ThemePalette.statusBarBackdropColor(for: .normal, accent: AccentPreset.blue.color, colorScheme: .light, intensity: settings.glassIntensity)
        XCTAssertNotEqual(statusTintDark, Color.black)
        XCTAssertNotEqual(statusTintLight, Color.black)
    }

    @MainActor
    func testChromeCollapseResetsOnTabSwitchAndNavigation() {
        let suite = "test.chromereset.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("pw-chromereset-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let model = BrowserModel(
            settings: BrowserSettings(defaults: defaults),
            persistence: PersistenceStore(baseDirectory: tempDir)
        )
        let tabA = model.createTab(mode: .normal, url: URL(string: "https://example.com/a"), select: true)
        let tabB = model.createTab(mode: .normal, url: URL(string: "https://google.com"), select: false)

        tabB.chromeCollapseProgress = 1.0
        tabB.isChromeCollapsed = true
        model.isFullscreenChromeHidden = true

        // Switching to tabB must always restore expanded floating chrome cleanly
        model.selectTab(tabB)
        XCTAssertEqual(model.activeTabID, tabB.id)
        XCTAssertFalse(model.isFullscreenChromeHidden)
        XCTAssertEqual(tabB.chromeCollapseProgress, 0)
        XCTAssertFalse(tabB.isChromeCollapsed)

        // Navigating to a new URL must also reset collapse state
        tabA.chromeCollapseProgress = 0.8
        tabA.isChromeCollapsed = true
        tabA.load(url: URL(string: "https://example.com/next")!)
        XCTAssertEqual(tabA.chromeCollapseProgress, 0)
        XCTAssertFalse(tabA.isChromeCollapsed)
    }

    @MainActor
    func testParseCSSColorForUnderPageBackground() {
        let darkGoogle = BrowserTab.parseCSSColor("#202124")
        XCTAssertNotNil(darkGoogle)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        XCTAssertTrue(darkGoogle!.getRed(&r, green: &g, blue: &b, alpha: &a))
        XCTAssertEqual(Int(round(r * 255)), 0x20)
        XCTAssertEqual(Int(round(g * 255)), 0x21)
        XCTAssertEqual(Int(round(b * 255)), 0x24)

        let shortWhite = BrowserTab.parseCSSColor("#fff")
        XCTAssertNotNil(shortWhite)

        let rgbColor = BrowserTab.parseCSSColor("rgb(32, 33, 36)")
        XCTAssertNotNil(rgbColor)

        let rgbaOpaque = BrowserTab.parseCSSColor("rgba(255, 255, 255, 1)")
        XCTAssertNotNil(rgbaOpaque)

        XCTAssertNil(BrowserTab.parseCSSColor("rgba(0, 0, 0, 0)"))
        XCTAssertNil(BrowserTab.parseCSSColor("transparent"))
        XCTAssertNil(BrowserTab.parseCSSColor("not-a-color"))
    }

    @MainActor
    func testSendTabEditableDeviceNameAndLivePeerRename() {
        let suite = "test.sendtabname.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let service = SendTabService(defaults: defaults)
        service.updateDeviceName("  KoMix iPad Pro  ")
        XCTAssertEqual(service.deviceName, "KoMix iPad Pro")
        XCTAssertEqual(defaults.string(forKey: SendTabService.deviceNameDefaultsKey), "KoMix iPad Pro")

        // Verify persistence across fresh SendTabService instances
        let reloaded = SendTabService(defaults: defaults)
        XCTAssertEqual(reloaded.deviceName, "KoMix iPad Pro")

        // Verify live peer rename updates cached manual device for matching host:port
        service.addManualDevice(host: "192.168.1.77", port: 45892, name: "Old PC", token: "tok1")
        XCTAssertEqual(service.manualDevices.first?.name, "Old PC")
        service.updatePeerName(host: "192.168.1.77", port: 45892, name: "Gaming PC", platform: "Windows", token: "tok2")
        XCTAssertEqual(service.manualDevices.first?.name, "Gaming PC")
        XCTAssertEqual(service.manualDevices.first?.token, "tok2")
    }

    func testSendTabBuildAndParsePairingURIRoundTrip() {
        let uri = SendTabService.buildPairingURI(
            host: "192.168.1.42",
            port: 45892,
            name: "KoMix iPad Pro",
            platform: "iPadOS",
            token: "abc123def456"
        )
        XCTAssertNotNil(uri)
        XCTAssertTrue(uri!.hasPrefix("parrotweb-pair://192.168.1.42:45892?"))

        let parsed = SendTabService.parsePairingURI(uri!)
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed?.host, "192.168.1.42")
        XCTAssertEqual(parsed?.port, 45892)
        XCTAssertEqual(parsed?.name, "KoMix iPad Pro")
        XCTAssertEqual(parsed?.platform, "iPadOS")
        XCTAssertEqual(parsed?.token, "abc123def456")

        // Invalid host/port returns nil
        XCTAssertNil(SendTabService.buildPairingURI(host: "", port: 45892, name: "Test", platform: "iOS", token: "t"))
        XCTAssertNil(SendTabService.buildPairingURI(host: "192.168.1.42", port: 0, name: "Test", platform: "iOS", token: "t"))
    }
}
