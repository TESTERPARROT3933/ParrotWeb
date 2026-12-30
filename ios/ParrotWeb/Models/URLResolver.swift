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
            } else if trimmed.lowercased().hasPrefix("localhost")
                || isIPv4Address(trimmed)
                || isBracketedIPv6Address(trimmed) {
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

    static func isPrivateOrLocalHost(_ host: String) -> Bool {
        let lower = host.lowercased()
        if lower == "localhost" || lower == "::1" || lower == "[::1]" || lower.hasSuffix(".local") {
            return true
        }
        if isIPv4Address(lower) {
            let parts = lower.split(separator: ".").compactMap { Int($0) }
            if parts.count == 4 {
                if parts[0] == 10 || parts[0] == 127 { return true }
                if parts[0] == 192 && parts[1] == 168 { return true }
                if parts[0] == 172 && (16...31).contains(parts[1]) { return true }
                if parts[0] == 169 && parts[1] == 254 { return true }
            }
            // Also keep explicit IPv4 literals on HTTP if user explicitly navigated via HTTP
            return true
        }
        return false
    }

    static func upgradeToHTTPSIfNeeded(_ url: URL) -> URL {
        guard url.scheme?.lowercased() == "http" else { return url }
        let host = (url.host ?? "").lowercased()
        if isPrivateOrLocalHost(host) {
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
            let clean = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
            if let port = url.port, isIPv4Address(clean) || clean == "localhost" {
                return "\(clean):\(port)"
            }
            return clean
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
        if isIPv4Address(trimmed) || isBracketedIPv6Address(trimmed) {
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
        let scheme = (url.scheme ?? "").lowercased()
        if scheme == "about" {
            return true
        }
        let host = (url.host ?? "").lowercased()
        let path = url.path.lowercased()
        let query = (url.query ?? "").lowercased()

        // Known identity, OAuth, and SSO provider hosts
        let exactOrSuffixAuthHosts = [
            "accounts.google.com",
            "appleid.apple.com",
            "login.microsoftonline.com",
            "login.live.com",
            "auth0.com",
            "okta.com",
            "oktapreview.com",
            "okta-emea.com",
            "amazoncognito.com",
            "onelogin.com",
            "pingidentity.com",
            "access.line.me",
            "id.twitch.tv",
            "kauth.kakao.com",
            "nid.naver.com",
            "oauth.vk.com",
            "api.twitter.com",
            "login.yahoo.com",
            "id.atlassian.com",
            "slack.com",
            "accountscenter.instagram.com",
            "accountscenter.facebook.com",
            "auth.meta.com"
        ]
        if exactOrSuffixAuthHosts.contains(where: { host == $0 || host.hasSuffix(".\($0)") }) {
            if host == "slack.com" {
                return path.contains("/oauth") || path.contains("/openid") || path.contains("/signin")
            }
            return true
        }

        // Common auth/login/SSO subdomains (e.g. login.example.com, sso.company.com, auth.site.io)
        if let firstLabel = host.split(separator: ".").first.map(String.init) {
            let authSubdomains: Set<String> = [
                "login", "signin", "sign-in", "auth", "oauth", "oauth2",
                "sso", "id", "identity", "accounts", "account", "idp"
            ]
            if authSubdomains.contains(firstLabel) {
                return true
            }
        }

        // Site-specific login/OAuth paths (GitHub, Facebook, Instagram, Discord, X/Twitter, Steam, PayPal, etc.)
        let authPathFragments = [
            "/oauth", "/authorize", "/auth/", "/login", "/signin", "/sign-in",
            "/sessions", "/sso", "/saml", "/oidc", "/openid",
            "/connect/authorize", "/dialog/oauth", "/i/flow/login", "/i/oauth",
            "/protocol/openid-connect",
            "/accounts/login", "/accounts/onetap", "/accounts/emailsignup",
            "/accounts/password", "/challenge", "/checkpoint"
        ]
        if authPathFragments.contains(where: { path.contains($0) }) {
            return true
        }

        // OAuth / OIDC query parameters
        if query.contains("redirect_uri=") || query.contains("response_type=") || query.contains("client_id=") {
            return true
        }

        return false
    }

    static func isIPv4Address(_ value: String) -> Bool {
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

    static func isBracketedIPv6Address(_ value: String) -> Bool {
        let hostOnly = value.split(separator: "/").first.map(String.init) ?? value
        return hostOnly.hasPrefix("[") && hostOnly.contains("]") && hostOnly.contains(":")
    }
}
