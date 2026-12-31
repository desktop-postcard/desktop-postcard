import AppKit
import Observation

/// Fetches images, keeps track of the current one and applies it to every display.
@MainActor
@Observable
final class WallpaperManager {
    private(set) var source: SourceKind
    private(set) var current: WallpaperItem?
    private(set) var isLoading = false
    /// Set when Source changes while an image loads: the new source's image loads right after it.
    private var sourceChangedWhileLoading = false
    private(set) var lastError: String?

    /// Recent photos from both sources for Choose Image, and whether it's looking for new ones.
    private(set) var catalog = PhotoCatalog()
    private(set) var isLoadingPhotos = false

    /// Spotlight images from the latest fetch that can still be stepped through with Next.
    private var queue: [WallpaperItem] = []
    /// Bing's photos from all regions, in the order Next goes through them, and when they were fetched.
    private var bingQueue: [WallpaperItem] = []
    private var bingQueueDate: Date?
    private var lastRefresh: Date?
    private var timer: Timer?

    /// Each source keeps its own history (oldest first, so Previous can go back; `position` is
    /// the one on screen) and its own image of the day, so switching sources never mixes them.
    private var histories: [SourceKind: [WallpaperItem]] = [:]
    private var positions: [SourceKind: Int] = [:]
    private var todayItems: [SourceKind: WallpaperItem] = [:]
    private var todayDates: [SourceKind: Date] = [:]
    /// When Bing's next photo is due, which is rarely at the Mac's own midnight.
    private var bingNextCheck: Date?
    /// How many of today's checks found that photo late.
    private var bingLateChecks = 0
    private static let historyLimit = 50

    private var history: [WallpaperItem] {
        get { histories[source] ?? [] }
        set { histories[source] = newValue }
    }

    private var position: Int {
        get { positions[source] ?? -1 }
        set { positions[source] = newValue }
    }

    var canGoBack: Bool { position > 0 }

    /// The image the daily check picked for the active source today, if it has run today and, for
    /// Bing, no newer photo is due yet.
    var todayItem: WallpaperItem? {
        guard isToday(todayDates[source]) else { return nil }
        if source == .bing {
            guard let bingNextCheck, Date() < bingNextCheck else { return nil }
        }
        return todayItems[source]
    }

    var isShowingToday: Bool {
        guard let todayItem, let current else { return false }
        // The same Bing photo picked from another region counts too (its text differs).
        return PhotoCatalog.isSamePhoto(todayItem, current)
    }

    private let defaults = UserDefaults.standard
    private enum Key {
        static let source = "source"
        static let current = "currentItem"
        static let lastRefresh = "lastRefresh"
        static let bingNextCheck = "bingNextCheck"
        static let seen = "seenIDs"
        static let shownBingNames = "shownBingNames"
        static let catalog = "photoCatalog"
        static func history(_ source: SourceKind) -> String { "history.\(source.rawValue)" }
        static func position(_ source: SourceKind) -> String { "historyPosition.\(source.rawValue)" }
        static func today(_ source: SourceKind) -> String { "todayItem.\(source.rawValue)" }
        static func todayDate(_ source: SourceKind) -> String { "todayDate.\(source.rawValue)" }
    }

    init() {
        source = SourceKind(rawValue: defaults.string(forKey: Key.source) ?? "") ?? .spotlight
        if let data = defaults.data(forKey: Key.current) {
            current = try? JSONDecoder().decode(WallpaperItem.self, from: data)
        }
        lastRefresh = defaults.object(forKey: Key.lastRefresh) as? Date
        bingNextCheck = defaults.object(forKey: Key.bingNextCheck) as? Date

        let decoder = JSONDecoder()
        for kind in SourceKind.allCases {
            if let data = defaults.data(forKey: Key.history(kind)),
               let saved = try? decoder.decode([WallpaperItem].self, from: data), !saved.isEmpty {
                histories[kind] = saved
                positions[kind] = max(0, min(defaults.integer(forKey: Key.position(kind)), saved.count - 1))
            } else if let current, current.source == kind {
                histories[kind] = [current]
                positions[kind] = 0
            }
            if let data = defaults.data(forKey: Key.today(kind)) {
                todayItems[kind] = try? decoder.decode(WallpaperItem.self, from: data)
                todayDates[kind] = defaults.object(forKey: Key.todayDate(kind)) as? Date
            } else if let current, current.source == kind {
                todayItems[kind] = current
                todayDates[kind] = lastRefresh
            }
        }

        // Bing's record of shown photos starts with the history kept before there was one.
        if defaults.object(forKey: Key.shownBingNames) == nil {
            let names = (histories[.bing] ?? []).map(BingSource.imageName(of:))
            defaults.set(names, forKey: Key.shownBingNames)
        }

        loadCatalog()
        observeSystem()
        Task { await self.start() }
    }

    // MARK: - Actions

    /// Switches source and shows its image of the day, fetching it only if it isn't known yet. If an
    /// image is still loading, that happens as soon as it's done.
    func setSource(_ newSource: SourceKind) {
        guard newSource != source else { return }
        source = newSource
        defaults.set(newSource.rawValue, forKey: Key.source)
        Task {
            if isLoading { sourceChangedWhileLoading = true } else { await showToday() }
        }
    }

    /// Fetches the newest image from the active source and applies it. The automatic check leaves the
    /// wallpaper alone when Bing's photo is still the one it set before, so it doesn't replace a photo
    /// picked in Choose Image for nothing.
    func refresh(automatically: Bool = false) async {
        await run {
            // Source can change while this loads, so everything below uses the one it started with.
            let source = self.source
            let pick: WallpaperItem
            var nextCheck: Date?
            if source == .bing {
                // Always the main photo of the day, even if Next already showed it from another region.
                let stream = try await self.fetchBing()
                pick = stream.main
                let now = Date()
                if !self.isToday(self.todayDates[.bing]) { self.bingLateChecks = 0 }
                nextCheck = BingSource.nextCheck(nextSwitch: stream.nextSwitch, now: now, lateChecks: self.bingLateChecks)
                if let due = stream.nextSwitch, due <= now { self.bingLateChecks += 1 } else { self.bingLateChecks = 0 }
            } else {
                let items = try await self.fetchSpotlightItems()
                self.queue = items
                let seen = self.seenIDs
                // Spotlight rotates, so prefer something not shown before.
                pick = items.first { !seen.contains($0.id) } ?? items[0]
            }
            // Source was changed meanwhile: its image loads next, so don't show this one first.
            guard self.source == source else { return }
            let isSamePhoto = self.todayItems[source].map { PhotoCatalog.isSamePhoto($0, pick) } ?? false
            if automatically, source == .bing, isSamePhoto, self.currentFileExists {
                self.reapply()
            } else {
                try await self.show(pick)
            }
            let now = Date()
            self.todayItems[source] = pick
            self.todayDates[source] = now
            if let data = try? JSONEncoder().encode(pick) {
                self.defaults.set(data, forKey: Key.today(source))
            }
            self.defaults.set(now, forKey: Key.todayDate(source))
            if let nextCheck {
                self.bingNextCheck = nextCheck
                self.defaults.set(nextCheck, forKey: Key.bingNextCheck)
            }
            self.lastRefresh = now
            self.defaults.set(self.lastRefresh, forKey: Key.lastRefresh)
        }
    }

    /// Returns to today's image after Previous or Next, checking for a new one if the day has changed.
    func showToday() async {
        guard let todayItem else {
            await refresh()
            return
        }
        await run { try await self.show(todayItem) }
    }

    /// Goes back to the image shown before this one.
    func previous() async {
        guard canGoBack else { return }
        await run {
            try await self.show(self.history[self.position - 1], record: false)
            self.setPosition(self.position - 1)
        }
    }

    /// Moves on to a different image: forward again after Previous, otherwise a new one from the source.
    func next() async {
        if position >= 0, position < history.count - 1 {
            await run {
                try await self.show(self.history[self.position + 1], record: false)
                self.setPosition(self.position + 1)
            }
            return
        }
        await run {
            if self.source == .bing {
                let item = try await self.nextBing()
                try await self.show(item)
                return
            }
            if let item = self.nextQueued() {
                try await self.show(item)
                return
            }
            let items = try await self.fetchSpotlightItems()
            self.queue = items
            let seen = self.seenIDs
            let currentID = self.current?.id
            let pick = items.first { !seen.contains($0.id) }
                ?? items.first { $0.id != currentID }
                ?? items[0]
            try await self.show(pick)
        }
    }

    // MARK: - Choose Image

    /// The photos Choose Image shows, from both sources, newest first.
    var recentPhotos: [WallpaperItem] { catalog.recent() }

    /// Sets a photo picked in Choose Image on every display. It doesn't change the Source or
    /// what the daily update picks. Returns false if it did nothing because another image was
    /// still loading; otherwise `lastError` says whether it worked.
    func choose(_ item: WallpaperItem) async -> Bool {
        await run { try await self.show(item, record: false) }
    }

    /// Looks for new photos from both sources for Choose Image without changing the wallpaper.
    /// A source that fails is left out; the photos already known stay.
    func loadRecentPhotos() async {
        guard !isLoadingPhotos else { return }
        isLoadingPhotos = true
        defer { isLoadingPhotos = false }
        async let bing = Self.recentBing()
        async let spotlight = Self.recentSpotlight()
        let (stream, spotlightItems) = await (bing, spotlight)
        let bingItems = stream?.items ?? []
        if let withheld = stream?.withheld, !withheld.isEmpty {
            forgetWithheld(withheld)
            catalog.remove { $0.source == .bing && withheld.contains(BingSource.imageName(of: $0)) }
        }
        // Each list is newest first; alternate them so neither source fills the top of the list.
        var merged: [WallpaperItem] = []
        for index in 0..<max(bingItems.count, spotlightItems.count) {
            if index < bingItems.count { merged.append(bingItems[index]) }
            if index < spotlightItems.count { merged.append(spotlightItems[index]) }
        }
        addToCatalog(merged)
    }

    /// The 4K file of a photo if it's still on disk (the last ten shown are kept).
    func downloadedFile(for item: WallpaperItem) -> URL? {
        guard let file = try? localFile(for: item),
              FileManager.default.fileExists(atPath: file.path) else { return nil }
        return file
    }

    private static func recentBing() async -> BingSource.Stream? {
        try? await BingSource.fetchStream()
    }

    private static func recentSpotlight() async -> [WallpaperItem] {
        if let items = try? await SpotlightSource.fetch(market: .current), items.count > 1 { return items }
        return (try? await SpotlightSource.fetch(market: .unitedStates)) ?? []
    }

    private func addToCatalog(_ items: [WallpaperItem]) {
        catalog.add(items)
        if let data = try? JSONEncoder().encode(catalog) {
            defaults.set(data, forKey: Key.catalog)
        }
    }

    /// Reads the saved photo list, or starts it from the images already shown.
    private func loadCatalog() {
        if let data = defaults.data(forKey: Key.catalog),
           let saved = try? JSONDecoder().decode(PhotoCatalog.self, from: data) {
            catalog = saved
        } else {
            let shown = SourceKind.allCases.flatMap { (histories[$0] ?? []).reversed() }
            addToCatalog((current.map { [$0] } ?? []) + shown)
        }
    }

    /// Whether the current image is known and still on disk.
    private var currentFileExists: Bool {
        guard let current, let file = try? localFile(for: current) else { return false }
        return FileManager.default.fileExists(atPath: file.path)
    }

    /// Sets the current image again, e.g. after a display is connected or the Space changes.
    func reapply() {
        guard let current, let file = try? localFile(for: current),
              FileManager.default.fileExists(atPath: file.path) else { return }
        try? apply(file)
    }

    // MARK: - Internals

    private func reapplyAfterSwitch() async {
        reapply()
        for delay in [0.15, 0.35, 0.5, 1.0] {
            try? await Task.sleep(for: .seconds(delay))
            reapply()
        }
    }

    private func start() async {
        // The image on screen may come from the other source if it was picked in Choose Image.
        if let current, isToday(lastRefresh),
           let file = try? localFile(for: current),
           FileManager.default.fileExists(atPath: file.path) {
            try? apply(file)
            await refreshIfNewDay()
        } else {
            await refresh(automatically: true)
        }
    }

    private func refreshIfNewDay() async {
        if todayItem == nil { await refresh(automatically: true) }
    }

    /// Returns false, without doing the work, if something else is loading.
    @discardableResult
    private func run(_ work: @escaping () async throws -> Void) async -> Bool {
        guard !isLoading else { return false }
        isLoading = true
        defer {
            isLoading = false
            if sourceChangedWhileLoading {
                sourceChangedWhileLoading = false
                Task { await showToday() }
            }
        }
        do {
            try await work()
            lastError = nil
        } catch {
            lastError = plainMessage(for: error)
        }
        return true
    }

    /// Fetches Spotlight for the Mac's region first. If that fails or comes back nearly empty (a
    /// region the service doesn't know), falls back to US English.
    private func fetchSpotlightItems() async throws -> [WallpaperItem] {
        let local = Market.current
        do {
            let items = try await SpotlightSource.fetch(market: local)
            if items.count > 1 || local == .unitedStates { return items }
        } catch {
            if local == .unitedStates { throw error }
        }
        return try await SpotlightSource.fetch(market: .unitedStates)
    }

    /// Fetches Bing's photos from all regions as one stream and keeps them for Next.
    private func fetchBing() async throws -> BingSource.Stream {
        let stream = try await BingSource.fetchStream()
        forgetWithheld(stream.withheld)
        bingQueue = stream.items
        bingQueueDate = Date()
        return stream
    }

    /// Bing's next photo: today's other new photos from any region, then older ones, skipping any
    /// already shown. Fetches again on a new day, or at most hourly once all have been shown.
    private func nextBing() async throws -> WallpaperItem {
        if bingQueue.isEmpty || !isToday(bingQueueDate) { _ = try await fetchBing() }
        if let pick = BingSource.firstUnshown(in: bingQueue, shown: shownBingNames, current: current) {
            return pick
        }
        if let fetched = bingQueueDate, Date().timeIntervalSince(fetched) > 60 * 60 {
            _ = try await fetchBing()
            if let pick = BingSource.firstUnshown(in: bingQueue, shown: shownBingNames, current: current) {
                return pick
            }
        }
        // Every photo has been shown: go round them again so Next still changes the wallpaper.
        guard let pick = BingSource.following(current, in: bingQueue) else { throw WallpaperError.noImages }
        return pick
    }

    /// Drops Bing images that Bing has marked as not for wallpaper (by name, so in every region)
    /// from the saved history and from today's image, so Previous and Today's Image never set them again.
    private func forgetWithheld(_ withheld: Set<String>) {
        guard !withheld.isEmpty else { return }
        func isWithheld(_ item: WallpaperItem) -> Bool { withheld.contains(BingSource.imageName(of: item)) }
        if let today = todayItems[.bing], isWithheld(today) {
            todayItems[.bing] = nil
            todayDates[.bing] = nil
            defaults.removeObject(forKey: Key.today(.bing))
            defaults.removeObject(forKey: Key.todayDate(.bing))
        }
        guard source == .bing else { return }
        let old = history
        let kept = old.filter { !isWithheld($0) }
        guard kept.count != old.count else { return }
        // Keep pointing at the same image, or at the one before it if that image was dropped.
        let removedUpToPosition = position >= 0
            ? old.prefix(position + 1).filter(isWithheld).count
            : 0
        history = kept
        setPosition(min(max(position - removedUpToPosition, kept.isEmpty ? -1 : 0), kept.count - 1))
    }

    /// Spotlight's next image from the latest batch; nil at its end, so a new batch is fetched.
    private func nextQueued() -> WallpaperItem? {
        guard let current, let index = queue.firstIndex(of: current) else { return nil }
        let nextIndex = index + 1
        return nextIndex < queue.count ? queue[nextIndex] : nil
    }

    private func show(_ item: WallpaperItem, record: Bool = true) async throws {
        let file = try localFile(for: item)
        if !FileManager.default.fileExists(atPath: file.path) {
            let (temp, response) = try await URLSession.noCookies.download(from: item.imageURL)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw WallpaperError.badResponse
            }
            try FileManager.default.moveItem(at: temp, to: file)
        }
        try apply(file)

        current = item
        if let data = try? JSONEncoder().encode(item) {
            defaults.set(data, forKey: Key.current)
        }
        markSeen(item.id)
        if item.source == .bing { markShown(BingSource.imageName(of: item)) }
        addToCatalog([item])
        if record { recordInHistory(item) }
        pruneImages(keeping: file)
    }

    /// Adds a newly shown image after the current position, dropping anything ahead of it.
    private func recordInHistory(_ item: WallpaperItem) {
        // The history is the active source's; Source may have changed while this image loaded.
        guard item.source == source else { return }
        if position >= 0, position < history.count, history[position] == item { return }
        if position < history.count - 1 { history.removeSubrange((position + 1)...) }
        history.append(item)
        if history.count > Self.historyLimit { history.removeFirst(history.count - Self.historyLimit) }
        setPosition(history.count - 1)
    }

    private func setPosition(_ newPosition: Int) {
        position = newPosition
        if let data = try? JSONEncoder().encode(history) {
            defaults.set(data, forKey: Key.history(source))
        }
        defaults.set(position, forKey: Key.position(source))
    }

    private func apply(_ file: URL) throws {
        let options: [NSWorkspace.DesktopImageOptionKey: Any] = [
            .imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
            .allowClipping: true,
        ]
        for screen in Self.screensBuiltInFirst() {
            // Setting the same image again makes macOS redraw it, which looks like a change
            // (for example when leaving a full-screen app), so skip screens that already show it.
            if NSWorkspace.shared.desktopImageURL(for: screen)?.standardizedFileURL == file.standardizedFileURL {
                continue
            }
            let start = Date()
            try NSWorkspace.shared.setDesktopImageURL(file, for: screen, options: options)
            // Timing per display, to tell app delays from macOS drawing delays (shown by `log stream`).
            NSLog("Desktop Postcard: set %@ (%.0f x %.0f pt) in %.0f ms",
                  screen.localizedName, screen.frame.width, screen.frame.height,
                  Date().timeIntervalSince(start) * 1000)
        }
    }

    /// The built-in display tends to update last, so give it the image first.
    private static func screensBuiltInFirst() -> [NSScreen] {
        NSScreen.screens.sorted { a, b in isBuiltIn(a) && !isBuiltIn(b) }
    }

    private static func isBuiltIn(_ screen: NSScreen) -> Bool {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        guard let number = screen.deviceDescription[key] as? NSNumber else { return false }
        return CGDisplayIsBuiltin(CGDirectDisplayID(number.uint32Value)) != 0
    }

    // MARK: - Storage

    private func imagesDirectory() throws -> URL {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let directory = base.appendingPathComponent("Desktop Postcard/Images", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func localFile(for item: WallpaperItem) throws -> URL {
        let safeID = item.id.map { $0.isLetter || $0.isNumber ? $0 : "_" }
        return try imagesDirectory().appendingPathComponent("\(item.source.rawValue)-\(String(safeID)).jpg")
    }

    /// Keeps the ten most recent downloads so the folder does not grow forever.
    private func pruneImages(keeping current: URL) {
        guard let directory = try? imagesDirectory(),
              let files = try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        let sorted = files.sorted {
            let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return a > b
        }
        for file in sorted.dropFirst(10) where file.lastPathComponent != current.lastPathComponent {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private var seenIDs: [String] {
        defaults.stringArray(forKey: Key.seen) ?? []
    }

    private func markSeen(_ id: String) {
        var seen = seenIDs.filter { $0 != id }
        seen.append(id)
        defaults.set(Array(seen.suffix(300)), forKey: Key.seen)
    }

    /// Bing photos already shown, by name, kept far longer than the history: a photo can reach
    /// another region more than a week after the first, and must not come back as new then.
    private var shownBingNames: Set<String> {
        Set(defaults.stringArray(forKey: Key.shownBingNames) ?? [])
    }

    private func markShown(_ name: String) {
        var names = (defaults.stringArray(forKey: Key.shownBingNames) ?? []).filter { $0 != name }
        names.append(name)
        // About two new photos a day, so this covers several years.
        defaults.set(Array(names.suffix(5000)), forKey: Key.shownBingNames)
    }

    private func isToday(_ date: Date?) -> Bool {
        guard let date else { return false }
        return Calendar.current.isDateInToday(date)
    }

    // MARK: - System events

    private func observeSystem() {
        let workspace = NSWorkspace.shared.notificationCenter

        // The system only sets the wallpaper for the visible Space, so set it again on each switch.
        // The notification can arrive before the switch (for example out of a full-screen app) has
        // finished, so check again once it has settled. Screens already showing the image are skipped.
        workspace.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in await self?.reapplyAfterSwitch() }
        }
        workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in await self?.refreshIfNewDay() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.reapply() }
        }

        timer = Timer.scheduledTimer(withTimeInterval: 30 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refreshIfNewDay() }
        }
    }
}
