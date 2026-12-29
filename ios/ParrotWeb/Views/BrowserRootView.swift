import SwiftUI
import UIKit
import WebKit

struct BrowserRootView: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var settings: BrowserSettings
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var jsPromptInput: String = ""

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                if horizontalSizeClass == .regular {
                    IPadBrowserShell(model: model, settings: settings)
                } else {
                    IPhoneBrowserShell(model: model, settings: settings)
                }
            }

            if let toast = model.toastMessage {
                Text(toast)
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
                    .padding(.bottom, horizontalSizeClass == .regular ? 24 : 84)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(settings.reducedMotion ? nil : .easeInOut(duration: 0.2), value: model.toastMessage)
        .sheet(item: $model.activeSheet) { sheet in
            sheetContent(for: sheet)
                .environment(\.layoutDirection, settings.layoutDirection)
                .tint(settings.accentColor)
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
                model.submitOmnibox(scanned)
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
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
