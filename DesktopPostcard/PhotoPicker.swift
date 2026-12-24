import Accessibility
import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// The Choose Image window: a grid of recent Spotlight and Bing photos. Clicking one sets it as
/// the wallpaper.
///
/// It's a normal window rather than a menu bar panel, so it stays open while you look around.
/// The app runs without a Dock icon; while this window is open it gets one, and a place in the
/// app switcher, so the window can be found again behind other windows. Closing it removes them,
/// and lets go of the window and its previews so they don't stay in memory; opening it again
/// builds it afresh, which also retries any preview that failed to load.
@MainActor
final class PhotoPickerWindow: NSObject, NSWindowDelegate {
    static let shared = PhotoPickerWindow()

    private var window: NSWindow?
    private static let defaultSize = NSSize(width: 820, height: 600)

    func show(manager: WallpaperManager) {
        if window == nil {
            let window = PickerNSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 820, height: 600),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered, defer: false)
            window.title = "Choose Image"
            // The window keeps its own size. Otherwise SwiftUI shrinks it to fit the small
            // "Looking for photos" view shown while the list loads, and it opens tiny.
            let host = NSHostingController(rootView: PhotoPickerView(manager: manager))
            host.sizingOptions = []
            window.contentViewController = host
            let minimum = NSSize(width: 480, height: 360)
            window.contentMinSize = minimum
            window.setContentSize(Self.defaultSize)
            window.isReleasedWhenClosed = false
            window.delegate = self
            // A new name, so the tiny size an earlier test build saved is not brought back.
            let name = "ChooseImageWindow"
            let restored = window.setFrameUsingName(name)
            let content = window.contentRect(forFrameRect: window.frame).size
            if !restored || content.width < minimum.width || content.height < minimum.height {
                window.setContentSize(Self.defaultSize)
                window.center()
            }
            window.setFrameAutosaveName(name)
            self.window = window
        }
        DockPresence.windowOpened(.chooseImage)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
        Task {
            await manager.loadRecentPhotos()
            await Thumbnails.shared.prune(keeping: manager.recentPhotos)
        }
    }

    func windowWillClose(_ notification: Notification) {
        DockPresence.windowClosed(.chooseImage)
        // Opening Choose Image again builds a new window. The closing one drops its content once
        // it has finished closing.
        let closing = window
        window = nil
        Task { @MainActor in
            closing?.contentViewController = nil
            await Thumbnails.shared.emptyMemory()
        }
    }
}

/// The picker's window. Closes with Command-W on its own, since a menu bar app may have no File
/// menu with a Close item while the window is open.
private final class PickerNSWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // Caps Lock doesn't count, so Command-W works with it on.
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock) == .command,
           event.charactersIgnoringModifiers == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

struct PhotoPickerView: View {
    let manager: WallpaperManager
    @State private var choosing: WallpaperItem?

    /// The grid takes keyboard focus as a whole: one Tab reaches it, the arrow keys move between
    /// photos (`cursor` is the one they're on), and Return or Space chooses it.
    @FocusState private var gridFocused: Bool
    @State private var cursor: String?
    /// The outline is for the keyboard and VoiceOver: hidden after a click, even though the grid has focus then.
    @State private var showsOutline = false
    @State private var gridWidth: CGFloat = 0
    /// Takes VoiceOver along when the arrow keys move, so it reads the photo.
    @AccessibilityFocusState private var voiceOverPhoto: String?

    private static let minimumTile: CGFloat = 220
    private static let spacing: CGFloat = 16
    // Top-aligned, so a title that wraps to two lines doesn't push the other photos in its row down.
    private let columns = [
        GridItem(
            .adaptive(minimum: PhotoPickerView.minimumTile, maximum: 320),
            spacing: PhotoPickerView.spacing, alignment: .top)
    ]

    var body: some View {
        let photos = manager.recentPhotos
        Group {
            if photos.isEmpty {
                if manager.isLoadingPhotos {
                    ProgressView("Looking for photos")
                } else {
                    Text("No photos yet. Check your internet connection and open Choose Image again.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding()
                }
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 20) {
                            ForEach(photos, id: \.pickerKey) { item in
                                PhotoCell(
                                    item: item,
                                    isCurrent: isCurrent(item),
                                    isChoosing: choosing.map { PhotoCatalog.isSamePhoto($0, item) } ?? false,
                                    isFocused: showsOutline && gridFocused && cursor == item.pickerKey,
                                    manager: manager
                                ) {
                                    showsOutline = voiceOverPhoto == item.pickerKey  // VoiceOver presses it too
                                    // Not for a click that is ignored because another photo is loading.
                                    if !manager.isLoading { cursor = item.pickerKey }
                                    choose(item)
                                }
                                .accessibilityFocused($voiceOverPhoto, equals: item.pickerKey)
                            }
                        }
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { gridWidth = $0 }
                        .focusable()
                        .focusEffectDisabled()  // the photo the arrow keys are on has an outline instead
                        .focused($gridFocused)
                        .onChange(of: gridFocused) { _, focused in
                            guard focused else { return }
                            // Tab brought the focus here, not a click or the window opening.
                            showsOutline = NSApp.currentEvent?.type == .keyDown
                            if !photos.contains(where: { $0.pickerKey == cursor }) {
                                resetCursor(in: photos, scroll: scroll)
                            }
                            if showsOutline { bringVoiceOverToCursor() }
                        }
                        .onChange(of: voiceOverPhoto) { _, key in
                            // VoiceOver's own keys move the outline along, so Return and Space
                            // choose the photo it just read.
                            guard let key else { return }
                            cursor = key
                            showsOutline = true
                        }
                        .onMoveCommand { direction in
                            move(direction, in: photos, scroll: scroll)
                        }
                        .onKeyPress(keys: [.return, .space], phases: .down) { _ in
                            guard let item = photos.first(where: { $0.pickerKey == cursor }) else { return .ignored }
                            // Never choose a photo that isn't outlined: show which one it would be first.
                            guard showsOutline else {
                                showsOutline = true
                                scroll.scrollTo(item.pickerKey)
                                bringVoiceOverToCursor()
                                return .handled
                            }
                            choose(item)
                            return .handled
                        }
                        .padding(20)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom) {
            if let error = manager.lastError, choosing == nil {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .accessibilityHidden(true)
                    Text(error)
                        .fontWeight(.semibold)
                }
                .padding(10)
                .frame(maxWidth: .infinity)
                .background(.bar)
                .overlay(alignment: .top) { Divider() }
            }
        }
    }

    private func isCurrent(_ item: WallpaperItem) -> Bool {
        manager.current.map { PhotoCatalog.isSamePhoto($0, item) } ?? false
    }

    /// Sets the photo as the wallpaper and has VoiceOver say how it went, since the window only shows it.
    private func choose(_ item: WallpaperItem) {
        guard choosing == nil else { return announce("Still loading") }
        choosing = item
        Task {
            let started = await manager.choose(item)
            choosing = nil
            if !started {
                announce("Still loading")
            } else {
                announce(manager.lastError ?? "Wallpaper changed to \(item.title)")
            }
        }
    }

    private func announce(_ message: String) {
        var text = AttributedString(message)
        text.accessibilitySpeechAnnouncementPriority = .high  // not cut off by other speech
        AccessibilityNotification.Announcement(text).post()
    }

    /// Puts the outline on the current photo, or on the first one if that isn't in the list.
    private func resetCursor(in photos: [WallpaperItem], scroll: ScrollViewProxy) {
        cursor = (photos.first(where: { isCurrent($0) }) ?? photos.first)?.pickerKey
        if let cursor { scroll.scrollTo(cursor) }
    }

    private func move(_ direction: MoveCommandDirection, in photos: [WallpaperItem], scroll: ScrollViewProxy) {
        showsOutline = true
        guard let index = photos.firstIndex(where: { $0.pickerKey == cursor }) else {
            resetCursor(in: photos, scroll: scroll)
            bringVoiceOverToCursor()
            return
        }
        let step: PhotoCatalog.Direction
        switch direction {
        case .left: step = .left
        case .right: step = .right
        case .up: step = .up
        case .down: step = .down
        @unknown default: return
        }
        let columnCount = PhotoCatalog.columnCount(
            width: gridWidth, minimumTile: Self.minimumTile, spacing: Self.spacing)
        let key = photos[PhotoCatalog.move(step, from: index, count: photos.count, columns: columnCount)].pickerKey
        cursor = key
        scroll.scrollTo(key)
        bringVoiceOverToCursor()
    }

    /// Has VoiceOver, if it's on, read the photo with the outline. A moment later, because the grid
    /// only makes a photo's tile once it has scrolled into view.
    private func bringVoiceOverToCursor() {
        guard NSWorkspace.shared.isVoiceOverEnabled, let key = cursor else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(100))
            if cursor == key { voiceOverPhoto = key }
        }
    }
}

private struct PhotoCell: View {
    let item: WallpaperItem
    let isCurrent: Bool
    let isChoosing: Bool
    /// The arrow keys are on this photo.
    let isFocused: Bool
    let manager: WallpaperManager
    let action: () -> Void
    @State private var thumbnail: NSImage?
    /// The preview couldn't be loaded (offline, or the service no longer has it).
    @State private var failed = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    Rectangle()
                        .fill(.quaternary)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .overlay {
                            if let thumbnail {
                                Image(nsImage: thumbnail).resizable().scaledToFill()
                            } else if failed {
                                VStack(spacing: 4) {
                                    Image(systemName: "photo").font(.title2)
                                    Text("No preview").font(.caption)
                                }
                                .foregroundStyle(.secondary)
                            } else {
                                ProgressView().controlSize(.small)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        // Only the picture dims while loading, so the text stays readable. The
                        // photos are not disabled: that would take the keyboard and VoiceOver
                        // away from them.
                        .opacity(manager.isLoading ? 0.6 : 1)
                        .overlay {
                            RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(isCurrent ? Color.accentColor : .clear, lineWidth: 3)
                        }
                    if isCurrent {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title2)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, Color.accentColor)
                            .padding(8)
                    }
                    if isChoosing {
                        ProgressView()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                Text(item.title)
                    .font(.headline)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(isCurrent ? "Current wallpaper · \(PhotoCatalog.sourceLabel(for: item))" : PhotoCatalog.sourceLabel(for: item))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)  // the grid has the focus; see PhotoPickerView
        .overlay {
            // Around the whole tile and in the text color, unlike the accent border of the current photo.
            if isFocused {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(.primary, lineWidth: 3)
                    .padding(-7)
                    .accessibilityHidden(true)
            }
        }
        .help(item.caption.isEmpty ? item.title : item.caption)
        .accessibilityLabel("\(item.title), \(PhotoCatalog.sourceLabel(for: item))" + (isCurrent ? ", current wallpaper" : ""))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .task(id: item.pickerKey) {
            thumbnail = await Thumbnails.shared.image(for: item, localFile: manager.downloadedFile(for: item))
            failed = thumbnail == nil && !Task.isCancelled
        }
    }
}

extension WallpaperItem {
    fileprivate var pickerKey: String { PhotoCatalog.key(for: self) }
}

/// Small copies of the photos for the picker, kept on disk so each is fetched only once. Bing
/// sends a 640 x 360 image. Spotlight only has the 4K one (about 2 MB), so it's downloaded once,
/// shrunk and thrown away, unless the app already has it from showing it.
actor Thumbnails {
    static let shared = Thumbnails()

    /// Width of the saved copy, in pixels: sharp at the grid's size on a Retina display.
    private let width = 640
    /// At most this many downloads at once, so the 4K Spotlight files don't all arrive together.
    private let maxDownloads = 3
    private var downloads = 0
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var cache: [String: NSImage] = [:]

    func image(for item: WallpaperItem, localFile: URL?) async -> NSImage? {
        let key = PhotoCatalog.key(for: item)
        if let image = cache[key] { return image }
        guard let file = try? thumbnailFile(for: key) else { return nil }
        if !FileManager.default.fileExists(atPath: file.path) {
            if let localFile {
                makeThumbnail(from: localFile, to: file)
            } else {
                await download(item, to: file)
            }
        }
        guard let image = NSImage(contentsOf: file) else { return nil }
        cache[key] = image
        return image
    }

    private func download(_ item: WallpaperItem, to file: URL) async {
        await startDownload()
        defer { finishDownload() }
        let url = PhotoCatalog.thumbnailURL(for: item) ?? item.imageURL
        guard let result = try? await URLSession.noCookies.download(from: url) else { return }
        let temp = result.0
        defer { try? FileManager.default.removeItem(at: temp) }
        guard let http = result.1 as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return }
        makeThumbnail(from: temp, to: file)
    }

    private func startDownload() async {
        if downloads < maxDownloads {
            downloads += 1
            return
        }
        await withCheckedContinuation { waiting.append($0) }
    }

    private func finishDownload() {
        if waiting.isEmpty {
            downloads -= 1
        } else {
            waiting.removeFirst().resume()
        }
    }

    private func makeThumbnail(from source: URL, to file: URL) {
        guard let imageSource = CGImageSourceCreateWithURL(source as CFURL, nil) else { return }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: width,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, options as CFDictionary),
              let destination = CGImageDestinationCreateWithURL(
                file as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        CGImageDestinationFinalize(destination)
    }

    private func thumbnailFile(for key: String) throws -> URL {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let directory = base.appendingPathComponent("Desktop Postcard/Thumbnails", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let safe = key.map { $0.isLetter || $0.isNumber ? $0 : "_" }
        // "-640" marks the current preview size, so 400 px previews saved by earlier builds no
        // longer match a photo and are pruned instead of being shown soft.
        return directory.appendingPathComponent("\(String(safe))-640.jpg")
    }

    /// Forgets the previews held in memory once the window closes; the copies on disk stay.
    func emptyMemory() {
        cache.removeAll()
    }

    /// Deletes saved copies of photos no longer in the list.
    func prune(keeping items: [WallpaperItem]) {
        guard let any = try? thumbnailFile(for: "x") else { return }
        let directory = any.deletingLastPathComponent()
        let keep = Set(items.compactMap { try? thumbnailFile(for: PhotoCatalog.key(for: $0)).lastPathComponent })
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files where !keep.contains(file.lastPathComponent) {
            try? FileManager.default.removeItem(at: file)
        }
    }
}
