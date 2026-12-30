import Foundation
import SwiftUI

struct WebLoadError: Equatable, Identifiable {
    enum Category: String, Equatable {
        case offline
        case dnsNotFound
        case timedOut
        case cannotConnect
        case sslSecurity
        case generic
    }

    let id = UUID()
    let code: Int
    let category: Category
    let title: String
    let message: String
    let failingURL: URL?
    let canRetryOverHTTP: Bool

    var sfSymbol: String {
        switch category {
        case .offline: return "wifi.slash"
        case .dnsNotFound: return "globe.badge.chevron.backward"
        case .timedOut: return "clock.badge.exclamationmark"
        case .cannotConnect: return "network.slash"
        case .sslSecurity: return "lock.slash"
        case .generic: return "exclamationmark.triangle"
        }
    }

    static func shouldIgnore(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain
            && (nsError.code == NSURLErrorCancelled || nsError.code == NSURLErrorUnsupportedURL) {
            return true
        }
        // WebKitErrorCannotShowURL (101) / WebKitErrorFrameLoadInterruptedByPolicyChange (102) / WebKitErrorPlugInWillHandleLoad (204)
        if nsError.domain == "WebKitErrorDomain" && (nsError.code == 101 || nsError.code == 102 || nsError.code == 204) {
            return true
        }
        return false
    }

    static func classify(_ error: Error, failingURL: URL?) -> WebLoadError {
        let nsError = error as NSError
        let code = nsError.code
        let resolvedURL = failingURL ?? (nsError.userInfo[NSURLErrorFailingURLErrorKey] as? URL)
        let host = resolvedURL?.host ?? resolvedURL?.absoluteString ?? "this site"
        let isHTTPS = resolvedURL?.scheme?.lowercased() == "https"

        switch code {
        case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorDataNotAllowed:
            return WebLoadError(
                code: code,
                category: .offline,
                title: "No Internet Connection",
                message: "Your device appears to be offline. Check Wi-Fi or cellular connectivity and try again.",
                failingURL: resolvedURL,
                canRetryOverHTTP: false
            )
        case NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed:
            return WebLoadError(
                code: code,
                category: .dnsNotFound,
                title: "Server Not Found",
                message: "ParrotWeb couldn't find the server for \"\(host)\". Check the address for typos or search the web instead.",
                failingURL: resolvedURL,
                canRetryOverHTTP: false
            )
        case NSURLErrorTimedOut:
            return WebLoadError(
                code: code,
                category: .timedOut,
                title: "Connection Timed Out",
                message: "\"\(host)\" took too long to respond. The server may be busy or temporarily unreachable.",
                failingURL: resolvedURL,
                canRetryOverHTTP: isHTTPS
            )
        case NSURLErrorCannotConnectToHost, NSURLErrorResourceUnavailable:
            return WebLoadError(
                code: code,
                category: .cannotConnect,
                title: "Cannot Connect to Host",
                message: "ParrotWeb could not establish a connection to \"\(host)\". Verify the server or local IP address is running.",
                failingURL: resolvedURL,
                canRetryOverHTTP: isHTTPS
            )
        case NSURLErrorSecureConnectionFailed,
             NSURLErrorServerCertificateHasBadDate,
             NSURLErrorServerCertificateUntrusted,
             NSURLErrorServerCertificateHasUnknownRoot,
             NSURLErrorServerCertificateNotYetValid,
             NSURLErrorClientCertificateRejected,
             NSURLErrorClientCertificateRequired,
             NSURLErrorAppTransportSecurityRequiresSecureConnection:
            return WebLoadError(
                code: code,
                category: .sslSecurity,
                title: "Connection Is Not Secure",
                message: "The SSL/TLS certificate for \"\(host)\" could not be verified. Attackers may be trying to intercept your connection.",
                failingURL: resolvedURL,
                canRetryOverHTTP: isHTTPS
            )
        default:
            return WebLoadError(
                code: code,
                category: .generic,
                title: "Page Couldn't Be Loaded",
                message: nsError.localizedDescription,
                failingURL: resolvedURL,
                canRetryOverHTTP: isHTTPS
            )
        }
    }
}

struct WebErrorPageView: View {
    let error: WebLoadError
    @ObservedObject var tab: BrowserTab
    @ObservedObject var model: BrowserModel
    @ObservedObject var settings: BrowserSettings
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let accent = ThemePalette.modeTint(for: tab.mode, accent: settings.accentColor)
        ZStack {
            (colorScheme == .dark ? Color(hex: "#0D1016") : Color(hex: "#F2F5F9"))
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 20) {
                    Spacer(minLength: 44)

                    VStack(spacing: 16) {
                        ZStack {
                            Circle()
                                .fill((error.category == .sslSecurity ? Color.orange : accent).opacity(0.16))
                                .frame(width: 72, height: 72)
                            Image(systemName: error.sfSymbol)
                                .font(.system(size: 30, weight: .medium))
                                .foregroundStyle(error.category == .sslSecurity ? Color.orange : accent)
                        }

                        Text(error.title)
                            .font(.title2.weight(.bold))
                            .multilineTextAlignment(.center)

                        Text(error.message)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)

                        if let url = error.failingURL {
                            Text(url.absoluteString)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                                .environment(\.layoutDirection, .leftToRight)
                        }

                        Text("Error code: \(error.code)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.tertiary)

                        VStack(spacing: 10) {
                            HStack(spacing: 10) {
                                Button {
                                    tab.loadError = nil
                                    if let url = error.failingURL {
                                        tab.load(url: url)
                                    } else {
                                        tab.reload()
                                    }
                                } label: {
                                    Label("Try Again", systemImage: "arrow.clockwise")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(accent)

                                if tab.canGoBack {
                                    Button {
                                        tab.loadError = nil
                                        tab.goBack()
                                    } label: {
                                        Label("Go Back", systemImage: ThemePalette.backSymbol(isRTL: settings.isRTL))
                                            .font(.subheadline.weight(.semibold))
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }

                            if let hostOrUrl = error.failingURL?.host ?? error.failingURL?.absoluteString, !hostOrUrl.isEmpty {
                                Button {
                                    tab.loadError = nil
                                    model.submitOmnibox(hostOrUrl)
                                } label: {
                                    Label("Search for \"\(hostOrUrl)\"", systemImage: "magnifyingglass")
                                        .font(.caption.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                            }

                            if error.canRetryOverHTTP,
                               let failingURL = error.failingURL,
                               var comps = URLComponents(url: failingURL, resolvingAgainstBaseURL: false) {
                                Button(role: .destructive) {
                                    comps.scheme = "http"
                                    if let httpURL = comps.url {
                                        tab.loadError = nil
                                        tab.loadOverHTTPAllowingInsecure(httpURL)
                                    }
                                } label: {
                                    Label("Load Over HTTP Anyway", systemImage: "exclamationmark.shield")
                                        .font(.caption.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        .padding(.top, 6)
                    }
                    .padding(24)
                    .frame(maxWidth: 460)
                    .liquidGlass(cornerRadius: 24, tint: accent, tintOpacity: 0.06)
                    .padding(.horizontal, 20)

                    Spacer(minLength: 40)
                }
            }
        }
    }
}
