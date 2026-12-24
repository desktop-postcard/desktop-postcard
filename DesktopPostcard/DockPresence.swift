import AppKit

/// The app runs without a Dock icon, but has one, and a place in the app switcher, while one of
/// its windows is open. Several can be open at once, so the icon goes away only with the last one.
@MainActor
enum DockPresence {
    enum Window { case chooseImage, update }

    private static var open: Set<Window> = []

    static func windowOpened(_ window: Window) {
        open.insert(window)
        NSApp.setActivationPolicy(.regular)
    }

    static func windowClosed(_ window: Window) {
        open.remove(window)
        if open.isEmpty { NSApp.setActivationPolicy(.accessory) }
    }
}
