import Foundation
import Testing

/// Parsing of saved responses from the two image services. The fixtures in Fixtures/ have the
/// same shape as real responses, with made-up text and example.com image links.
private final class FixtureBundle {}

private func fixture(_ name: String) throws -> Data {
    let url = try #require(Bundle(for: FixtureBundle.self).url(forResource: name, withExtension: "json"))
    return try Data(contentsOf: url)
}

@Suite("Windows Spotlight")
struct SpotlightParsingTests {
    @Test func readsAllFieldsOfAFullItem() throws {
        let items = try SpotlightSource.parse(fixture("spotlight"))
        let item = try #require(items.first)
        #expect(item.id == "1000000001")
        #expect(item.source == .spotlight)
        #expect(item.title == "A quiet lake")
        #expect(item.caption == "Sample Lake, Example Country")
        #expect(item.copyright == "© Sample Photographer / Example Agency")
        #expect(item.imageURL == URL(string: "https://example.com/images/sample-lake_3840x2160.jpg"))
    }

    @Test func removesTheEdgePrefixFromTheLearnMoreLink() throws {
        let item = try #require(try SpotlightSource.parse(fixture("spotlight")).first)
        #expect(item.infoURL == URL(string: "https://www.bing.com/spotlight?spotlightid=SampleLake"))
    }

    @Test func fillsInMissingFields() throws {
        let items = try SpotlightSource.parse(fixture("spotlight"))
        try #require(items.count >= 2)
        let item = items[1]
        // No entityId: the image file name is the id. No title: the caption is used.
        #expect(item.id == "sample-hills_3840x2160.jpg")
        #expect(item.title == "Sample Hills, Example Region")
        #expect(item.caption == "Sample Hills, Example Region")
        #expect(item.copyright == "")
        #expect(item.infoURL == URL(string: "https://example.com/learn-more"))
    }

    @Test func skipsItemsWithoutALandscapeImageOrWithBrokenJSON() throws {
        let items = try SpotlightSource.parse(fixture("spotlight"))
        #expect(items.count == 2)
    }

    @Test func emptyBatchGivesNoItems() throws {
        #expect(try SpotlightSource.parse(fixture("spotlight-empty")).isEmpty)
    }

    @Test func unexpectedResponseThrows() {
        #expect(throws: (any Error).self) { try SpotlightSource.parse(Data(#"{"images":[]}"#.utf8)) }
        #expect(throws: (any Error).self) { try SpotlightSource.parse(Data("not JSON".utf8)) }
    }
}

@Suite("Bing")
struct BingParsingTests {
    @Test func readsAllFieldsOfAFullItem() throws {
        let image = try #require(try BingSource.parse(fixture("bing")).images.first)
        #expect(image.name == "SampleRiver")
        #expect(image.startdate == "20260102")
        let item = image.item
        #expect(item.id == "SampleRiver")
        #expect(item.source == .bing)
        #expect(item.title == "Bridges over the river")
        #expect(item.caption == "Old town and river, Sample City, Example Country")
        #expect(item.copyright == "© Sample Photographer/Example Agency")
        #expect(item.infoURL == URL(string: "https://www.bing.com/search?q=Sample+City"))
    }

    @Test func asksForThe4KImage() throws {
        let item = try #require(try BingSource.parse(fixture("bing")).items.first)
        #expect(item.imageURL == URL(string: "https://www.bing.com/th?id=OHR.SampleRiver_EN-US0000000001_UHD.jpg"))
    }

    @Test func fillsInMissingFields() throws {
        let items = try BingSource.parse(fixture("bing"), honoringWallpaperFlag: true).items
        try #require(items.count == 2)
        let item = items[1]
        // No "(©" credit: the whole line is the caption. No title: the caption is used. No link.
        // No "wp" flag: counts as allowed.
        #expect(item.id == "SampleDunes")
        #expect(item.caption == "Sand dunes at sunrise, Example Desert")
        #expect(item.title == "Sand dunes at sunrise, Example Desert")
        #expect(item.copyright == "")
        #expect(item.infoURL == nil)
    }

    @Test func skipsImagesBingMarksAsNotForWallpaper() throws {
        let feed = try BingSource.parse(fixture("bing"), honoringWallpaperFlag: true)
        #expect(!feed.items.contains { $0.id == "SampleSculpture" })
        #expect(feed.withheld == ["SampleSculpture"])
    }

    @Test func keepsMarkedImagesWhenTheFlagIsOff() throws {
        let feed = try BingSource.parse(fixture("bing"), honoringWallpaperFlag: false)
        #expect(feed.items.map(\.id) == ["SampleRiver", "SampleSculpture", "SampleDunes"])
        #expect(feed.withheld.isEmpty)
    }

    @Test func unexpectedResponseThrows() {
        #expect(throws: (any Error).self) { try BingSource.parse(Data(#"{"batchrsp":{"items":[]}}"#.utf8)) }
        #expect(throws: (any Error).self) { try BingSource.parse(Data("not JSON".utf8)) }
    }
}

/// Combining saved feeds from several Bing regions. Fixtures bing-<market>.json: SampleTrain,
/// SampleRiver, SampleForest and SampleHarbor appear in several regions, SampleCastle only in
/// Germany and SampleLantern only in Japan. Japan marks SampleShrine as not for wallpaper.
@Suite("Bing regions")
struct BingRegionTests {
    private func feeds(honoringWallpaperFlag: Bool = false) throws -> [String: BingSource.Feed] {
        var feeds: [String: BingSource.Feed] = [:]
        for market in ["en-US", "en-GB", "de-DE", "ja-JP"] {
            feeds[market] = try BingSource.parse(fixture("bing-\(market)"), honoringWallpaperFlag: honoringWallpaperFlag)
        }
        return feeds
    }

    private func names(_ items: [WallpaperItem]) -> [String] { items.map(BingSource.imageName(of:)) }

    @Test func readsTheNameBingGivesThePhotoInEveryRegion() {
        #expect(BingSource.imageName(in: "/th?id=OHR.TadamiLineTrain_EN-US7961115982") == "TadamiLineTrain")
        #expect(BingSource.imageName(in: "/th?id=OHR.TadamiLineTrain_JA-JP0991078819") == "TadamiLineTrain")
        #expect(BingSource.imageName(in: "https://www.bing.com/th?id=OHR.BosqueGeese_ROW7807907805_UHD.jpg") == "BosqueGeese")
        #expect(BingSource.imageName(in: "/th?id=SomethingElse_EN-US1") == nil)
        #expect(BingSource.imageName(in: "/th?id=OHR._EN-US1") == nil)
    }

    @Test func namesImagesSavedBeforeNamesFromTheirLink() {
        // Before this change a Bing image's id was its date.
        let old = WallpaperItem(id: "20260102", source: .bing, title: "", caption: "", copyright: "",
                                imageURL: URL(string: "https://www.bing.com/th?id=OHR.SampleRiver_EN-US0000000001_UHD.jpg")!,
                                infoURL: nil)
        #expect(BingSource.imageName(of: old) == "SampleRiver")
    }

    @Test func linksWithoutANameStillGiveAnImage() throws {
        let data = Data(#"{"images":[{"startdate":"20260101","urlbase":"/th?id=Unusual_EN-US1","copyright":"Somewhere"}]}"#.utf8)
        let image = try #require(try BingSource.parse(data).images.first)
        #expect(image.name == "/th?id=Unusual_EN-US1")
    }

    @Test func eachPhotoAppearsOnceAcrossRegions() throws {
        let stream = try #require(BingSource.combine(try feeds(), local: "en-US"))
        // 16 images in four regions, 7 distinct photos.
        #expect(names(stream.items) == [
            "SampleHarbor", "SampleTrain", "SampleShrine", "SampleRiver", "SampleCastle", "SampleForest", "SampleLantern",
        ])
        #expect(Set(stream.items.map(\.id)).count == stream.items.count)
    }

    @Test func aSharedPhotoKeepsTheTextOfTheMacsOwnRegion() throws {
        let german = try #require(BingSource.combine(try feeds(), local: "de-DE"))
        let train = try #require(german.items.first { $0.id == "SampleTrain" })
        #expect(train.title == "Zug im Schnee")
        #expect(train.imageURL.absoluteString.contains("_DE-DE"))

        let american = try #require(BingSource.combine(try feeds(), local: "en-US"))
        #expect(american.items.first { $0.id == "SampleTrain" }?.title == "Train in the snow")
        // A photo the Mac's region doesn't have keeps the text of the region that has it.
        #expect(american.items.first { $0.id == "SampleLantern" }?.title == "灯籠の道")
    }

    @Test func mainPhotoIsTheMacsOwnRegionsNewest() throws {
        let all = try feeds()
        #expect(BingSource.combine(all, local: "en-US")?.main.id == "SampleTrain")
        let german = try #require(BingSource.combine(all, local: "de-DE"))
        #expect(german.main.id == "SampleHarbor")
        #expect(german.main.title == "Hafen am Morgen")
        #expect(BingSource.combine(all, local: "ja-JP")?.main.id == "SampleHarbor")
    }

    @Test func mainPhotoFallsBackToTheUSForAnUnknownRegion() throws {
        var all = try feeds()
        // Not fetched or failed:
        #expect(BingSource.combine(all, local: "xx-YY")?.main.id == "SampleTrain")
        // Answered with a full feed (Bing sends its worldwide feed to regions it doesn't know):
        let worldwide = Data(#"""
            {"images":[
            {"startdate":"20260104","urlbase":"/th?id=OHR.SampleLonely_ROW1","copyright":"Somewhere"},
            {"startdate":"20260103","urlbase":"/th?id=OHR.SampleHarbor_ROW2","copyright":"Harbor"}
            ]}
            """#.utf8)
        all["xx-YY"] = try BingSource.parse(worldwide)
        let stream = try #require(BingSource.combine(all, local: "xx-YY"))
        #expect(stream.main.id == "SampleTrain")
        #expect(stream.items.contains { $0.id == "SampleLonely" })
        #expect(BingSource.mainMarket(local: "en-NZ") == "en-US")
        #expect(BingSource.mainMarket(local: "de-DE") == "de-DE")
    }

    @Test func worldwideFeedsPlaceholderTitleIsReplacedByTheCaption() throws {
        let data = Data(#"{"images":[{"startdate":"20260104","urlbase":"/th?id=OHR.SampleGeese_ROW1","copyright":"Snow geese at dawn, New Mexico (© Someone/Agency)","title":"Info"}]}"#.utf8)
        let item = try #require(BingSource.parse(data).items.first)
        #expect(item.title == "Snow geese at dawn, New Mexico")
        #expect(BingSource.usableTitle("Taking the scenic route") == "Taking the scenic route")
        #expect(BingSource.usableTitle(" ") == nil)
    }

    @Test func mainPhotoFallsBackToTheUSWhenTheOwnRegionFails() throws {
        var all = try feeds()
        all["de-DE"] = nil
        #expect(BingSource.combine(all, local: "de-DE")?.main.id == "SampleTrain")
    }

    @Test func onSameDayTheMacsOwnRegionComesFirst() throws {
        let german = try #require(BingSource.combine(try feeds(), local: "de-DE"))
        #expect(names(german.items) == [
            "SampleHarbor", "SampleTrain", "SampleShrine", "SampleCastle", "SampleRiver", "SampleForest", "SampleLantern",
        ])
    }

    @Test func nextGoesThroughNewPhotosThenOlderOnesThenRoundAgain() throws {
        let stream = try #require(BingSource.combine(try feeds(), local: "en-US"))
        var current = stream.main
        #expect(current.id == "SampleTrain")
        var shown: Set<String> = [current.id]
        var order: [String] = []
        while let next = BingSource.firstUnshown(in: stream.items, shown: shown, current: current) {
            order.append(next.id)
            shown.insert(next.id)
            current = next
        }
        #expect(order == ["SampleHarbor", "SampleShrine", "SampleRiver", "SampleCastle", "SampleForest", "SampleLantern"])
        // Once all have been shown, Next goes round in the same order.
        #expect(BingSource.following(current, in: stream.items)?.id == "SampleHarbor")
        #expect(BingSource.following(stream.items[0], in: stream.items)?.id == "SampleTrain")
    }

    @Test func nextNeverPicksTheImageOnScreen() throws {
        let stream = try #require(BingSource.combine(try feeds(), local: "en-US"))
        let harbor = stream.items[0]
        #expect(BingSource.firstUnshown(in: stream.items, shown: [], current: harbor)?.id == "SampleTrain")
    }

    @Test func photosAlreadyShownDontComeBackWhenAnotherRegionGetsThemLater() throws {
        // A week later Brazil shows SampleRiver and SampleTrain, both shown before, plus a new photo.
        let later = try BingSource.parse(fixture("bing-pt-BR-later"))
        let stream = try #require(BingSource.combine(["pt-BR": later], local: "pt-BR"))
        #expect(stream.main.id == "SampleRiver")
        let shown: Set<String> = ["SampleTrain", "SampleRiver", "SampleHarbor"]
        #expect(BingSource.firstUnshown(in: stream.items, shown: shown, current: nil)?.id == "SampleBeach")
        #expect(BingSource.firstUnshown(in: stream.items, shown: shown.union(["SampleBeach"]), current: nil) == nil)
    }

    @Test func aPhotoNotForWallpaperInOneRegionIsSkippedInAll() throws {
        let stream = try #require(BingSource.combine(try feeds(honoringWallpaperFlag: true), local: "en-US"))
        #expect(stream.withheld == ["SampleShrine"])
        // en-GB allows it, but Japan doesn't.
        #expect(!stream.items.contains { $0.id == "SampleShrine" })
        #expect(stream.items.count == 6)
    }

    @Test func keepsEveryPhotoWhenTheFlagIsOff() throws {
        let stream = try #require(BingSource.combine(try feeds(), local: "en-US"))
        #expect(stream.withheld.isEmpty)
        #expect(stream.items.contains { $0.id == "SampleShrine" })
    }

    @Test func noImagesInAnyRegionGivesNoStream() {
        #expect(BingSource.combine([:], local: "en-US") == nil)
    }

    @Test func fetchesTheMacsRegionThenTheUSThenTheRest() {
        let markets = BingSource.orderedMarkets(local: "en-NZ")
        #expect(markets.prefix(2) == ["en-NZ", "en-US"])
        #expect(markets.count == BingSource.markets.count + 1)
        #expect(BingSource.orderedMarkets(local: "en-US").count == BingSource.markets.count)
        #expect(BingSource.orderedMarkets(local: "de-DE").first == "de-DE")
    }
}

@Suite("Region and daily check")
struct DailyCheckTests {
    private func date(_ text: String) throws -> Date { try #require(BingSource.switchTime(from: text)) }

    private func feed(_ name: String, starting: String?, wp: Bool = true) throws -> BingSource.Feed {
        let start = starting.map { "\"fullstartdate\":\"\($0)\"," } ?? ""
        let json = "{\"images\":[{\"startdate\":\"20260104\",\(start)\"urlbase\":\"/th?id=OHR.\(name)_X1\",\"copyright\":\"Somewhere\",\"wp\":\(wp)},"
            + "{\"startdate\":\"20260103\",\"urlbase\":\"/th?id=OHR.Older_X1\",\"copyright\":\"Somewhere\"}]}"
        return try BingSource.parse(Data(json.utf8))
    }

    @Test func theMarketUsesTheMacsLanguageAndRegion() {
        #expect(Market.make(preferredLanguages: ["de-DE", "en-DE"], region: "DE").locale == "de-DE")
        #expect(Market.make(preferredLanguages: ["zh-Hans-CN"], region: "CN").locale == "zh-CN")
        #expect(Market.make(preferredLanguages: ["ja"], region: "JP") == Market(locale: "ja-JP", country: "JP"))
        #expect(Market.make(preferredLanguages: [], region: nil) == .unitedStates)
    }

    @Test func bingsRegionFollowsTheCountryWhateverTheLanguage() {
        #expect(BingSource.ownMarket(for: Market(locale: "en-DE", country: "DE")) == "de-DE")
        #expect(BingSource.ownMarket(for: Market(locale: "fr-CA", country: "CA")) == "en-CA")
        #expect(BingSource.ownMarket(for: .unitedStates) == "en-US")
        // Not one of the combined regions: its own feed is still asked, and the US gives the daily photo.
        let newZealand = BingSource.ownMarket(for: Market(locale: "en-NZ", country: "NZ"))
        #expect(newZealand == "en-NZ")
        #expect(BingSource.mainMarket(local: newZealand) == "en-US")
    }

    @Test func readsWhenTheNextPhotoIsDue() throws {
        let start = try date("202601040800")
        #expect(start == Date(timeIntervalSince1970: 1_767_513_600))
        #expect(try feed("New", starting: "202601040800").nextSwitch == start.addingTimeInterval(86_400))
        // A photo that isn't allowed as wallpaper is skipped, but the switch happens all the same.
        #expect(try feed("New", starting: "202601040800", wp: false).nextSwitch == start.addingTimeInterval(86_400))
        #expect(try feed("New", starting: nil).nextSwitch == nil)
        #expect(BingSource.switchTime(from: "20260104") == nil)
        #expect(BingSource.switchTime(from: "2026-01-04T0") == nil)
    }

    @Test func theDailyPhotosOwnRegionDecidesWhenItIsDue() throws {
        let feeds = [
            "en-US": try feed("American", starting: "202601040800"),
            "de-DE": try feed("German", starting: "202601032300"),
        ]
        let german = try #require(BingSource.combine(feeds, local: "de-DE"))
        #expect(german.main.id == "German")
        #expect(german.nextSwitch == (try date("202601042300")))
        let newZealand = try #require(BingSource.combine(feeds, local: "en-NZ"))
        #expect(newZealand.main.id == "American")
        #expect(newZealand.nextSwitch == (try date("202601050800")))
        // When the Mac's own region didn't answer, the US photo stands in and is checked again soon.
        let standIn = try #require(BingSource.combine(["en-US": try feed("American", starting: "202601040800")], local: "de-DE"))
        #expect(standIn.main.id == "American")
        #expect(standIn.nextSwitch == .distantPast)
    }

    @Test func checksAgainAtTheSwitchOrAnHourLaterWhenBingIsLate() throws {
        // 08:00 in Germany, an hour before the US photo switches: yesterday's photo must not last all day.
        let early = try date("202601040700")
        let due = try date("202601040800")
        #expect(BingSource.nextCheck(nextSwitch: due, now: early, lateChecks: 0) == due)
        #expect(BingSource.nextCheck(nextSwitch: due, now: due, lateChecks: 0) == due.addingTimeInterval(3_600))
        #expect(BingSource.nextCheck(nextSwitch: .distantPast, now: early, lateChecks: 4) == early.addingTimeInterval(3_600))
        // Five late answers in a day are enough: then it waits for the next day, or for a new photo.
        #expect(BingSource.nextCheck(nextSwitch: .distantPast, now: early, lateChecks: 5) == .distantFuture)
        #expect(BingSource.nextCheck(nextSwitch: due, now: early, lateChecks: 5) == due)
        #expect(BingSource.nextCheck(nextSwitch: nil, now: early, lateChecks: 0) == .distantFuture)
    }

    @Test func learnMoreOnlyOpensSecureWebLinks() throws {
        func item(_ link: String?) throws -> WallpaperItem {
            WallpaperItem(id: "x", source: .bing, title: "", caption: "", copyright: "",
                          imageURL: try #require(URL(string: "https://example.com/x.jpg")),
                          infoURL: link.flatMap { URL(string: $0) })
        }
        #expect(try item("https://www.bing.com/search?q=x").learnMoreURL != nil)
        #expect(try item("HTTPS://www.bing.com").learnMoreURL != nil)
        for link in ["file:///Applications/Calculator.app", "http://example.com", "microsoft-edge:https://example.com", "x-apple.systempreferences:", "example.com"] {
            #expect(try item(link).learnMoreURL == nil)
        }
        #expect(try item(nil).learnMoreURL == nil)
    }
}
