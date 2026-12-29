import Foundation
import SwiftUI
import UIKit

@MainActor
final class FaviconService: ObservableObject {
    static let shared = FaviconService()

    private let cache = NSCache<NSString, UIImage>()
    private var inFlight: [String: Task<UIImage?, Never>] = [:]

    init() {
        cache.countLimit = 250
    }

    func cachedImage(forHost host: String) -> UIImage? {
        cache.object(forKey: host.lowercased() as NSString)
    }

    func fetchFavicon(for pageURL: URL?, explicitIconURL: URL? = nil, allowThirdPartyFallback: Bool = true) async -> UIImage? {
        guard let pageURL, let host = pageURL.host?.lowercased(), !host.isEmpty else { return nil }
        if let cached = cache.object(forKey: host as NSString) {
            return cached
        }
        if let existingTask = inFlight[host] {
            return await existingTask.value
        }

        let task = Task<UIImage?, Never> {
            var candidates: [URL] = []
            if let explicitIconURL {
                candidates.append(explicitIconURL)
            }
            if let scheme = pageURL.scheme, let direct = URL(string: "\(scheme)://\(host)/favicon.ico") {
                candidates.append(direct)
            }
            if allowThirdPartyFallback,
               let fallback = URL(string: "https://www.google.com/s2/favicons?domain=\(host)&sz=64") {
                candidates.append(fallback)
            }

            for candidate in candidates {
                if let img = await Self.downloadImage(from: candidate) {
                    return img
                }
            }
            return nil
        }

        inFlight[host] = task
        let result = await task.value
        inFlight.removeValue(forKey: host)
        if let result {
            cache.setObject(result, forKey: host as NSString)
        }
        return result
    }

    private static func downloadImage(from url: URL) async -> UIImage? {
        var req = URLRequest(url: url)
        req.timeoutInterval = 5
        req.cachePolicy = .returnCacheDataElseLoad
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  data.count > 40,
                  let image = UIImage(data: data) else {
                return nil
            }
            return image
        } catch {
            return nil
        }
    }
}

struct FaviconView: View {
    let url: URL?
    let explicitImage: UIImage?
    let fallbackSymbol: String
    let size: CGFloat
    let allowThirdPartyFallback: Bool

    @State private var loadedImage: UIImage?

    init(
        url: URL?,
        explicitImage: UIImage? = nil,
        fallbackSymbol: String = "globe",
        size: CGFloat = 18,
        allowThirdPartyFallback: Bool = true
    ) {
        self.url = url
        self.explicitImage = explicitImage
        self.fallbackSymbol = fallbackSymbol
        self.size = size
        self.allowThirdPartyFallback = allowThirdPartyFallback
    }

    var body: some View {
        let displayImage = explicitImage ?? loadedImage ?? url?.host.flatMap { FaviconService.shared.cachedImage(forHost: $0) }
        Group {
            if let displayImage {
                Image(uiImage: displayImage)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: max(3, size * 0.22)))
            } else if let host = url?.host, !host.isEmpty {
                let letter = String(host.replacingOccurrences(of: "www.", with: "").prefix(1)).uppercased()
                ZStack {
                    RoundedRectangle(cornerRadius: max(3, size * 0.24))
                        .fill(Color.primary.opacity(0.1))
                    Text(letter.isEmpty ? "W" : letter)
                        .font(.system(size: size * 0.56, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                .frame(width: size, height: size)
            } else {
                Image(systemName: fallbackSymbol)
                    .font(.system(size: size * 0.78))
                    .foregroundStyle(.secondary)
                    .frame(width: size, height: size)
            }
        }
        .task(id: url?.host ?? "") {
            guard explicitImage == nil, let url else { return }
            if let img = await FaviconService.shared.fetchFavicon(for: url, allowThirdPartyFallback: allowThirdPartyFallback) {
                loadedImage = img
            }
        }
    }
}
