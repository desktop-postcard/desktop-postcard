import Foundation
import Testing

/// The plain messages the menu shows instead of the system's wording.
@Suite("Error messages")
struct ErrorMessageTests {
    @Test func offline() {
        #expect(plainMessage(for: URLError(.notConnectedToInternet)) == "You're offline, so there's no new image.")
        #expect(plainMessage(for: URLError(.networkConnectionLost)) == "You're offline, so there's no new image.")
    }

    @Test func serviceNotResponding() {
        #expect(plainMessage(for: URLError(.timedOut)) == "The image service isn't responding.")
        #expect(plainMessage(for: URLError(.cannotFindHost)) == "The image service isn't responding.")
        #expect(plainMessage(for: WallpaperError.badResponse) == "The image service isn't responding.")
    }

    @Test func serviceChangedItsFormat() {
        #expect(throws: DecodingError.self) { try SpotlightSource.parse(Data("{}".utf8)) }
        do {
            _ = try BingSource.parse(Data("[]".utf8))
            Issue.record("Expected a decoding error")
        } catch {
            #expect(plainMessage(for: error) == "The image service has changed. An app update may fix this.")
        }
    }

    @Test func noImages() {
        #expect(plainMessage(for: WallpaperError.noImages) == "The image service has no images right now.")
    }

    @Test func otherErrorsKeepTheSystemDetail() {
        let error = CocoaError(.fileWriteOutOfSpace)
        #expect(plainMessage(for: error).hasPrefix("Couldn't set the wallpaper. "))
    }
}
