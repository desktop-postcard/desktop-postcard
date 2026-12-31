import Foundation

/// Bing's image of the day, gathered from many Bing regions into one stream with no repeats.
/// Each region's feed has its newest image first, then the previous seven days.
enum BingSource {
    /// The regions whose feeds are combined. Each switches at about its own midnight and now and
    /// then gets local photos of its own. en-AU answers with Bing's worldwide feed, the full feed
    /// any region Bing doesn't know gets too, so only these regions count as the Mac's own when
    /// picking the photo of the day.
    static let markets = [
        "en-US", "en-GB", "en-CA", "en-AU", "en-IN", "de-DE",
        "fr-FR", "es-ES", "it-IT", "ja-JP", "zh-CN", "pt-BR",
    ]

    /// One image from one region's feed.
    struct Image: Equatable, Sendable {
        /// Bing's internal name for the photo, the same in every region (see `imageName(in:)`).
        let name: String
        /// The day the region showed it, like "20260102", in the region's own time zone.
        let startdate: String
        let item: WallpaperItem
    }

    /// One region's images Bing allows as wallpaper, plus the names of any it marks as not allowed.
    struct Feed: Sendable {
        let images: [Image]
        let withheld: Set<String>
        /// When the region is due to switch to its next photo: a day after its newest one started.
        var nextSwitch: Date?

        var items: [WallpaperItem] { images.map(\.item) }
    }

    /// All regions combined.
    struct Stream: Equatable, Sendable {
        /// The main photo of the day, which the daily check always shows (even if Next showed it
        /// before): the Mac's own region's newest if it's one of `markets`, otherwise the US one.
        let main: WallpaperItem
        /// Every distinct photo once, in the order Next goes through them: newest first, and on the
        /// same day the Mac's own region first, then the US, then the order of `markets`.
        let items: [WallpaperItem]
        /// Names of photos any region marks as not for wallpaper.
        let withheld: Set<String>
        /// When the region `main` comes from is due to switch to its next photo, if Bing said.
        var nextSwitch: Date?
    }

    /// Skip images Bing marks as not for wallpaper (the feed's `wp: false`), in every region.
    static let honorsWallpaperFlag = true

    private struct Archive: Decodable {
        struct Image: Decodable {
            let startdate: String
            /// When the region switched to it, in UTC, like "202601020800".
            let fullstartdate: String?
            let urlbase: String
            let copyright: String
            let copyrightlink: String?
            let title: String?
            /// Bing's wallpaper flag. Its own tooltip for `false`: "This image is not available
            /// to download as wallpaper." Missing counts as allowed.
            let wp: Bool?
        }
        let images: [Image]
    }

    // MARK: - Fetching

    /// How long to wait for the other regions once the region that gives the photo of the day
    /// has answered (or, if it failed, the US region that stands in for it), so one slow region
    /// doesn't hold back the wallpaper.
    static let gracePeriod: Duration = .seconds(5)

    /// Fetches every region in `markets` plus the Mac's own at the same time and combines them.
    /// A region that fails, or is still loading `gracePeriod` after the main region answered, is
    /// left out; it only fails as a whole if no region answers.
    static func fetchStream(local market: Market = .current) async throws -> Stream {
        let local = ownMarket(for: market)
        let wanted = orderedMarkets(local: local)
        let main = mainMarket(local: local)
        var feeds: [String: Feed] = [:]
        var firstError: Error?

        enum Outcome: Sendable {
            case feed(String, Result<Feed, Error>)
            case deadline
        }
        await withTaskGroup(of: Outcome.self) { group in
            for market in wanted {
                group.addTask {
                    do { return .feed(market, .success(try await fetch(market: market))) }
                    catch { return .feed(market, .failure(error)) }
                }
            }
            var pending = wanted.count
            var deadlineStarted = false
            var mainFailed = false
            let fallback = Market.unitedStates.locale
            for await outcome in group {
                guard case .feed(let market, let result) = outcome else {
                    group.cancelAll()  // Out of time: the regions still loading are left out.
                    continue
                }
                pending -= 1
                switch result {
                case .success(let feed): feeds[market] = feed
                case .failure(let error):
                    if firstError == nil { firstError = error }
                    if market == main { mainFailed = true }
                }
                // The photo of the day is known once the main region answers, or once the US one
                // has when the main region failed.
                let dayKnown = feeds[main] != nil || (mainFailed && feeds[fallback] != nil)
                if pending == 0 {
                    group.cancelAll()  // Everyone answered: stop the deadline timer.
                } else if dayKnown, !deadlineStarted {
                    deadlineStarted = true
                    group.addTask {
                        try? await Task.sleep(for: gracePeriod)
                        return .deadline
                    }
                }
            }
        }
        if let stream = combine(feeds, local: local) { return stream }
        throw firstError ?? WallpaperError.noImages
    }

    static func fetch(market: String) async throws -> Feed {
        var components = URLComponents(string: "https://www.bing.com/HPImageArchive.aspx")!
        components.queryItems = [
            URLQueryItem(name: "format", value: "js"),
            URLQueryItem(name: "idx", value: "0"),
            URLQueryItem(name: "n", value: "8"),
            URLQueryItem(name: "mkt", value: market),
        ]
        let data = try await fetchData(from: components.url!)
        let feed = try parse(data)
        guard !feed.images.isEmpty else { throw WallpaperError.noImages }
        return feed
    }

    // MARK: - Parsing

    static func parse(_ data: Data, honoringWallpaperFlag: Bool = honorsWallpaperFlag) throws -> Feed {
        let archive = try JSONDecoder().decode(Archive.self, from: data)
        var images: [Image] = []
        var withheld: Set<String> = []
        for image in archive.images {
            guard let imageURL = URL(string: "https://www.bing.com\(image.urlbase)_UHD.jpg") else {
                continue
            }
            let name = imageName(in: image.urlbase) ?? image.urlbase
            if honoringWallpaperFlag && image.wp == false {
                withheld.insert(name)
                continue
            }

            // Copyright looks like "A lake at sunset, Somewhere (© Photographer/Agency)".
            var caption = image.copyright
            var credit = ""
            if let range = image.copyright.range(of: " (©", options: .backwards) {
                caption = String(image.copyright[..<range.lowerBound])
                credit = String(image.copyright[range.upperBound...])
                    .trimmingCharacters(in: CharacterSet(charactersIn: ") "))
                credit = "© " + credit
            }

            images.append(Image(name: name, startdate: image.startdate, item: WallpaperItem(
                id: name,
                source: .bing,
                title: usableTitle(image.title) ?? caption,
                caption: caption,
                copyright: credit,
                imageURL: imageURL,
                infoURL: image.copyrightlink.flatMap { URL(string: $0) }
            )))
        }
        // The newest image's, even if it's withheld: the switch happens all the same.
        let nextSwitch = archive.images.first?.fullstartdate
            .flatMap(switchTime(from:))?.addingTimeInterval(24 * 60 * 60)
        return Feed(images: images, withheld: withheld, nextSwitch: nextSwitch)
    }

    /// Reads a time like "202601020800" (UTC).
    static func switchTime(from text: String) -> Date? {
        guard text.count == 12, text.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMddHHmm"
        return formatter.date(from: text)
    }

    /// A photo's own title, or nil when there is none. Bing's worldwide feed (en-AU, and any region
    /// Bing doesn't know) gives every photo the title "Info"; the caption is used then.
    static func usableTitle(_ title: String?) -> String? {
        guard let title = title?.trimmingCharacters(in: .whitespaces), !title.isEmpty,
              title.caseInsensitiveCompare("Info") != .orderedSame else { return nil }
        return title
    }

    /// Bing's internal name for a photo: the part after "OHR." and before the first "_" of its
    /// link, so "TadamiLineTrain" in "/th?id=OHR.TadamiLineTrain_EN-US7961115982". It's the same in
    /// every region, while the part after it and the title differ.
    static func imageName(in link: String) -> String? {
        guard let start = link.range(of: "OHR.") else { return nil }
        let name = link[start.upperBound...].prefix { $0 != "_" }
        return name.isEmpty ? nil : String(name)
    }

    /// The name of a Bing image, also for ones saved before images were named (their id was a date).
    static func imageName(of item: WallpaperItem) -> String {
        imageName(in: item.imageURL.absoluteString) ?? item.id
    }

    // MARK: - The daily check

    /// How many times a day the app asks again for a photo that is late.
    static let lateCheckLimit = 5

    /// When to ask Bing again after a check at `now`: at the region's next switch, or in an hour if that
    /// has passed and Bing still answers with the old photo. After `lateCheckLimit` of those, or without
    /// a switch time, only on the next day, so a region that stops updating isn't asked every hour for good.
    static func nextCheck(nextSwitch: Date?, now: Date, lateChecks: Int) -> Date {
        guard let nextSwitch else { return .distantFuture }
        if nextSwitch > now { return nextSwitch }
        return lateChecks < lateCheckLimit ? now.addingTimeInterval(60 * 60) : .distantFuture
    }

    // MARK: - Combining

    /// The region that counts as the Mac's own: the one in `markets` for its country, whatever language
    /// the Mac uses, otherwise its own language and region.
    static func ownMarket(for market: Market) -> String {
        markets.first { $0.hasSuffix("-\(market.country)") } ?? market.locale
    }

    /// The Mac's own region, then the US, then the rest of `markets`, each once.
    static func orderedMarkets(local: String) -> [String] {
        var seen: Set<String> = []
        return ([local, Market.unitedStates.locale] + markets).filter { seen.insert($0).inserted }
    }

    /// Combines the regions' feeds, keyed by market like "de-DE", into one stream where each photo
    /// appears once. A photo keeps the text of the first region in `orderedMarkets` that has it and
    /// the newest date any region gave it. Returns nil if no region has an image.
    static func combine(_ feeds: [String: Feed], local: String) -> Stream? {
        let withheld = feeds.values.reduce(into: Set<String>()) { $0.formUnion($1.withheld) }

        struct Entry {
            let item: WallpaperItem
            var date: String
            let rank: Int
            let index: Int
        }
        var entries: [String: Entry] = [:]
        for (rank, market) in orderedMarkets(local: local).enumerated() {
            guard let feed = feeds[market] else { continue }
            for (index, image) in feed.images.enumerated() where !withheld.contains(image.name) {
                if var entry = entries[image.name] {
                    entry.date = max(entry.date, image.startdate)
                    entries[image.name] = entry
                } else {
                    entries[image.name] = Entry(item: image.item, date: image.startdate, rank: rank, index: index)
                }
            }
        }
        let items = entries.values.sorted { a, b in
            if a.date != b.date { return a.date > b.date }
            if a.rank != b.rank { return a.rank < b.rank }
            return a.index < b.index
        }.map(\.item)
        guard !items.isEmpty else { return nil }

        func newest(_ market: String) -> WallpaperItem? {
            guard let name = feeds[market]?.images.first(where: { !withheld.contains($0.name) })?.name
            else { return nil }
            return entries[name]?.item
        }
        let mainMarket = mainMarket(local: local)
        if let main = newest(mainMarket) {
            return Stream(main: main, items: items, withheld: withheld, nextSwitch: feeds[mainMarket]?.nextSwitch)
        }
        // That region didn't answer, so another one's photo stands in. A switch time in the past makes the
        // app look for the right photo again in an hour (see `nextCheck`).
        let standIn = newest(Market.unitedStates.locale) ?? items[0]
        return Stream(main: standIn, items: items, withheld: withheld, nextSwitch: .distantPast)
    }

    /// The region whose newest photo is the photo of the day: the Mac's own if it's one of
    /// `markets`, otherwise the US. A region Bing doesn't know still answers, with Bing's
    /// worldwide feed, so its answer can't tell whether Bing knows it.
    static func mainMarket(local: String) -> String {
        markets.contains(local) ? local : Market.unitedStates.locale
    }

    // MARK: - Choosing

    /// What Next shows: the first photo in stream order that hasn't been shown and isn't on screen.
    /// Nil when every one has been shown.
    static func firstUnshown(in items: [WallpaperItem], shown: Set<String>, current: WallpaperItem?) -> WallpaperItem? {
        let currentName = current.map(imageName(of:))
        return items.first {
            let name = imageName(of: $0)
            return name != currentName && !shown.contains(name)
        }
    }

    /// When every photo has been shown: the one after the image on screen, going round to the
    /// first, so Next still changes the wallpaper.
    static func following(_ current: WallpaperItem?, in items: [WallpaperItem]) -> WallpaperItem? {
        guard !items.isEmpty else { return nil }
        guard let current,
              let index = items.firstIndex(where: { imageName(of: $0) == imageName(of: current) }) else {
            return items[0]
        }
        return items[(index + 1) % items.count]
    }
}
