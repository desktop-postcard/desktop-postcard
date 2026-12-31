import SwiftUI

@main
struct DesktopPostcardApp: App {
    @State private var manager = WallpaperManager()
    @State private var updater = AppUpdater()
    @State private var loginItem = LoginItem()

    var body: some Scene {
        MenuBarExtra("Desktop Postcard", systemImage: "photo.on.rectangle.angled") {
            MenuContent(manager: manager, updater: updater, loginItem: loginItem)
        }
    }
}

struct MenuContent: View {
    let manager: WallpaperManager
    let updater: AppUpdater
    let loginItem: LoginItem

    var body: some View {
        if let item = manager.current {
            Text(item.title)
            if !item.caption.isEmpty && item.caption != item.title {
                Text(item.caption)
            }
            if !item.copyright.isEmpty {
                Text(item.copyright)
            }
            if let url = item.learnMoreURL {
                Button("Learn More") { NSWorkspace.shared.open(url) }
            }
        } else {
            Text(manager.isLoading ? "Loading…" : "No image yet")
        }

        Divider()

        Button("Today's Image") { Task { await manager.showToday() } }
            .keyboardShortcut("t")
            .disabled(manager.isLoading || manager.isShowingToday)
        Button("Choose Image…") { PhotoPickerWindow.shared.show(manager: manager) }
            .keyboardShortcut("o")

        // Decides only which source the daily update picks from; Choose Image shows both.
        Picker("Source", selection: Binding(
            get: { manager.source },
            set: { manager.setSource($0) }
        )) {
            ForEach(SourceKind.allCases) { source in
                Text(source.displayName).tag(source)
            }
        }

        // Errors come from loading an image (the controls above or the daily check), so they
        // sit under the controls; the image info above still describes the wallpaper shown.
        if let error = manager.lastError {
            Divider()
            // One button, because plain text in a menu is drawn dimmed and is hard to read. For the
            // same reason it isn't disabled while loading; refresh() does nothing then.
            Button("\(error) Try Again") { Task { await manager.refresh() } }
        }

        Divider()

        Toggle("Launch at Login", isOn: Binding(
            get: { loginItem.isEnabled },
            set: { loginItem.setEnabled($0) }
        ))

        Divider()

        Button("About") { showAbout() }
        if updater.isEnabled {
            Button(updater.updateAvailable ? "Update Available…" : "Check for Updates…") {
                updater.checkForUpdates()
            }
            .disabled(!updater.canCheckForUpdates && !AppUpdater.isOutsideApplications)
        }

        Divider()

        Button("Quit") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}

/// The system About window, like Cutout's: icon, "Desktop Postcard" and "Version x.y.z",
/// then links to the guide and the privacy policy, and no copyright line.
@MainActor
private func showAbout() {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    // The build number, shown the Mac way as "Version 1.0.0 (2)", tells test builds apart.
    let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
    NSApplication.shared.activate()
    NSApplication.shared.orderFrontStandardAboutPanel(options: [
        .credits: aboutLinks(),
        .applicationName: "Desktop Postcard",
        .applicationVersion: version,
        .version: build,
        NSApplication.AboutPanelOptionKey(rawValue: "Copyright"): "",
    ])
}

/// "User Guide" and "Privacy Policy", centered on lines of their own; the About window opens them in the browser.
private func aboutLinks() -> NSAttributedString {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    paragraph.paragraphSpacing = 4
    let links = [("User Guide", "https://desktoppostcard.com/guide/"),
                 ("Privacy Policy", "https://desktoppostcard.com/privacy/")]
    let text = NSMutableAttributedString()
    for (title, address) in links {
        if text.length > 0 { text.append(NSAttributedString(string: "\n")) }
        text.append(NSAttributedString(string: title, attributes: [.link: address]))
    }
    text.addAttributes([.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize), .paragraphStyle: paragraph],
                       range: NSRange(location: 0, length: text.length))
    return text
}
