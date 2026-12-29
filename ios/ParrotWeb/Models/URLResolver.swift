import Foundation

struct URLResolver {
    static let trackingQueryParameters: Set<String> = [
        "utm_source", "utm_medium", "utm_campaign", "utm_term", "utm_content", "utm_id",
        "fbclid", "gclid", "dclid", "gbraid", "wbraid", "msclkid",
        "mc_eid", "mc_cid", "igshid", "si", "yclid", "ref_src",
        "_hsenc", "_hsmi", "mkt_tok", "vero_id", "oly_enc_id", "oly_anon_id"
    ]

    static func resolve(
        input: String,
        mode: BrowsingMode,
        searchEngine: SearchEngine,
        customSearchTemplate: String = "",
        httpsOnly: Bool = false
    ) -> URL? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let effectiveEngine: SearchEngine = (mode == .parrotMax) ? .duckduckgo : searchEngine

        if isLikelyURL(trimmed) {
            let candidateString: String
            if trimmed.contains("://") {
                candidateString = trimmed
            } else if trimmed.lowercased().hasPrefix("localhost") || isIPv4Address(trimmed) {
                candidateString = "http://\(trimmed)"
            } else {
                candidateString = "https://\(trimmed)"
            }

            if let url = URL(string: candidateString) {
                return sanitizeURL(url, mode: mode, httpsOnly: httpsOnly)
            }
        }

        if let searchURL = effectiveEngine.searchURL(for: trimmed, customTemplate: customSearchTemplate) {
            return sanitizeURL(searchURL, mode: mode, httpsOnly: httpsOnly)
        }
        return nil
    }

    static func sanitizeURL(_ url: URL, mode: BrowsingMode, httpsOnly: Bool) -> URL {
        var result = url
        if httpsOnly || mode == .parrotMax {
            result = upgradeToHTTPSIfNeeded(result)
        }
        if mode == .parrotMax {
            result = stripTrackingParameters(from: result)
        }
        return result
    }

    static func upgradeToHTTPSIfNeeded(_ url: URL) -> URL {
        guard url.scheme?.lowercased() == "http" else { return url }
        let host = (url.host ?? "").lowercased()
        if host == "localhost" || host == "127.0.0.1" || host.hasSuffix(".local") {
            return url
        }
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url
        }
        components.scheme = "https"
        return components.url ?? url
    }

    static func stripTrackingParameters(from url: URL) -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.queryItems,
              !items.isEmpty else {
            return url
        }

        let filtered = items.filter { item in
            let lower = item.name.lowercased()
            if trackingQueryParameters.contains(lower) {
                return false
            }
            if lower.hasPrefix("utm_") {
                return false
            }
            return true
        }

        if filtered.count == items.count {
            return url
        }

        components.queryItems = filtered.isEmpty ? nil : filtered
        return components.url ?? url
    }

    static func displayHost(for url: URL?) -> String {
        guard let url else { return "" }
        if let host = url.host, !host.isEmpty {
            return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        }
        return url.absoluteString
    }

    static func isLikelyURL(_ trimmed: String) -> Bool {
        if trimmed.contains(" ") { return false }
        let lower = trimmed.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("about:") {
            return true
        }
        if lower == "localhost" || lower.hasPrefix("localhost:") || lower.hasPrefix("localhost/") {
            return true
        }
        if isIPv4Address(trimmed) {
            return true
        }
        if trimmed.contains(".") && !trimmed.hasPrefix(".") && !trimmed.hasSuffix(".") {
            let hostPart = trimmed.split(separator: "/").first.map(String.init) ?? trimmed
            let labels = hostPart.split(separator: ":")[0].split(separator: ".")
            if let tld = labels.last, tld.count >= 2 && tld.allSatisfy({ $0.isLetter }) {
                return true
            }
        }
        return false
    }

    static func isOAuthURL(_ url: URL) -> Bool {
        let host = (url.host ?? "").lowercased()
        let path = url.path.lowercased()
        let authHosts = ["accounts.google.com", "appleid.apple.com", "login.microsoftonline.com", "github.com"]
        if authHosts.contains(where: { host == $0 || host.hasSuffix(".\($0)") }) {
            if host == "github.com" {
                return path.hasPrefix("/login") || path.hasPrefix("/sessions")
            }
            return true
        }
        return path.contains("/oauth") || path.contains("/authorize") || path.contains("/auth/login")
    }

    private static func isIPv4Address(_ value: String) -> Bool {
        let hostOnly = value.split(separator: "/").first.map(String.init) ?? value
        let withoutPort = hostOnly.split(separator: ":").first.map(String.init) ?? hostOnly
        let parts = withoutPort.split(separator: ".")
        guard parts.count == 4 else { return false }
        return parts.allSatisfy { part in
            if let num = Int(part), num >= 0, num <= 255 {
                return true
            }
            return false
        }
    }
}
