import SwiftUI
import UIKit
import WebKit

struct BrowserRootView: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var settings: BrowserSettings
    @ObservedObject private var sendTabService: SendTabService
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var jsPromptInput: String = ""

    init(model: BrowserModel, settings: BrowserSettings) {
        self.model = model
        self.settings = settings
        self.sendTabService = model.sendTabService
    }

    var body: some View {
        ZStack {
            Group {
                if horizontalSizeClass == .regular {
                    IPadBrowserShell(model: model, settings: settings)
                } else {
                    IPhoneBrowserShell(model: model, settings: settings)
                }
            }

            // Incoming Send Tab banner (Liquid Glass)
            VStack {
                if let incoming = sendTabService.incomingTab {
                    HStack(spacing: 12) {
                        Image(systemName: "paperplane.circle.fill")
                            .font(.title3)
                            .foregroundStyle(settings.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Tab from \(incoming.senderName)")
                                .font(.caption.weight(.semibold))
                            Text(incoming.title.isEmpty ? incoming.url.absoluteString : incoming.title)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        Button("Open") {
                            _ = model.createTab(mode: model.activeMode, url: incoming.url, select: true)
                            sendTabService.incomingTab = nil
                        }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)

                        Button {
                            sendTabService.incomingTab = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .liquidGlass(cornerRadius: 18, tint: settings.accentColor, tintOpacity: 0.08)
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .frame(maxWidth: 460)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
                Spacer()
            }

            // Bottom Toast (Liquid Glass)
            VStack {
                Spacer()
                if let toast = model.toastMessage {
                    Text(toast)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .liquidGlassCapsule(tint: settings.accentColor, tintOpacity: 0.06)
                        .padding(.bottom, horizontalSizeClass == .regular ? 24 : 84)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }

            if model.accountStore.isActiveAccountLocked {
                AccountLockOverlayView(store: model.accountStore)
                    .transition(.opacity)
            }
        }
        .statusBarHidden(model.isFullscreenChromeHidden)
        .animation(settings.reducedMotion ? nil : .easeInOut(duration: 0.2), value: model.toastMessage)
        .animation(settings.reducedMotion ? nil : .spring(response: 0.32, dampingFraction: 0.85), value: sendTabService.incomingTab)
        .sheet(item: $model.activeSheet) { sheet in
            sheetContent(for: sheet)
                .environment(\.layoutDirection, settings.layoutDirection)
                .tint(settings.accentColor)
                .presentationBackground(.ultraThinMaterial)
                .presentationCornerRadius(28)
        }
        .fullScreenCover(isPresented: $model.isTabSwitcherPresented) {
            TabSwitcherView(model: model, settings: settings)
                .environment(\.layoutDirection, settings.layoutDirection)
                .tint(settings.accentColor)
        }
        .confirmationDialog(
            model.tappedImageAlt.isEmpty ? (model.tappedImageURL?.host ?? "Image") : model.tappedImageAlt,
            isPresented: Binding(
                get: { model.tappedImageURL != nil },
                set: { if !$0 { model.tappedImageURL = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let imgURL = model.tappedImageURL {
                let imgTitle = model.tappedImageAlt.isEmpty
                    ? (imgURL.lastPathComponent.isEmpty ? (imgURL.host ?? "Image") : imgURL.lastPathComponent)
                    : model.tappedImageAlt
                Button("Open Image in New Tab") {
                    model.handleContextMenuAction(.openInNewTab(imgURL))
                    model.tappedImageURL = nil
                }
                Button("Save Image to Photos") {
                    model.handleContextMenuAction(.saveImage(imgURL))
                    model.tappedImageURL = nil
                }
                ForEach(sendTabService.allDevices.prefix(3)) { device in
                    Button("Send Image to \(device.name)") {
                        model.sendItemToDevice(url: imgURL, title: imgTitle, device: device)
                        model.tappedImageURL = nil
                    }
                }
                Button("Send Image to Device...") {
                    model.handleContextMenuAction(.sendToDevice(imgURL, imgTitle))
                    model.tappedImageURL = nil
                }
                Button("Copy Image Address") {
                    model.handleContextMenuAction(.copyLink(imgURL))
                    model.tappedImageURL = nil
                }
                Button("Share Image Link") {
                    model.handleContextMenuAction(.shareURL(imgURL))
                    model.tappedImageURL = nil
                }
                Button("Create QR Code") {
                    model.handleContextMenuAction(.createQRCode(imgURL, model.tappedImageAlt.isEmpty ? "Image" : model.tappedImageAlt))
                    model.tappedImageURL = nil
                }
            }
            Button("Cancel", role: .cancel) {
                model.tappedImageURL = nil
            }
        }
        .sheet(isPresented: Binding(
            get: { !model.popupWebViews.isEmpty },
            set: { if !$0 { model.popupWebViews.removeAll() } }
        )) {
            if let popupWebView = model.activePopupWebView {
                LivePopupWebViewSheet(webView: popupWebView) {
                    model.popupWebViews.removeAll { $0 === popupWebView }
                }
                .id(ObjectIdentifier(popupWebView))
            }
        }
        .sheet(isPresented: Binding(
            get: { model.shareItems != nil },
            set: { if !$0 { model.shareItems = nil } }
        )) {
            if let items = model.shareItems {
                ShareActivitySheet(items: items)
            }
        }
        .alert(
            model.jsAlert?.host ?? "Website",
            isPresented: Binding(
                get: { model.jsAlert != nil },
                set: { if !$0 { model.jsAlert = nil } }
            ),
            presenting: model.jsAlert
        ) { req in
            switch req.kind {
            case .alert:
                Button("OK") {
                    req.onComplete(true, nil)
                    model.jsAlert = nil
                }
            case .confirm:
                Button("Cancel", role: .cancel) {
                    req.onComplete(false, nil)
                    model.jsAlert = nil
                }
                Button("OK") {
                    req.onComplete(true, nil)
                    model.jsAlert = nil
                }
            case .prompt(let defaultText):
                TextField(defaultText, text: $jsPromptInput)
                Button("Cancel", role: .cancel) {
                    req.onComplete(false, nil)
                    model.jsAlert = nil
                }
                Button("OK") {
                    req.onComplete(true, jsPromptInput)
                    model.jsAlert = nil
                }
            }
        } message: { req in
            Text(req.message)
        }
        .onChange(of: model.jsAlert?.id) { _, _ in
            if case .prompt(let defaultText) = model.jsAlert?.kind {
                jsPromptInput = defaultText
            }
        }
        .alert(
            "Permission Request",
            isPresented: Binding(
                get: { model.permissionPrompt != nil },
                set: { if !$0 { model.permissionPrompt = nil } }
            ),
            presenting: model.permissionPrompt
        ) { req in
            Button("Deny", role: .cancel) {
                req.onDecision(false)
                model.permissionPrompt = nil
            }
            Button("Allow") {
                req.onDecision(true)
                model.permissionPrompt = nil
            }
        } message: { req in
            Text("\(req.host) wants to access your \(req.mediaDescription).")
        }
    }

    @ViewBuilder
    private func sheetContent(for sheet: AppSheet) -> some View {
        switch sheet {
        case .tabSwitcher:
            TabSwitcherView(model: model, settings: settings)
        case .bookmarksHistory:
            BookmarksHistorySheet(model: model)
        case .downloads:
            DownloadsSheet(downloadManager: model.downloadManager)
        case .passwordVault:
            PasswordVaultSheet(model: model, vault: model.passwordVault)
        case .settings:
            SettingsView(model: model, settings: settings)
        case .qrGenerator(let url, let title):
            QRCodeGeneratorSheet(urlString: url, title: title)
        case .qrScanner:
            QRCodeScannerSheet { scanned in
                model.activeSheet = nil
                if !model.handlePairingQR(scanned) {
                    model.submitOmnibox(scanned)
                }
            }
        case .translate:
            TranslateSheet(model: model)
        case .commandPalette:
            CommandPaletteSheet(model: model)
        case .certificate:
            CertificateInspectorSheet(tab: model.activeTab)
        case .readerOptions:
            ReaderOptionsSheet(model: model, settings: settings)
        case .sidePanel:
            NavigationStack {
                SidePanelView(model: model)
                    .navigationTitle("Side Panel")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Done") { model.activeSheet = nil }
                        }
                    }
            }
        case .pageMenu:
            PageToolsMenuSheet(model: model, settings: settings)
        case .sendTab(let url, let title):
            SendTabSheet(model: model, service: model.sendTabService, targetURL: url, targetTitle: title)
        case .account:
            AccountSheet(model: model, store: model.accountStore, sendTabService: model.sendTabService)
        case .oauthPopup(let url):
            OAuthPopupSheet(url: url, dataStore: model.dataStore(for: model.activeMode))
        }
    }
}

struct ShareActivitySheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

@MainActor
private final class PopupWebViewObserver: ObservableObject {
    @Published var hostTitle: String = "Sign In"
    @Published var isSecure: Bool = true
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var isLoading: Bool = false
    @Published var estimatedProgress: Double = 0

    private var observations: [NSKeyValueObservation] = []

    init(webView: WKWebView) {
        update(from: webView)
        observations = [
            webView.observe(\.url, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in self?.update(from: view) }
            },
            webView.observe(\.title, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in self?.update(from: view) }
            },
            webView.observe(\.canGoBack, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in self?.canGoBack = view.canGoBack }
            },
            webView.observe(\.canGoForward, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in self?.canGoForward = view.canGoForward }
            },
            webView.observe(\.isLoading, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in self?.isLoading = view.isLoading }
            },
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] view, _ in
                Task { @MainActor in self?.estimatedProgress = view.estimatedProgress }
            }
        ]
    }

    deinit {
        observations.forEach { $0.invalidate() }
    }

    private func update(from webView: WKWebView) {
        let host = webView.url?.host ?? ""
        if !host.isEmpty {
            hostTitle = host
        } else if let title = webView.title, !title.isEmpty {
            hostTitle = title
        } else {
            hostTitle = "Sign In"
        }
        isSecure = (webView.url?.scheme?.lowercased() ?? "https") == "https"
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
        isLoading = webView.isLoading
        estimatedProgress = webView.estimatedProgress
    }
}

struct LivePopupWebViewSheet: View {
    let webView: WKWebView
    let onClose: () -> Void
    @StateObject private var observer: PopupWebViewObserver

    init(webView: WKWebView, onClose: @escaping () -> Void) {
        self.webView = webView
        self.onClose = onClose
        _observer = StateObject(wrappedValue: PopupWebViewObserver(webView: webView))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if observer.isLoading {
                    ProgressView(value: max(0.05, observer.estimatedProgress), total: 1.0)
                        .progressViewStyle(.linear)
                        .frame(height: 2)
                }
                ExistingWebViewRepresentable(webView: webView)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { onClose() }
                }
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 5) {
                        Image(systemName: observer.isSecure ? "lock.fill" : "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .foregroundStyle(observer.isSecure ? Color.secondary : Color.orange)
                        Text(observer.hostTitle)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        webView.goBack()
                    } label: {
                        Image(systemName: "chevron.backward")
                    }
                    .disabled(!observer.canGoBack)

                    Button {
                        webView.goForward()
                    } label: {
                        Image(systemName: "chevron.forward")
                    }
                    .disabled(!observer.canGoForward)

                    Button {
                        webView.reload()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
        }
    }
}

private struct ExistingWebViewRepresentable: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView {
        webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

struct OAuthPopupSheet: View {
    let url: URL
    let dataStore: WKWebsiteDataStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            OAuthWebViewRepresentable(url: url, dataStore: dataStore)
                .navigationTitle(url.host ?? "Sign In")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { dismiss() }
                    }
                }
        }
    }
}

private struct OAuthWebViewRepresentable: UIViewRepresentable {
    let url: URL
    let dataStore: WKWebsiteDataStore

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = dataStore
        config.userContentController.addUserScript(PageScripts.makeWebAuthnFallbackUserScript())
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
