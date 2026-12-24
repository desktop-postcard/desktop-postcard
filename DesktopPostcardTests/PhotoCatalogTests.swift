import Foundation
import Testing

/// The list Choose Image shows: both sources together, newest first, no repeats, two weeks back.
@Suite("Choose Image list")
struct PhotoCatalogTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let day: TimeInterval = 24 * 60 * 60

    private func spotlight(_ id: String) -> WallpaperItem {
        WallpaperItem(id: id, source: .spotlight, title: "Spotlight \(id)", caption: "", copyright: "",
                      imageURL: URL(string: "https://example.com/\(id)_3840x2160.jpg")!, infoURL: nil)
    }

    private func bing(_ name: String, region: String = "EN-US") -> WallpaperItem {
        WallpaperItem(id: name, source: .bing, title: "Bing \(name) \(region)", caption: "", copyright: "",
                      imageURL: URL(string: "https://www.bing.com/th?id=OHR.\(name)_\(region)1234567890_UHD.jpg")!,
                      infoURL: nil)
    }

    @Test func combinesBothSources() {
        var catalog = PhotoCatalog()
        catalog.add([bing("River"), spotlight("1"), bing("Hills"), spotlight("2")], at: start)
        let photos = catalog.recent(now: start)
        #expect(photos.map(\.title) == ["Bing River EN-US", "Spotlight 1", "Bing Hills EN-US", "Spotlight 2"])
        #expect(Set(photos.map(\.source)) == [.spotlight, .bing])
    }

    @Test func columnsFitTheWidth() {
        func columns(_ width: Double) -> Int {
            PhotoCatalog.columnCount(width: width, minimumTile: 220, spacing: 16)
        }
        #expect(columns(0) == 1)
        #expect(columns(455) == 1)
        #expect(columns(456) == 2)
        #expect(columns(780) == 3)
    }

    @Test func arrowKeysMoveThroughTheGrid() {
        // 3 columns: 0 1 2 / 3 4 5 / 6 7
        func move(_ direction: PhotoCatalog.Direction, _ index: Int) -> Int {
            PhotoCatalog.move(direction, from: index, count: 8, columns: 3)
        }
        #expect(move(.right, 2) == 3)
        #expect(move(.right, 7) == 7)
        #expect(move(.left, 3) == 2)
        #expect(move(.left, 0) == 0)
        #expect(move(.down, 1) == 4)
        #expect(move(.down, 5) == 7)
        #expect(move(.down, 6) == 6)
        #expect(move(.up, 4) == 1)
        #expect(move(.up, 1) == 1)
    }

    @Test func newestFirst() {
        var catalog = PhotoCatalog()
        catalog.add([spotlight("old")], at: start)
        catalog.add([bing("Middle")], at: start + day)
        catalog.add([spotlight("new")], at: start + 2 * day)
        #expect(catalog.recent(now: start + 2 * day).map(\.id) == ["new", "Middle", "old"])
    }

    @Test func noRepeats() {
        var catalog = PhotoCatalog()
        catalog.add([spotlight("1"), spotlight("2")], at: start)
        // Spotlight sends the same photo again; Bing sends one photo from two regions.
        catalog.add([spotlight("1"), bing("Lake", region: "EN-US"), bing("Lake", region: "DE-DE")], at: start + day)
        let photos = catalog.recent(now: start + day)
        #expect(photos.count == 3)
        #expect(photos.filter { $0.id == "1" }.count == 1)
        #expect(photos.filter { $0.source == .bing }.count == 1)
    }

    @Test func aRepeatKeepsItsFirstDate() {
        var catalog = PhotoCatalog()
        catalog.add([spotlight("first")], at: start)
        catalog.add([spotlight("second")], at: start + day)
        catalog.add([spotlight("first")], at: start + 2 * day)
        #expect(catalog.recent(now: start + 2 * day).map(\.id) == ["second", "first"])
    }

    @Test func goesBackTwoWeeks() {
        var catalog = PhotoCatalog()
        catalog.add([spotlight("15 days")], at: start)
        catalog.add([spotlight("13 days")], at: start + 2 * day)
        catalog.add([bing("Today")], at: start + 15 * day)
        let now = start + 15 * day
        #expect(catalog.recent(now: now).map(\.id) == ["Today", "13 days"])
        // Photos past the window are also dropped from what's saved.
        #expect(!catalog.entries.contains { $0.item.id == "15 days" })
        // And the list keeps getting shorter as time passes, even without a new fetch.
        #expect(catalog.recent(now: start + 17 * day).map(\.id) == ["Today"])
    }

    @Test func keepsAtMostTheLimit() {
        var catalog = PhotoCatalog()
        catalog.add((0..<(PhotoCatalog.limit + 10)).map { spotlight("\($0)") }, at: start)
        let photos = catalog.recent(now: start)
        #expect(photos.count == PhotoCatalog.limit)
        #expect(photos.first?.id == "0")
    }

    @Test func survivesSaving() throws {
        var catalog = PhotoCatalog()
        catalog.add([bing("River"), spotlight("1")], at: start)
        let decoded = try JSONDecoder().decode(PhotoCatalog.self, from: JSONEncoder().encode(catalog))
        #expect(decoded == catalog)
    }

    @Test func smallBingThumbnailAndNoneForSpotlight() {
        #expect(PhotoCatalog.thumbnailURL(for: bing("River"))
            == URL(string: "https://www.bing.com/th?id=OHR.River_EN-US1234567890_640x360.jpg"))
        #expect(PhotoCatalog.thumbnailURL(for: spotlight("1")) == nil)
    }

    @Test func labelsTheSourceAndBingRegion() {
        let english = Locale(identifier: "en_US")
        #expect(PhotoCatalog.sourceLabel(for: spotlight("1"), locale: english) == "Windows Spotlight")
        #expect(PhotoCatalog.sourceLabel(for: bing("River", region: "EN-GB"), locale: english) == "Bing, United Kingdom")
        #expect(PhotoCatalog.sourceLabel(for: bing("River", region: "JA-JP"), locale: english) == "Bing, Japan")
        #expect(PhotoCatalog.sourceLabel(for: bing("River", region: "ROW"), locale: english) == "Bing, worldwide")
        #expect(PhotoCatalog.bingRegion(of: bing("River", region: "DE-DE")) == "DE-DE")
    }

    @Test func samePhotoAcrossRegions() {
        #expect(PhotoCatalog.isSamePhoto(bing("Lake", region: "EN-US"), bing("Lake", region: "FR-FR")))
        #expect(!PhotoCatalog.isSamePhoto(bing("Lake"), bing("River")))
        #expect(!PhotoCatalog.isSamePhoto(spotlight("1"), spotlight("2")))
    }
}
