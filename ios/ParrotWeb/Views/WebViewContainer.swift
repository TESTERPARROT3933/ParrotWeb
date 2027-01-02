import SwiftUI
import UIKit
import WebKit

struct WebViewRepresentable: UIViewControllerRepresentable {
    let tab: BrowserTab
    var topChromeInset: CGFloat = 0
    var bottomChromeInset: CGFloat = 0
    var isFullscreen: Bool = false
    var underPageColor: UIColor? = nil

    func makeUIViewController(context: Context) -> WebViewHostViewController {
        let controller = WebViewHostViewController()
        controller.attach(
            webView: tab.webView,
            topChromeInset: topChromeInset,
            bottomChromeInset: bottomChromeInset,
            isFullscreen: isFullscreen,
            underPageColor: underPageColor
        )
        return controller
    }

    func updateUIViewController(_ uiViewController: WebViewHostViewController, context: Context) {
        uiViewController.attach(
            webView: tab.webView,
            topChromeInset: topChromeInset,
            bottomChromeInset: bottomChromeInset,
            isFullscreen: isFullscreen,
            underPageColor: underPageColor
        )
    }
}

/// Real UIViewController container hosting WKWebView so WebKit's WKFullScreenWindowController
/// has a proper UIViewController presentation hierarchy for Desktop YouTube / HTML5 Element Fullscreen.
final class WebViewHostViewController: UIViewController {
    private weak var currentWebView: WKWebView?
    private var lastTopChromeInset: CGFloat = 0
    private var lastBottomChromeInset: CGFloat = 0
    private var lastIsFullscreen: Bool = false
    private var lastUnderPageColor: UIColor?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        applyChromeInsetsIfNeeded()
    }

    func attach(
        webView: WKWebView,
        topChromeInset: CGFloat = 0,
        bottomChromeInset: CGFloat = 0,
        isFullscreen: Bool = false,
        underPageColor: UIColor? = nil
    ) {
        self.lastTopChromeInset = topChromeInset
        self.lastBottomChromeInset = bottomChromeInset
        self.lastIsFullscreen = isFullscreen
        self.lastUnderPageColor = underPageColor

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
        if currentWebView !== webView || webView.superview !== view {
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

        applyChromeInsetsIfNeeded()
    }

    private func applyChromeInsetsIfNeeded() {
        guard let webView = currentWebView,
              webView.fullscreenState == .notInFullscreen else { return }

        // Blend top safe-area & overscroll area seamlessly with the active site (no black box)
        view.backgroundColor = lastUnderPageColor ?? .clear
        webView.underPageBackgroundColor = lastUnderPageColor
        webView.scrollView.backgroundColor = lastUnderPageColor ?? .clear

        let sv = webView.scrollView
        if sv.contentInsetAdjustmentBehavior != .never {
            sv.contentInsetAdjustmentBehavior = .never
        }

        let safeTop = view.safeAreaInsets.top
        let safeBottom = view.safeAreaInsets.bottom
        let minTop = lastIsFullscreen ? 0 : safeTop
        let maxTop = lastIsFullscreen ? 0 : (safeTop + lastTopChromeInset)
        let minBottom = lastIsFullscreen ? 0 : safeBottom
        let maxBottom = lastIsFullscreen ? 0 : (safeBottom + lastBottomChromeInset)

        // Tell WebKit's Layout Viewport to keep `position: fixed; top: 0` headers (like YouTube's
        // YouTube Premium / Search bar) strictly below `safeAreaInsets.top`, while keeping the
        // WKWebView frame full-bleed so scrolling content flows behind Apple's Liquid Glass strip!
        webView.setMinimumViewportInset(
            UIEdgeInsets(top: minTop, left: 0, bottom: minBottom, right: 0),
            maximumViewportInset: UIEdgeInsets(top: maxTop, left: 0, bottom: maxBottom, right: 0)
        )

        let oldTop = sv.contentInset.top
        let oldBottom = sv.contentInset.bottom

        if abs(maxTop - oldTop) > 0.5 || abs(maxBottom - oldBottom) > 0.5 {
            let wasAtTop = (oldTop <= 0.5 && sv.contentOffset.y <= 2) || abs(sv.contentOffset.y + oldTop) <= 6
            let nextInsets = UIEdgeInsets(top: maxTop, left: 0, bottom: maxBottom, right: 0)
            sv.contentInset = nextInsets
            sv.scrollIndicatorInsets = nextInsets
            if wasAtTop {
                sv.contentOffset = CGPoint(x: sv.contentOffset.x, y: -maxTop)
            }
        }
    }
}

struct WebPaneView: View {
    @ObservedObject var tab: BrowserTab
    @ObservedObject var model: BrowserModel
    @ObservedObject var settings: BrowserSettings
    let isPrimary: Bool
    var topChromeInset: CGFloat = 0
    var bottomChromeInset: CGFloat = 0

    var body: some View {
        ZStack(alignment: .top) {
            if tab.url == nil {
                NewTabHomeView(
                    tab: tab,
                    model: model,
                    settings: settings,
                    topInset: topChromeInset,
                    bottomInset: bottomChromeInset
                )
                .id("newtab-\(tab.id.uuidString)")
            } else {
                WebViewRepresentable(
                    tab: tab,
                    topChromeInset: tab.isInWebFullscreen ? 0 : topChromeInset,
                    bottomChromeInset: tab.isInWebFullscreen ? 0 : bottomChromeInset,
                    isFullscreen: tab.isInWebFullscreen,
                    underPageColor: tab.pageThemeColor
                )
                .id("web-\(tab.id.uuidString)")
                .ignoresSafeArea(.container, edges: [.top, .bottom])

                if let loadError = tab.loadError {
                    WebErrorPageView(error: loadError, tab: tab, model: model, settings: settings)
                        .padding(.top, topChromeInset)
                        .transition(.opacity)
                }
            }

            if isPrimary && model.isFindBarVisible && tab.url != nil {
                FindInPageBar(tab: tab) {
                    model.isFindBarVisible = false
                }
                .padding(.horizontal, 12)
                .padding(.top, topChromeInset + 8)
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
