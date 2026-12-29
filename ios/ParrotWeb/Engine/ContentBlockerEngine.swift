import Foundation
import WebKit

struct ContentBlockerEngine {
    static let standardTrackerDomains: [String] = [
        "doubleclick\\.net",
        "googlesyndication\\.com",
        "googleadservices\\.com",
        "google-analytics\\.com",
        "googletagmanager\\.com",
        "adservice\\.google\\.com",
        "connect\\.facebook\\.net",
        "pixel\\.facebook\\.com",
        "analytics\\.tiktok\\.com",
        "ads\\.twitter\\.com",
        "static\\.ads-twitter\\.com",
        "bat\\.bing\\.com",
        "scorecardresearch\\.com",
        "quantserve\\.com",
        "taboola\\.com",
        "outbrain\\.com",
        "criteo\\.com",
        "criteo\\.net",
        "pubmatic\\.com",
        "rubiconproject\\.com",
        "adnxs\\.com",
        "openx\\.net",
        "hotjar\\.com",
        "fullstory\\.com",
        "mixpanel\\.com",
        "cdn\\.segment\\.com",
        "api\\.segment\\.io",
        "amplitude\\.com",
        "amazon-adsystem\\.com",
        "moatads\\.com",
        "chartbeat\\.com",
        "adsrvr\\.org",
        "demdex\\.net",
        "krxd\\.net",
        "branch\\.io"
    ]

    static let strictExtraTrackerDomains: [String] = [
        "newrelic\\.com",
        "js-agent\\.newrelic\\.com",
        "sentry-cdn\\.com",
        "browser\\.sentry-cdn\\.com",
        "clarity\\.ms",
        "mouseflow\\.com",
        "crazyegg\\.com",
        "optimizely\\.com",
        "heapanalytics\\.com",
        "kissmetrics\\.com",
        "pardot\\.com",
        "marketo\\.net",
        "hubspot\\.com/hs-scripts",
        "intercomcdn\\.com",
        "snap\\.licdn\\.com",
        "px\\.ads\\.linkedin\\.com"
    ]

    static func buildRules(strict: Bool, allowlist: [String]) -> [[String: Any]] {
        let normalizedAllowlist = allowlist
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
            .map { $0.hasPrefix("*") ? $0 : "*\($0)" }

        let domains = strict
            ? (standardTrackerDomains + strictExtraTrackerDomains)
            : standardTrackerDomains

        var rules: [[String: Any]] = []

        for domainPattern in domains {
            var trigger: [String: Any] = [
                "url-filter": "^https?://([^/]+\\.)?\(domainPattern)",
                "load-type": ["third-party"]
            ]
            if !normalizedAllowlist.isEmpty {
                trigger["unless-domain"] = normalizedAllowlist
            }
            rules.append([
                "trigger": trigger,
                "action": ["type": "block"]
            ])
        }

        if strict {
            var httpsTrigger: [String: Any] = [
                "url-filter": "^http://(?!(localhost|127\\.0\\.0\\.1))"
            ]
            if !normalizedAllowlist.isEmpty {
                httpsTrigger["unless-domain"] = normalizedAllowlist
            }
            rules.append([
                "trigger": httpsTrigger,
                "action": ["type": "make-https"]
            ])

            var thirdPartyCookieTrigger: [String: Any] = [
                "url-filter": ".*",
                "load-type": ["third-party"]
            ]
            if !normalizedAllowlist.isEmpty {
                thirdPartyCookieTrigger["unless-domain"] = normalizedAllowlist
            }
            rules.append([
                "trigger": thirdPartyCookieTrigger,
                "action": ["type": "block-cookies"]
            ])
        }

        return rules
    }

    static func buildRulesJSON(strict: Bool, allowlist: [String]) -> String {
        let rules = buildRules(strict: strict, allowlist: allowlist)
        guard let data = try? JSONSerialization.data(withJSONObject: rules, options: []),
              let json = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return json
    }

    @MainActor
    static func compileRuleList(strict: Bool, allowlist: [String]) async -> WKContentRuleList? {
        let json = buildRulesJSON(strict: strict, allowlist: allowlist)
        let idSuffix = strict ? "strict" : "standard"
        let identifier = "com.parrotweb.contentblocker.\(idSuffix).\(abs(allowlist.joined(separator: ",").hashValue))"
        guard let store = WKContentRuleListStore.default() else { return nil }
        return await withCheckedContinuation { continuation in
            store.compileContentRuleList(forIdentifier: identifier, encodedContentRuleList: json) { list, _ in
                continuation.resume(returning: list)
            }
        }
    }
}
