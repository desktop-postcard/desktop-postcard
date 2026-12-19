import Foundation

/// Where a wallpaper comes from.
enum SourceKind: String, Codable, CaseIterable, Identifiable {
    case spotlight
    case bing

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .spotlight: return "Windows Spotlight"
        case .bing: return "Bing"
        }
    }
}

/// One wallpaper image plus the text shown about it in the menu.
struct WallpaperItem: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let source: SourceKind
    let title: String
    let caption: String
    let copyright: String
    let imageURL: URL
    let infoURL: URL?
}

enum WallpaperError: LocalizedError {
    case badResponse
    case noImages

    var errorDescription: String? {
        switch self {
        case .badResponse: return "The image service returned an unexpected response."
        case .noImages: return "The image service returned no images."
        }
    }
}

/// What the menu says when getting or setting an image failed: short and plain, instead of
/// the system's own wording.
func plainMessage(for error: Error) -> String {
    if let urlError = error as? URLError {
        switch urlError.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed,
             .internationalRoamingOff:
            return "You're offline, so there's no new image."
        default:
            return "The image service isn't responding."
        }
    }
    if error is DecodingError {
        return "The image service has changed. An app update may fix this."
    }
    switch error as? WallpaperError {
    case .badResponse: return "The image service isn't responding."
    case .noImages: return "The image service has no images right now."
    case nil: return "Couldn't set the wallpaper. \(error.localizedDescription)"
    }
}

/// Market used for both services, e.g. language "en-US" and country "US".
struct Market: Equatable {
    let locale: String
    let country: String

    static let unitedStates = Market(locale: "en-US", country: "US")

    static var current: Market {
        let language = Locale.current.language.languageCode?.identifier ?? "en"
        let country = Locale.current.region?.identifier ?? "US"
        return Market(locale: "\(language)-\(country)", country: country)
    }
}

extension URLSession {
    /// The session for every request the app makes: it neither stores nor sends cookies, so Bing's visitor ID
    /// cookie isn't kept or sent back. Making it also deletes the cookies earlier versions stored.
    static let noCookies: URLSession = {
        HTTPCookieStorage.shared.removeCookies(since: .distantPast)
        let configuration = URLSessionConfiguration.default
        configuration.httpCookieStorage = nil
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        return URLSession(configuration: configuration)
    }()
}

func fetchData(from url: URL) async throws -> Data {
    var request = URLRequest(url: url)
    request.cachePolicy = .reloadIgnoringLocalCacheData
    request.timeoutInterval = 30
    let (data, response) = try await URLSession.noCookies.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
        throw WallpaperError.badResponse
    }
    return data
}
