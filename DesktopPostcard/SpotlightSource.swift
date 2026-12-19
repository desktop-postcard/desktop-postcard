import Foundation

/// Windows Spotlight images, from the same (undocumented) service Windows uses.
/// Each request returns a small batch from a rotating selection.
enum SpotlightSource {
    private struct Envelope: Decodable {
        struct Batch: Decodable {
            struct Entry: Decodable { let item: String }
            let items: [Entry]
        }
        let batchrsp: Batch
    }

    private struct Payload: Decodable {
        struct Ad: Decodable {
            struct Asset: Decodable { let asset: String }
            let landscapeImage: Asset?
            let title: String?
            let copyright: String?
            let iconHoverText: String?
            let ctaUri: String?
            let entityId: String?
        }
        let ad: Ad
    }

    static func fetch(market: Market = .current) async throws -> [WallpaperItem] {
        var components = URLComponents(string: "https://fd.api.iris.microsoft.com/v4/api/selection")!
        components.queryItems = [
            URLQueryItem(name: "placement", value: "88000820"),
            URLQueryItem(name: "bcnt", value: "4"),
            URLQueryItem(name: "country", value: market.country),
            URLQueryItem(name: "locale", value: market.locale),
            URLQueryItem(name: "fmt", value: "json"),
        ]
        let data = try await fetchData(from: components.url!)
        let items = try parse(data)
        guard !items.isEmpty else { throw WallpaperError.noImages }
        return items
    }

    static func parse(_ data: Data) throws -> [WallpaperItem] {
        let decoder = JSONDecoder()
        let envelope = try decoder.decode(Envelope.self, from: data)
        return envelope.batchrsp.items.compactMap { entry -> WallpaperItem? in
            // Each entry is itself a JSON document encoded as a string.
            guard let inner = entry.item.data(using: .utf8),
                  let ad = try? decoder.decode(Payload.self, from: inner).ad,
                  let asset = ad.landscapeImage?.asset,
                  let imageURL = URL(string: asset)
            else { return nil }

            // The hover text's first line describes the place, e.g. "Garni Gorge, Armenia".
            let caption = ad.iconHoverText?
                .components(separatedBy: .newlines)
                .first?
                .trimmingCharacters(in: .whitespaces) ?? ""

            var infoURL: URL?
            if var link = ad.ctaUri {
                let edgePrefix = "microsoft-edge:"
                if link.hasPrefix(edgePrefix) { link.removeFirst(edgePrefix.count) }
                infoURL = URL(string: link)
            }

            return WallpaperItem(
                id: ad.entityId ?? imageURL.lastPathComponent,
                source: .spotlight,
                title: ad.title ?? caption,
                caption: caption,
                copyright: ad.copyright ?? "",
                imageURL: imageURL,
                infoURL: infoURL
            )
        }
    }
}
