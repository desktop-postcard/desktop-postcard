import Foundation

/// The photos Choose Image shows: every Spotlight and Bing photo the app has come across in the
/// last two weeks, newest first, each once. Plain data with no network or disk access, so the
/// tests can check it directly.
struct PhotoCatalog: Codable, Equatable {
    struct Entry: Codable, Equatable {
        let item: WallpaperItem
        /// When the app first came across the photo. Neither service says when a Spotlight photo
        /// is from, so this is the date for both.
        let firstSeen: Date
    }

    /// How far back the picker goes. Two weeks covers Bing's own archive (today and the seven
    /// days before it) with room to spare, plus about a fortnight of Spotlight photos.
    static let window: TimeInterval = 14 * 24 * 60 * 60
    /// At most this many photos are kept, so the list and its thumbnails stay small.
    static let limit = 120

    private(set) var entries: [Entry] = []

    /// Adds photos from one fetch, given newest first. Photos already known keep their first date,
    /// and photos from the same fetch keep their order, a second apart. Photos older than the
    /// window are dropped.
    mutating func add(_ items: [WallpaperItem], at date: Date = Date()) {
        var known = Set(entries.map { Self.key(for: $0.item) })
        for (index, item) in items.enumerated() {
            let key = Self.key(for: item)
            guard known.insert(key).inserted else { continue }
            entries.append(Entry(item: item, firstSeen: date.addingTimeInterval(-Double(index))))
        }
        prune(now: date)
    }

    /// Drops photos, such as Bing photos Bing has since marked as not for wallpaper.
    mutating func remove(where shouldRemove: (WallpaperItem) -> Bool) {
        entries.removeAll { shouldRemove($0.item) }
    }

    /// The photos to show, newest first. Photos from Spotlight and Bing found in the same fetch
    /// alternate, since each list is newest first.
    func recent(now: Date = Date()) -> [WallpaperItem] {
        let cutoff = now.addingTimeInterval(-Self.window)
        return entries
            .filter { $0.firstSeen >= cutoff }
            .sorted { $0.firstSeen > $1.firstSeen }
            .map(\.item)
    }

    /// Whether two items are the same photo.
    static func isSamePhoto(_ a: WallpaperItem, _ b: WallpaperItem) -> Bool {
        key(for: a) == key(for: b)
    }

    private mutating func prune(now: Date) {
        let cutoff = now.addingTimeInterval(-Self.window)
        entries = Array(entries
            .filter { $0.firstSeen >= cutoff }
            .sorted { $0.firstSeen > $1.firstSeen }
            .prefix(Self.limit))
    }

    /// What makes a photo the same photo. Bing gives one photo a different link and title in
    /// each region, but the same name (see `BingSource.imageName(in:)`).
    static func key(for item: WallpaperItem) -> String {
        switch item.source {
        case .spotlight: return "spotlight:\(item.id)"
        case .bing: return "bing:\(BingSource.imageName(of: item))"
        }
    }

    // MARK: - Moving with the arrow keys

    enum Direction { case left, right, up, down }

    /// How many columns the picker's grid has at a width: as many as fit at their smallest.
    static func columnCount(width: Double, minimumTile: Double, spacing: Double) -> Int {
        max(1, Int((width + spacing) / (minimumTile + spacing)))
    }

    /// The photo an arrow key moves to. Left and right carry on into the row before or after; up
    /// and down stay in the column. Stays put at the ends, except that down from the last full row
    /// goes to the last photo when the row below is too short.
    static func move(_ direction: Direction, from index: Int, count: Int, columns: Int) -> Int {
        switch direction {
        case .left: return max(index - 1, 0)
        case .right: return min(index + 1, count - 1)
        case .up: return index >= columns ? index - columns : index
        case .down:
            let isInLastRow = index / columns == (count - 1) / columns
            return isInLastRow ? index : min(index + columns, count - 1)
        }
    }

    // MARK: - Thumbnails and labels

    /// A small version of the photo where the service has one. Bing makes any listed size from
    /// the same link; Spotlight has only the full 3840 x 2160 image, so this is nil for it.
    static func thumbnailURL(for item: WallpaperItem) -> URL? {
        guard item.source == .bing else { return nil }
        let link = item.imageURL.absoluteString
        guard let range = link.range(of: "_UHD.jpg") else { return nil }
        return URL(string: link.replacingCharacters(in: range, with: "_640x360.jpg"))
    }

    /// The Bing region a photo came from, from its link: "EN-GB" in "OHR.Name_EN-GB123_UHD.jpg",
    /// or "ROW" for Bing's rest-of-world feed. Nil for Spotlight.
    static func bingRegion(of item: WallpaperItem) -> String? {
        let link = item.imageURL.absoluteString
        guard item.source == .bing, let name = BingSource.imageName(in: link) else { return nil }
        guard let start = link.range(of: "OHR.\(name)_") else { return nil }
        let region = link[start.upperBound...].prefix { $0.isLetter || $0 == "-" }
        return region.isEmpty ? nil : String(region)
    }

    /// Where a photo came from, as the picker shows it: "Windows Spotlight", or "Bing, United
    /// Kingdom" with the region's country in the Mac's language.
    static func sourceLabel(for item: WallpaperItem, locale: Locale = .current) -> String {
        guard item.source == .bing, let region = bingRegion(of: item) else {
            return item.source.displayName
        }
        if region.uppercased() == "ROW" { return "Bing, worldwide" }
        let country = region.split(separator: "-").last.map(String.init) ?? region
        let name = locale.localizedString(forRegionCode: country) ?? region
        return "Bing, \(name)"
    }
}
