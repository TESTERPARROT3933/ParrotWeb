import Foundation
import Security
import SwiftUI
import UIKit
import WebKit

@MainActor
final class BrowserTab: NSObject, ObservableObject, Identifiable, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, UIScrollViewDelegate {
    let id: UUID
    let mode: BrowsingMode

    @Published var title: String
    @Published var url: URL?
    @Published var isLoading: Bool = false
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var estimatedProgress: Double = 0
    @Published var isSecure: Bool = true
    @Published var certificateInfo: SecurityCertificateInfo?
    @Published var loadError: WebLoadError?
    @Published var pageThemeColor: UIColor?
    private var allowInsecureHTTPHost: String?
    @Published var snapshotImage: UIImage?
    @Published var faviconImage: UIImage?
    @Published var faviconURL: URL?
    @Published var isChromeCollapsed: Bool = false
    @Published var chromeCollapseProgress: CGFloat = 0
    @Published var isInWebFullscreen: Bool = false
    @Published var needsReloadAfterTermination: Bool = false
    private var isExplicitlyNavigatingHome: Bool = false
    @Published var zoomLevel: Double
    @Published var contentMode: SiteContentMode
    @Published var readerModeEnabled: Bool = false
    @Published var forceDarkEnabled: Bool = false
    @Published var isTranslated: Bool = false
    @Published var translatedLanguageCode: String?
    @Published var detectedLanguageCode: String?
    @Published var blockedCount: Int = 0
    @Published var isPinned: Bool
    @Published var groupID: UUID?
    @Published var workspaceID: UUID

    let webView: WKWebView
    private var observations: [NSKeyValueObservation] = []
    private weak var refreshControl: UIRefreshControl?
    private var lastScrollY: CGFloat = 0
    private var dragStartOffsetY: CGFloat = 0
    private var isUserActivelyDragging: Bool = false
    private var lastTouchedImageURL: URL?
    private var lastTouchedImageAt: Date = .distantPast

    // Callbacks wired by BrowserModel
    var onOpenNewTab: ((URL, BrowsingMode) -> Void)?
    var onOpenPopupWebView: ((WKWebView) -> Void)?
    var onClosePopupWebView: ((WKWebView) -> Void)?
    var onImageTapped: ((URL, String) -> Void)?
    var onContextAction: ((ContextMenuAction) -> Void)?
    var onDidCommitNavigation: ((BrowserTab, URL, String) -> Void)?
    var onJSAlert: ((JSAlertRequest) -> Void)?
    var onPermissionPrompt: ((PermissionPromptRequest) -> Void)?
    var onAttachDownload: ((WKDownload, URL?) -> Void)?
    var onRequestSettings: (() -> BrowserSettings)?
    var onWebContentProcessDidTerminate: ((BrowserTab) -> Void)?

    init(
        id: UUID = UUID(),
        mode: BrowsingMode,
        workspaceID: UUID,
        dataStore: WKWebsiteDataStore,
        contentRuleList: WKContentRuleList?,
        initialURL: URL? = nil,
        title: String = "New Tab",
        isPinned: Bool = false,
        groupID: UUID? = nil,
        zoomLevel: Double = 1.0,
        contentMode: SiteContentMode = .auto
    ) {
        self.id = id
        self.mode = mode
        self.workspaceID = workspaceID
        self.title = title
        self.url = initialURL
        self.isPinned = isPinned
        self.groupID = groupID
        self.zoomLevel = zoomLevel
        self.contentMode = contentMode

        let config = WKWebViewConfiguration()
        config.websiteDataStore = dataStore
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        config.allowsAirPlayForMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.isElementFullscreenEnabled = true
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.applicationNameForUserAgent = "Version/17.6 Safari/605.1.15"

        let userContentController = WKUserContentController()
        userContentController.addUserScript(PageScripts.makeTrackerObserverUserScript())
        userContentController.addUserScript(PageScripts.makeWebAuthnFallbackUserScript())
        if let contentRuleList {
            userContentController.add(contentRuleList)
        }
        config.userContentController = userContentController

        self.webView = WKWebView(frame: .zero, configuration: config)
        super.init()

        userContentController.add(self, name: "parrotBridge")
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.customUserAgent = Self.authenticSafariUserAgent(for: contentMode)
        webView.allowsBackForwardNavigationGestures = true
        webView.isFindInteractionEnabled = true
        webView.pageZoom = zoomLevel

        let rc = UIRefreshControl()
        rc.addTarget(self, action: #selector(handlePullToRefresh), for: .valueChanged)
        webView.scrollView.refreshControl = rc
        webView.scrollView.delegate = self
        webView.isOpaque = false
        webView.backgroundColor = .clear
        self.refreshControl = rc

        setupObservers()

        if let initialURL {
            load(url: initialURL)
        }
    }

    deinit {
        observations.forEach { $0.invalidate() }
    }

    private func setupObservers() {
        observations = [
            webView.observe(\.title, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in
                    guard let self else { return }
                    let next = view.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    if !next.isEmpty {
                        self.title = next
                    } else if self.url == nil {
                        self.title = "New Tab"
                    } else if let viewURL = view.url {
                        let host = URLResolver.displayHost(for: viewURL)
                        if !host.isEmpty && self.title == "New Tab" {
                            self.title = host
                        }
                    }
                    // When iOS terminates an idle background WebContent process, view.url and view.title
                    // briefly become nil/empty — preserve existing title so background tabs never reset to "New Tab".
                }
            },
            webView.observe(\.url, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in
                    guard let self else { return }
                    if let nextURL = view.url {
                        self.isExplicitlyNavigatingHome = false
                        self.url = nextURL
                        self.isSecure = nextURL.scheme?.lowercased() == "https"
                    } else if self.isExplicitlyNavigatingHome {
                        self.url = nil
                        self.isSecure = true
                    }
                    // CRITICAL: Never overwrite a non-nil `self.url` with `nil` on WebContent process termination.
                }
            },
            webView.observe(\.isLoading, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.isLoading = view.isLoading
                    if !view.isLoading {
                        self.refreshControl?.endRefreshing()
                    }
                }
            },
            webView.observe(\.canGoBack, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in
                    self?.canGoBack = view.canGoBack
                }
            },
            webView.observe(\.canGoForward, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in
                    self?.canGoForward = view.canGoForward
                }
            },
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in
                    self?.estimatedProgress = view.estimatedProgress
                }
            },
            webView.observe(\.fullscreenState, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in
                    self?.isInWebFullscreen = (view.fullscreenState != .notInFullscreen)
                }
            }
        ]
    }

    @objc private func handlePullToRefresh() {
        let sv = webView.scrollView
        if sv.zoomScale != sv.minimumZoomScale {
            sv.setZoomScale(sv.minimumZoomScale, animated: true)
        }
        reload()
    }

    func updateContentRuleList(_ list: WKContentRuleList?) {
        let controller = webView.configuration.userContentController
        controller.removeAllContentRuleLists()
        if let list {
            controller.add(list)
        }
    }

    func load(url: URL) {
        self.isExplicitlyNavigatingHome = false
        self.needsReloadAfterTermination = false
        self.url = url
        self.loadError = nil
        self.pageThemeColor = nil
        self.webView.underPageBackgroundColor = nil
        self.webView.scrollView.backgroundColor = .clear
        self.isTranslated = false
        self.translatedLanguageCode = nil
        self.readerModeEnabled = false
        self.isUserActivelyDragging = false
        self.lastScrollY = 0
        self.isChromeCollapsed = false
        self.chromeCollapseProgress = 0
        self.blockedCount = 0
        self.faviconImage = url.host.flatMap { FaviconService.shared.cachedImage(forHost: $0) }
        var request = URLRequest(url: url)
        if mode == .parrotMax {
            request.setValue("1", forHTTPHeaderField: "DNT")
            request.setValue("1", forHTTPHeaderField: "Sec-GPC")
        }
        webView.load(request)
    }

    func navigateHome() {
        self.isExplicitlyNavigatingHome = true
        self.needsReloadAfterTermination = false
        self.url = nil
        self.title = "New Tab"
        self.loadError = nil
        self.pageThemeColor = nil
        self.webView.underPageBackgroundColor = nil
        self.webView.scrollView.backgroundColor = .clear
        self.isLoading = false
        self.isSecure = true
        self.isUserActivelyDragging = false
        self.lastScrollY = 0
        self.isChromeCollapsed = false
        self.chromeCollapseProgress = 0
    }

    /// Preserves `url` and `title` when iPadOS/iOS terminates an idle WebContent process,
    /// marking the tab to reload automatically when activated (or immediately if already active).
    func handleWebContentProcessTermination() {
        self.isLoading = false
        self.refreshControl?.endRefreshing()
        guard self.url != nil else { return }
        self.needsReloadAfterTermination = true
        self.onWebContentProcessDidTerminate?(self)
    }

    func reloadIfNeededAfterTermination() {
        guard needsReloadAfterTermination, let targetURL = url else { return }
        needsReloadAfterTermination = false
        if webView.url != nil {
            webView.reload()
        } else {
            load(url: targetURL)
        }
    }

    func loadOverHTTPAllowingInsecure(_ url: URL) {
        self.allowInsecureHTTPHost = url.host?.lowercased()
        load(url: url)
    }

    func expandChrome() {
        isUserActivelyDragging = false
        isChromeCollapsed = false
        chromeCollapseProgress = 0
    }

    nonisolated func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        MainActor.assumeIsolated {
            let startY = scrollView.contentOffset.y
            self.dragStartOffsetY = startY
            self.lastScrollY = startY
            self.isUserActivelyDragging = true
        }
    }

    nonisolated func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        MainActor.assumeIsolated {
            if !decelerate {
                self.isUserActivelyDragging = false
            }
            self.snapChromeCollapse(offsetY: scrollView.contentOffset.y, topInset: scrollView.adjustedContentInset.top)
        }
    }

    nonisolated func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        MainActor.assumeIsolated {
            self.isUserActivelyDragging = false
            self.snapChromeCollapse(offsetY: scrollView.contentOffset.y, topInset: scrollView.adjustedContentInset.top)
        }
    }

    private func snapChromeCollapse(offsetY: CGFloat, topInset: CGFloat = 0) {
        let atTop = (topInset > 0) ? (offsetY + topInset <= 12) : (offsetY <= 12)
        if atTop {
            chromeCollapseProgress = 0
            isChromeCollapsed = false
            return
        }
        let shouldCollapse = chromeCollapseProgress >= 0.45
        chromeCollapseProgress = shouldCollapse ? 1 : 0
        isChromeCollapsed = shouldCollapse
    }

    nonisolated func scrollViewDidScroll(_ scrollView: UIScrollView) {
        MainActor.assumeIsolated {
            guard self.webView.fullscreenState == .notInFullscreen else { return }
            let topInset = scrollView.adjustedContentInset.top
            let bottomInset = scrollView.adjustedContentInset.bottom
            let offsetY = scrollView.contentOffset.y
            let relOffsetY = offsetY + topInset
            let contentHeight = scrollView.contentSize.height
            let frameHeight = scrollView.bounds.height
            let isDragging = scrollView.isDragging
            let isZooming = scrollView.isZooming || scrollView.isZoomBouncing
            let translation = scrollView.panGestureRecognizer.translation(in: scrollView)
            let delta = offsetY - self.lastScrollY
            defer { self.lastScrollY = offsetY }

            let atTop = (topInset > 0) ? (relOffsetY <= 12) : (offsetY <= 12)
            if atTop {
                if self.chromeCollapseProgress != 0 || self.isChromeCollapsed {
                    self.chromeCollapseProgress = 0
                    self.isChromeCollapsed = false
                }
                return
            }
            guard self.url != nil, contentHeight + topInset + bottomInset > frameHeight + 60 else {
                if self.chromeCollapseProgress != 0 || self.isChromeCollapsed {
                    self.chromeCollapseProgress = 0
                    self.isChromeCollapsed = false
                }
                return
            }
            if offsetY + frameHeight >= contentHeight + bottomInset - 8 {
                return
            }
            guard self.isUserActivelyDragging, isDragging, !isZooming else { return }
            guard abs(delta) >= 2 else { return }
            guard abs(translation.y) > abs(translation.x) * 1.2 else { return }

            let collapseDistance: CGFloat = 68
            let nextProgress = min(max(self.chromeCollapseProgress + (delta / collapseDistance), 0), 1)
            self.chromeCollapseProgress = nextProgress
            if nextProgress >= 0.92 {
                self.isChromeCollapsed = true
            } else if nextProgress <= 0.12 {
                self.isChromeCollapsed = false
            }
        }
    }

    private func refreshFavicon() {
        guard let pageURL = webView.url else { return }
        let allowThirdParty = (mode != .parrotMax)
        webView.evaluateJavaScript(PageScripts.extractFaviconURLJS) { [weak self] result, _ in
            let explicitURL = (result as? String).flatMap { $0.isEmpty ? nil : URL(string: $0) }
            Task { @MainActor in
                guard let self else { return }
                self.faviconURL = explicitURL
                if let img = await FaviconService.shared.fetchFavicon(
                    for: pageURL,
                    explicitIconURL: explicitURL,
                    allowThirdPartyFallback: allowThirdParty
                ) {
                    self.faviconImage = img
                }
            }
        }
    }

    func reload() {
        if webView.url != nil {
            webView.reload()
        } else if let url {
            load(url: url)
        }
    }

    func stopLoading() {
        webView.stopLoading()
        refreshControl?.endRefreshing()
    }

    func goBack() {
        if webView.canGoBack { webView.goBack() }
    }

    func goForward() {
        if webView.canGoForward { webView.goForward() }
    }

    func applyZoom(_ zoom: Double) {
        let clamped = min(max(zoom, 0.5), 2.5)
        zoomLevel = clamped
        webView.pageZoom = clamped
    }

    static func adaptedURL(_ url: URL, for contentMode: SiteContentMode) -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let host = components.host?.lowercased() else {
            return url
        }
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let useDesktop = (contentMode == .desktop) || (contentMode == .auto && isPad)
        if useDesktop {
            if host == "m.youtube.com" || host == "mobile.youtube.com" || host == "www.youtube.com" || host == "youtube.com" {
                let hasMobileParam = (components.queryItems ?? []).contains { $0.name.lowercased() == "app" && $0.value?.lowercased() == "m" }
                if host == "m.youtube.com" || host == "mobile.youtube.com" || hasMobileParam {
                    components.host = "www.youtube.com"
                    var items = (components.queryItems ?? []).filter {
                        let name = $0.name.lowercased()
                        return name != "app" && name != "persist_app"
                    }
                    items.append(URLQueryItem(name: "app", value: "desktop"))
                    items.append(URLQueryItem(name: "persist_app", value: "1"))
                    components.queryItems = items
                    return components.url ?? url
                }
            }
        } else if contentMode == .mobile {
            if host == "www.youtube.com" || host == "youtube.com" {
                components.host = "m.youtube.com"
                var items = (components.queryItems ?? []).filter {
                    let name = $0.name.lowercased()
                    return name != "app" && name != "persist_app"
                }
                items.append(URLQueryItem(name: "app", value: "m"))
                components.queryItems = items
                return components.url ?? url
            }
        }
        return url
    }

    func applyContentMode(_ mode: SiteContentMode, reloadIfNeeded: Bool = true) {
        contentMode = mode
        webView.customUserAgent = Self.authenticSafariUserAgent(for: mode)
        if reloadIfNeeded, let current = webView.url {
            let adapted = Self.adaptedURL(current, for: mode)
            if adapted != current {
                load(url: adapted)
            } else {
                webView.reload()
            }
        }
    }

    func setForceDark(_ enabled: Bool) {
        forceDarkEnabled = enabled
        webView.evaluateJavaScript(PageScripts.applyForceDarkJS(enabled: enabled))
    }

    func setReaderMode(_ enabled: Bool, theme: ReaderTheme, font: ReaderFont, fontSize: Double) {
        readerModeEnabled = enabled
        webView.evaluateJavaScript(PageScripts.applyReaderModeJS(enabled: enabled, theme: theme, font: font, fontSize: fontSize))
    }

    func captureSnapshot() {
        guard webView.bounds.width > 0, webView.bounds.height > 0 else { return }
        let config = WKSnapshotConfiguration()
        config.snapshotWidth = 640
        webView.takeSnapshot(with: config) { [weak self] image, _ in
            Task { @MainActor in
                if let image {
                    self?.snapshotImage = image
                }
            }
        }
    }

    func exportPDF() async -> URL? {
        let config = WKPDFConfiguration()
        do {
            let data = try await webView.pdf(configuration: config)
            let safeName = (title.isEmpty ? "ParrotWeb-Page" : title)
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "-")
            let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(safeName).pdf")
            try data.write(to: tempURL, options: [.atomic])
            return tempURL
        } catch {
            return nil
        }
    }

    func printPage() {
        let printController = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = title.isEmpty ? "ParrotWeb Page" : title
        printController.printInfo = info
        printController.printFormatter = webView.viewPrintFormatter()
        printController.present(animated: true, completionHandler: nil)
    }

    func autofill(username: String, password: String) {
        webView.evaluateJavaScript(PageScripts.autofillCredentialsJS(username: username, password: password))
    }

    func countMatches(for query: String, caseSensitive: Bool) async -> Int {
        guard !query.isEmpty else { return 0 }
        let js = PageScripts.findInPageCountJS(query: query, caseSensitive: caseSensitive)
        if let result = try? await webView.evaluateJavaScript(js) as? Int {
            return result
        }
        return 0
    }

    func translatePage(targetLanguageCode: String) async -> Bool {
        guard mode != .parrotMax else { return false }
        let effectiveTarget = L10n.resolveEffectiveLanguageCode(targetLanguageCode)
        guard let raw = try? await webView.evaluateJavaScript(PageScripts.extractTranslatableNodesJS) as? [String],
              !raw.isEmpty else {
            return false
        }

        let separator = "\n[[PW_SEG]]\n"
        var translatedAll = Array(repeating: "", count: raw.count)
        let batchSize = 24
        var batchRanges: [(Int, Int)] = []
        var idx = 0
        while idx < raw.count {
            let end = min(idx + batchSize, raw.count)
            batchRanges.append((idx, end))
            idx = end
        }

        var detectedSource: String?
        await withTaskGroup(of: (Int, [String], String?).self) { group in
            for (start, end) in batchRanges {
                let slice = Array(raw[start..<end])
                let joined = slice.joined(separator: separator)
                group.addTask {
                    if let result = await Self.requestTranslation(text: joined, targetLanguage: effectiveTarget) {
                        let parts = result.text.components(separatedBy: "[[PW_SEG]]")
                        var mapped: [String] = []
                        for offset in 0..<slice.count {
                            let piece = offset < parts.count
                                ? parts[offset].trimmingCharacters(in: .whitespacesAndNewlines)
                                : slice[offset]
                            mapped.append(piece.isEmpty ? slice[offset] : piece)
                        }
                        return (start, mapped, result.detectedLanguage)
                    }
                    return (start, slice, nil)
                }
            }

            for await (start, mapped, detected) in group {
                if detectedSource == nil, let detected, !detected.isEmpty {
                    detectedSource = detected
                }
                for (offset, val) in mapped.enumerated() where start + offset < translatedAll.count {
                    translatedAll[start + offset] = val
                }
            }
        }

        _ = try? await webView.evaluateJavaScript(PageScripts.applyTranslatedTextsJS(translatedAll))
        _ = try? await webView.evaluateJavaScript(PageScripts.installTranslationMutationObserverJS)
        self.isTranslated = true
        self.translatedLanguageCode = effectiveTarget
        if let detectedSource {
            self.detectedLanguageCode = detectedSource
        }
        return true
    }

    func selectedOrExcerptTextForTranslation() async -> String {
        let js = """
        (function() {
          var sel = window.getSelection ? String(window.getSelection()).trim() : '';
          if (sel.length > 0) return sel.slice(0, 2000);
          var body = document.body ? (document.body.innerText || '').trim() : '';
          return body.slice(0, 1200);
        })();
        """
        return (try? await webView.evaluateJavaScript(js) as? String) ?? ""
    }

    func restoreOriginalPage() {
        webView.evaluateJavaScript(PageScripts.restoreTranslatedPageJS)
        isTranslated = false
        translatedLanguageCode = nil
    }

    private struct TranslationAPIResult {
        let text: String
        let detectedLanguage: String?
    }

    private static func requestTranslation(text: String, targetLanguage: String) async -> TranslationAPIResult? {
        guard var components = URLComponents(string: "https://translate.googleapis.com/translate_a/single") else {
            return nil
        }
        components.queryItems = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: "auto"),
            URLQueryItem(name: "tl", value: targetLanguage),
            URLQueryItem(name: "dt", value: "t"),
            URLQueryItem(name: "q", value: text)
        ]
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            guard let root = try JSONSerialization.jsonObject(with: data) as? [Any],
                  let sentences = root.first as? [Any] else {
                return nil
            }
            let pieces = sentences.compactMap { item -> String? in
                guard let pair = item as? [Any], let translated = pair.first as? String else { return nil }
                return translated
            }
            let detected = root.count > 2 ? (root[2] as? String) : nil
            return TranslationAPIResult(text: pieces.joined(), detectedLanguage: detected)
        } catch {
            return nil
        }
    }

    private func inspectServerTrust() {
        guard let currentURL = webView.url else {
            certificateInfo = nil
            return
        }
        let host = currentURL.host ?? currentURL.absoluteString
        let secure = currentURL.scheme?.lowercased() == "https"
        guard secure, let trust = webView.serverTrust else {
            certificateInfo = SecurityCertificateInfo(
                host: host,
                isSecure: secure,
                protocolDescription: secure ? "TLS / HTTPS" : "Unencrypted HTTP",
                subjectSummary: host,
                issuerSummary: secure ? "Verified by system trust store" : "None",
                validFrom: "-",
                validUntil: "-",
                certificateCount: 0
            )
            return
        }

        let chain = (SecTrustCopyCertificateChain(trust) as? [SecCertificate]) ?? []
        let leafSummary = chain.first.flatMap { SecCertificateCopySubjectSummary($0) as String? } ?? host
        let issuerSummary = chain.count > 1
            ? (SecCertificateCopySubjectSummary(chain[1]) as String? ?? "Trusted Certificate Authority")
            : "Trusted Root CA"

        certificateInfo = SecurityCertificateInfo(
            host: host,
            isSecure: true,
            protocolDescription: "TLS 1.3 / HTTPS",
            subjectSummary: leafSummary,
            issuerSummary: issuerSummary,
            validFrom: "Verified",
            validUntil: "Active",
            certificateCount: chain.count
        )
    }

    // MARK: - WKScriptMessageHandler

    nonisolated func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "parrotBridge",
              let body = message.body as? [String: Any],
              let type = body["type"] as? String else { return }

        if type == "blockedCount", let count = body["count"] as? Int {
            Task { @MainActor in
                self.blockedCount = max(self.blockedCount, count)
            }
        } else if type == "contextImage", let urlString = body["url"] as? String {
            Task { @MainActor in
                if !urlString.isEmpty, let parsed = URL(string: urlString) {
                    self.lastTouchedImageURL = parsed
                    self.lastTouchedImageAt = Date()
                } else {
                    self.lastTouchedImageURL = nil
                }
            }
        } else if type == "imageTapped", let urlString = body["url"] as? String, let parsed = URL(string: urlString) {
            let alt = (body["alt"] as? String) ?? ""
            Task { @MainActor in
                if self.onRequestSettings?().tapImageActionsEnabled ?? true {
                    self.onImageTapped?(parsed, alt)
                }
            }
        } else if type == "dynamicContentAdded" {
            Task { @MainActor in
                if self.isTranslated, let target = self.translatedLanguageCode {
                    _ = await self.translatePage(targetLanguageCode: target)
                }
            }
        }
    }

    static func authenticSafariUserAgent(for contentMode: SiteContentMode) -> String {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let useDesktop = (contentMode == .desktop) || (contentMode == .auto && isPad)
        if useDesktop {
            // Desktop Safari 17.6 UA without Mobile/15E148:
            // - Keeps Desktop YouTube on www.youtube.com (any Mobile/ token triggers 302 -> m.youtube.com)
            // - Keeps accounts.meta.com/passkey/iframe/assert/ returning HTTP 200 (Safari 18+ Desktop gets 400 XFO DENY)
            return "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.6 Safari/605.1.15"
        }
        return "Mozilla/5.0 (iPhone; CPU iPhone OS 18_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Mobile/15E148 Safari/605.1.15"
    }

    // MARK: - WKNavigationDelegate

    nonisolated func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        preferences: WKWebpagePreferences,
        decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void
    ) {
        Task { @MainActor in
            let host = navigationAction.request.url?.host
            let settings = self.onRequestSettings?()
            preferences.allowsContentJavaScript = settings?.javascriptAllowed(forHost: host) ?? true
            let effectiveContentMode: SiteContentMode = {
                if self.contentMode != .auto { return self.contentMode }
                return settings?.contentMode(forHost: host) ?? .auto
            }()
            switch effectiveContentMode {
            case .desktop:
                preferences.preferredContentMode = .desktop
            case .mobile:
                preferences.preferredContentMode = .mobile
            case .auto:
                preferences.preferredContentMode = .recommended
            }

            let desiredUA = Self.authenticSafariUserAgent(for: effectiveContentMode)
            if webView.customUserAgent != desiredUA {
                webView.customUserAgent = desiredUA
            }

            if navigationAction.shouldPerformDownload {
                decisionHandler(.download, preferences)
                return
            }

            if let targetURL = navigationAction.request.url {
                let scheme = (targetURL.scheme ?? "").lowercased()
                if scheme == "mailto" || scheme == "tel" || scheme == "sms" || scheme == "facetime" {
                    decisionHandler(.cancel, preferences)
                    UIApplication.shared.open(targetURL)
                    return
                }
                // Cancel non-web app deep-link schemes (e.g. instagram://, fb://, itms-apps://, intent://)
                // so social/login pages stay in ParrotWeb and never trigger NSURLErrorUnsupportedURL (-1002).
                let allowedWebSchemes: Set<String> = ["http", "https", "about", "data", "blob", "javascript", "file"]
                if !scheme.isEmpty && !allowedWebSchemes.contains(scheme) {
                    decisionHandler(.cancel, preferences)
                    return
                }

                // Never cancel & re-GET non-GET requests (POST login forms, SAML assertions, OAuth callbacks)
                // and never rewrite OAuth/SSO URLs so auth state & browser security checks stay 100% intact.
                let method = (navigationAction.request.httpMethod ?? "GET").uppercased()
                let isExplicitHTTPBypass = (targetURL.scheme?.lowercased() == "http")
                    && (targetURL.host?.lowercased() == self.allowInsecureHTTPHost)
                if method == "GET",
                   navigationAction.targetFrame?.isMainFrame == true,
                   !URLResolver.isOAuthURL(targetURL),
                   !isExplicitHTTPBypass {
                    let httpsOnly = settings?.httpsOnlyEnabled ?? false
                    var sanitized = URLResolver.sanitizeURL(targetURL, mode: self.mode, httpsOnly: httpsOnly)
                    if self.mode == .normal && (settings?.stripTrackingParamsNormalMode ?? false) {
                        sanitized = URLResolver.stripTrackingParameters(from: sanitized)
                    }
                    // Upgrade stuck m.youtube.com tabs/links back to desktop YouTube when Desktop mode is active
                    if effectiveContentMode == .desktop || (effectiveContentMode == .auto && UIDevice.current.userInterfaceIdiom == .pad) {
                        sanitized = Self.adaptedURL(sanitized, for: effectiveContentMode)
                    }
                    if sanitized != targetURL {
                        decisionHandler(.cancel, preferences)
                        if webView === self.webView {
                            self.load(url: sanitized)
                        } else {
                            webView.load(URLRequest(url: sanitized))
                        }
                        return
                    }
                }
            }

            decisionHandler(.allow, preferences)
        }
    }

    nonisolated func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
    ) {
        if !navigationResponse.canShowMIMEType {
            decisionHandler(.download)
            return
        }
        if let httpResponse = navigationResponse.response as? HTTPURLResponse,
           let disposition = httpResponse.value(forHTTPHeaderField: "Content-Disposition")?.lowercased(),
           disposition.contains("attachment") {
            decisionHandler(.download)
            return
        }
        decisionHandler(.allow)
    }

    nonisolated func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        Task { @MainActor in
            self.onAttachDownload?(download, navigationAction.request.url)
        }
    }

    nonisolated func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        Task { @MainActor in
            self.onAttachDownload?(download, navigationResponse.response.url)
        }
    }

    nonisolated func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        Task { @MainActor in
            guard webView === self.webView else { return }
            self.loadError = nil
            // Auto-expand floating toolbars when navigating to a new page so pages never open stuck collapsed
            self.isUserActivelyDragging = false
            self.lastScrollY = webView.scrollView.contentOffset.y
            self.chromeCollapseProgress = 0
            self.isChromeCollapsed = false
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            guard webView === self.webView else { return }
            self.loadError = nil
            self.needsReloadAfterTermination = false
            self.refreshControl?.endRefreshing()
            self.inspectServerTrust()
            let sv = webView.scrollView
            let topInset = sv.adjustedContentInset.top
            let atTop = (topInset > 0) ? (sv.contentOffset.y + topInset <= 24) : (sv.contentOffset.y <= 24)
            if atTop {
                self.isUserActivelyDragging = false
                self.chromeCollapseProgress = 0
                self.isChromeCollapsed = false
            }
            let host = webView.url?.host
            if let settings = self.onRequestSettings?() {
                webView.allowsBackForwardNavigationGestures = settings.edgeSwipeNavigationEnabled
                webView.scrollView.refreshControl = settings.pullToRefreshEnabled ? self.refreshControl : nil
                let targetZoom = settings.zoom(forHost: host)
                self.applyZoom(targetZoom)
                let dark = settings.forceDark(forHost: host)
                if dark || self.forceDarkEnabled {
                    self.setForceDark(dark)
                }
                if self.mode != .parrotMax, settings.translationRule(forHost: host) == .always {
                    let target = settings.preferredTranslateTargetCode == L10n.systemLanguageCode
                        ? settings.effectiveLanguageCode
                        : settings.preferredTranslateTargetCode
                    Task { _ = await self.translatePage(targetLanguageCode: target) }
                }
            }
            if let currentURL = webView.url {
                self.onDidCommitNavigation?(self, currentURL, self.title)
            }
            self.samplePageThemeColor()
            self.refreshFavicon()
            self.captureSnapshot()
        }
    }

    /// Samples `<meta name="theme-color">` or computed `body`/`html` background color
    /// so the top safe-area & overscroll region match the active website instead of showing a black box.
    func samplePageThemeColor() {
        let js = """
        (function() {
          try {
            var isDark = window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches;
            var metas = document.querySelectorAll('meta[name="theme-color"]');
            for (var i = 0; i < metas.length; i++) {
              var m = metas[i];
              var media = m.getAttribute('media');
              var content = (m.getAttribute('content') || '').trim();
              if (!content) continue;
              if (!media || (window.matchMedia && window.matchMedia(media).matches)) {
                return content;
              }
            }
            var body = document.body;
            if (body) {
              var bc = getComputedStyle(body).backgroundColor || '';
              if (bc && bc !== 'transparent' && !/^rgba\\(\\s*\\d+\\s*,\\s*\\d+\\s*,\\s*\\d+\\s*,\\s*0(\\.0+)?\\s*\\)$/i.test(bc)) {
                return bc;
              }
            }
            var root = document.documentElement;
            if (root) {
              var rc = getComputedStyle(root).backgroundColor || '';
              if (rc && rc !== 'transparent' && !/^rgba\\(\\s*\\d+\\s*,\\s*\\d+\\s*,\\s*\\d+\\s*,\\s*0(\\.0+)?\\s*\\)$/i.test(rc)) {
                return rc;
              }
            }
            return isDark ? '#202124' : '#FFFFFF';
          } catch (e) { return ''; }
        })();
        """
        webView.evaluateJavaScript(js) { [weak self] result, _ in
            guard let raw = result as? String,
                  let color = Self.parseCSSColor(raw) else { return }
            Task { @MainActor in
                guard let self else { return }
                self.pageThemeColor = color
                self.webView.underPageBackgroundColor = color
                self.webView.scrollView.backgroundColor = color
            }
        }
    }

    static func parseCSSColor(_ raw: String) -> UIColor? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !s.isEmpty, s != "transparent" else { return nil }

        if s.hasPrefix("#") {
            let hex = String(s.dropFirst())
            var val: UInt64 = 0
            guard Scanner(string: hex).scanHexInt64(&val) else { return nil }
            switch hex.count {
            case 3:
                let r = CGFloat((val >> 8) & 0xF) / 15.0
                let g = CGFloat((val >> 4) & 0xF) / 15.0
                let b = CGFloat(val & 0xF) / 15.0
                return UIColor(red: r, green: g, blue: b, alpha: 1.0)
            case 6:
                let r = CGFloat((val >> 16) & 0xFF) / 255.0
                let g = CGFloat((val >> 8) & 0xFF) / 255.0
                let b = CGFloat(val & 0xFF) / 255.0
                return UIColor(red: r, green: g, blue: b, alpha: 1.0)
            case 8:
                let r = CGFloat((val >> 24) & 0xFF) / 255.0
                let g = CGFloat((val >> 16) & 0xFF) / 255.0
                let b = CGFloat((val >> 8) & 0xFF) / 255.0
                let a = CGFloat(val & 0xFF) / 255.0
                if a <= 0.01 { return nil }
                return UIColor(red: r, green: g, blue: b, alpha: a)
            default:
                return nil
            }
        }

        if (s.hasPrefix("rgb(") || s.hasPrefix("rgba(")) && s.hasSuffix(")") {
            guard let openIdx = s.firstIndex(of: "("), let closeIdx = s.lastIndex(of: ")") else { return nil }
            let inner = s[s.index(after: openIdx)..<closeIdx]
            let parts = inner
                .replacingOccurrences(of: "/", with: ",")
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            guard parts.count >= 3,
                  let r = Double(parts[0]),
                  let g = Double(parts[1]),
                  let b = Double(parts[2]) else { return nil }
            let a = parts.count >= 4 ? (Double(parts[3]) ?? 1.0) : 1.0
            if a <= 0.01 { return nil }
            return UIColor(
                red: CGFloat(max(0, min(255, r)) / 255.0),
                green: CGFloat(max(0, min(255, g)) / 255.0),
                blue: CGFloat(max(0, min(255, b)) / 255.0),
                alpha: CGFloat(max(0, min(1, a)))
            )
        }
        return nil
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in
            guard webView === self.webView else { return }
            self.refreshControl?.endRefreshing()
            if !WebLoadError.shouldIgnore(error) {
                self.loadError = WebLoadError.classify(error, failingURL: self.url ?? webView.url)
            }
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in
            guard webView === self.webView else { return }
            self.refreshControl?.endRefreshing()
            if !WebLoadError.shouldIgnore(error) {
                self.loadError = WebLoadError.classify(error, failingURL: self.url ?? webView.url)
            }
        }
    }

    nonisolated func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        Task { @MainActor in
            guard webView === self.webView else { return }
            self.handleWebContentProcessTermination()
        }
    }

    // MARK: - WKUIDelegate

    nonisolated func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        // Explicit popup dimensions (window.open with width/height) or OAuth/SSO/login URLs
        // MUST open as a real child WKWebView preserving `window.opener`, `postMessage`, cookies, and `window.close()`.
        let hasPopupFeatures = (windowFeatures.width != nil || windowFeatures.height != nil)
        let isFromPopup = MainActor.assumeIsolated { webView !== self.webView }

        if !hasPopupFeatures,
           !isFromPopup,
           navigationAction.navigationType == .linkActivated,
           let targetURL = navigationAction.request.url,
           !URLResolver.isOAuthURL(targetURL) {
            Task { @MainActor in
                self.onOpenNewTab?(targetURL, self.mode)
            }
            return nil
        }

        // Respect user's Block Pop-ups setting for non-auth popups, while ALWAYS allowing OAuth/SSO logins
        let shouldBlockNonAuthPopup = MainActor.assumeIsolated { () -> Bool in
            let block = self.onRequestSettings?().blockPopups ?? false
            guard block, !isFromPopup else { return false }
            if let url = navigationAction.request.url, URLResolver.isOAuthURL(url) {
                return false
            }
            return navigationAction.navigationType != .linkActivated
        }
        if shouldBlockNonAuthPopup {
            return nil
        }

        // For window.open() / OAuth / SSO / social / banking / web logins:
        // MUST synchronously return a WKWebView built with the EXACT `configuration` WebKit passed in
        // so `window.opener`, `postMessage`, cookies, and `window.close()` work natively!
        return MainActor.assumeIsolated {
            let popup = WKWebView(frame: .zero, configuration: configuration)
            popup.navigationDelegate = self
            popup.uiDelegate = self
            popup.allowsBackForwardNavigationGestures = true
            popup.customUserAgent = webView.customUserAgent
            self.onOpenPopupWebView?(popup)
            return popup
        }
    }

    nonisolated func webViewDidClose(_ webView: WKWebView) {
        Task { @MainActor in
            if webView !== self.webView {
                self.onClosePopupWebView?(webView)
            }
        }
    }

    nonisolated func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping () -> Void
    ) {
        Task { @MainActor in
            let req = JSAlertRequest(
                kind: .alert,
                host: frame.request.url?.host ?? "Website",
                message: message
            ) { _, _ in
                completionHandler()
            }
            self.onJSAlert?(req)
        }
    }

    nonisolated func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (Bool) -> Void
    ) {
        Task { @MainActor in
            let req = JSAlertRequest(
                kind: .confirm,
                host: frame.request.url?.host ?? "Website",
                message: message
            ) { confirmed, _ in
                completionHandler(confirmed)
            }
            self.onJSAlert?(req)
        }
    }

    nonisolated func webView(
        _ webView: WKWebView,
        runJavaScriptTextInputPanelWithPrompt prompt: String,
        defaultText: String?,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (String?) -> Void
    ) {
        Task { @MainActor in
            let req = JSAlertRequest(
                kind: .prompt(defaultText: defaultText ?? ""),
                host: frame.request.url?.host ?? "Website",
                message: prompt
            ) { confirmed, text in
                completionHandler(confirmed ? text : nil)
            }
            self.onJSAlert?(req)
        }
    }

    nonisolated func webView(
        _ webView: WKWebView,
        requestMediaCapturePermissionFor origin: WKSecurityOrigin,
        initiatedByFrame frame: WKFrameInfo,
        type: WKMediaCaptureType,
        decisionHandler: @escaping (WKPermissionDecision) -> Void
    ) {
        let mediaLabel: String
        switch type {
        case .camera: mediaLabel = "Camera"
        case .microphone: mediaLabel = "Microphone"
        case .cameraAndMicrophone: mediaLabel = "Camera & Microphone"
        @unknown default: mediaLabel = "Media"
        }
        Task { @MainActor in
            let request = PermissionPromptRequest(
                host: origin.host,
                mediaDescription: mediaLabel
            ) { allowed in
                decisionHandler(allowed ? .grant : .deny)
            }
            self.onPermissionPrompt?(request)
        }
    }

    nonisolated func webView(
        _ webView: WKWebView,
        contextMenuConfigurationForElement elementInfo: WKContextMenuElementInfo,
        completionHandler: @escaping (UIContextMenuConfiguration?) -> Void
    ) {
        let linkURL = elementInfo.linkURL
        Task { @MainActor in
            let imageURL: URL? = (Date().timeIntervalSince(self.lastTouchedImageAt) < 4.0) ? self.lastTouchedImageURL : nil
            guard linkURL != nil || imageURL != nil else {
                completionHandler(nil)
                return
            }

            let title = linkURL?.host ?? imageURL?.host ?? "Item"
            let config = UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
                var actions: [UIAction] = []

                if let imageURL {
                    let imageLabel = imageURL.lastPathComponent.isEmpty ? (imageURL.host ?? "Image") : imageURL.lastPathComponent
                    actions.append(contentsOf: [
                        UIAction(title: "Open Image in New Tab", image: UIImage(systemName: "photo.on.rectangle")) { _ in
                            Task { @MainActor in self?.onContextAction?(.openInNewTab(imageURL)) }
                        },
                        UIAction(title: "Save Image to Photos", image: UIImage(systemName: "square.and.arrow.down")) { _ in
                            Task { @MainActor in self?.onContextAction?(.saveImage(imageURL)) }
                        },
                        UIAction(title: "Send Image to Device", image: UIImage(systemName: "paperplane")) { _ in
                            Task { @MainActor in self?.onContextAction?(.sendToDevice(imageURL, imageLabel)) }
                        },
                        UIAction(title: "Copy Image Address", image: UIImage(systemName: "doc.on.doc")) { _ in
                            Task { @MainActor in self?.onContextAction?(.copyLink(imageURL)) }
                        }
                    ])
                }

                if let linkURL {
                    actions.append(contentsOf: [
                        UIAction(title: "Open Link in New Tab", image: UIImage(systemName: "plus.square.on.square")) { _ in
                            Task { @MainActor in self?.onContextAction?(.openInNewTab(linkURL)) }
                        },
                        UIAction(title: "Open in Incognito", image: UIImage(systemName: "eye.slash")) { _ in
                            Task { @MainActor in self?.onContextAction?(.openInIncognito(linkURL)) }
                        },
                        UIAction(title: "Open in Parrot Mode", image: UIImage(systemName: "shield.lefthalf.filled")) { _ in
                            Task { @MainActor in self?.onContextAction?(.openInParrotMode(linkURL)) }
                        }
                    ])

                    if UIDevice.current.userInterfaceIdiom == .pad {
                        actions.append(UIAction(title: "Open in Split View", image: UIImage(systemName: "rectangle.split.2x1")) { _ in
                            Task { @MainActor in self?.onContextAction?(.openInSplitView(linkURL)) }
                        })
                    }

                    actions.append(contentsOf: [
                        UIAction(title: "Send Link to Device", image: UIImage(systemName: "paperplane")) { _ in
                            Task { @MainActor in self?.onContextAction?(.sendToDevice(linkURL, linkURL.host ?? "Link")) }
                        },
                        UIAction(title: "Copy Link", image: UIImage(systemName: "link")) { _ in
                            Task { @MainActor in self?.onContextAction?(.copyLink(linkURL)) }
                        },
                        UIAction(title: "Share", image: UIImage(systemName: "square.and.arrow.up")) { _ in
                            Task { @MainActor in self?.onContextAction?(.shareURL(linkURL)) }
                        },
                        UIAction(title: "Create QR Code", image: UIImage(systemName: "qrcode")) { _ in
                            Task { @MainActor in self?.onContextAction?(.createQRCode(linkURL, linkURL.host ?? "Link")) }
                        }
                    ])
                } else if let imageURL {
                    actions.append(UIAction(title: "Share Image Link", image: UIImage(systemName: "square.and.arrow.up")) { _ in
                        Task { @MainActor in self?.onContextAction?(.shareURL(imageURL)) }
                    })
                }

                return UIMenu(title: title, children: actions)
            }
            completionHandler(config)
        }
    }
}
