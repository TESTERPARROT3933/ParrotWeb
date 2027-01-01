import SwiftUI
import UIKit
import WebKit

struct WebViewRepresentable: UIViewControllerRepresentable {
    let tab: BrowserTab

    func makeUIViewController(context: Context) -> WebViewHostViewController {
        let controller = WebViewHostViewController()
        controller.attach(webView: tab.webView)
        return controller
    }

    func updateUIViewController(_ uiViewController: WebViewHostViewController, context: Context) {
        uiViewController.attach(webView: tab.webView)
    }
}

/// Real UIViewController container hosting WKWebView so WebKit's WKFullScreenWindowController
/// has a proper UIViewController presentation hierarchy for Desktop YouTube / HTML5 Element Fullscreen.
final class WebViewHostViewController: UIViewController {
    private weak var currentWebView: WKWebView?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
    }

    func attach(webView: WKWebView) {
        // CRITICAL: Never reparent, detach, or mutate constraints while WebKit is entering/in/exiting
        // HTML5 Element Fullscreen (e.g. Desktop YouTube fullscreen), otherwise WebKit blanks the video.
        if webView.fullscreenState != .notInFullscreen {
            currentWebView = webView
            return
        }
        if let active = currentWebView, active.fullscreenState != .notInFullscreen {
            return
        }

        loadViewIfNeeded()
        if currentWebView === webView && webView.superview === view {
            return
        }
        for subview in view.subviews where subview !== webView {
            if let existingWebView = subview as? WKWebView, existingWebView.fullscreenState != .notInFullscreen {
                continue
            }
            subview.removeFromSuperview()
        }
        if webView.superview !== view {
            webView.removeFromSuperview()
            webView.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(webView)
            NSLayoutConstraint.activate([
                webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                webView.topAnchor.constraint(equalTo: view.topAnchor),
                webView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
            ])
        }
        currentWebView = webView
    }
}

struct WebPaneView: View {
    @ObservedObject var tab: BrowserTab
    @ObservedObject var model: BrowserModel
    @ObservedObject var settings: BrowserSettings
    let isPrimary: Bool

    var body: some View {
        ZStack(alignment: .top) {
            if tab.url == nil {
                NewTabHomeView(tab: tab, model: model, settings: settings)
                    .id("newtab-\(tab.id.uuidString)")
            } else {
                WebViewRepresentable(tab: tab)
                    .id("web-\(tab.id.uuidString)")
                    .ignoresSafeArea(.container, edges: (model.isFullscreenChromeHidden && !tab.isInWebFullscreen) ? [.top, .bottom] : [.bottom])

                if let loadError = tab.loadError {
                    WebErrorPageView(error: loadError, tab: tab, model: model, settings: settings)
                        .transition(.opacity)
                }
            }

            if isPrimary && model.isFindBarVisible && tab.url != nil {
                FindInPageBar(tab: tab) {
                    model.isFindBarVisible = false
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }
        }
    }
}

struct FindInPageBar: View {
    @ObservedObject var tab: BrowserTab
    let onClose: () -> Void

    @State private var query: String = ""
    @State private var caseSensitive: Bool = false
    @State private var matchCount: Int = 0

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField("Find in page", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onChange(of: query) { _, _ in runFind() }
                .onSubmit { findNext(backwards: false) }

            if !query.isEmpty {
                Text("\(matchCount)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Button {
                caseSensitive.toggle()
                runFind()
            } label: {
                Text("Aa")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(caseSensitive ? Color.accentColor.opacity(0.25) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)

            Button { findNext(backwards: true) } label: {
                Image(systemName: "chevron.up")
            }
            .buttonStyle(.plain)

            Button { findNext(backwards: false) } label: {
                Image(systemName: "chevron.down")
            }
            .buttonStyle(.plain)

            Button {
                tab.webView.findInteraction?.dismissFindNavigator()
                onClose()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
    }

    private func runFind() {
        let trimmed = query
        if !trimmed.isEmpty {
            tab.webView.findInteraction?.searchText = trimmed
            tab.webView.findInteraction?.presentFindNavigator(showingReplace: false)
        }
        Task {
            matchCount = await tab.countMatches(for: trimmed, caseSensitive: caseSensitive)
        }
    }

    private func findNext(backwards: Bool) {
        guard !query.isEmpty else { return }
        let config = WKFindConfiguration()
        config.backwards = backwards
        config.caseSensitive = caseSensitive
        config.wraps = true
        tab.webView.find(query, configuration: config) { _ in }
    }
}
