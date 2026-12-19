import ServiceManagement
import SwiftUI

@main
struct DesktopPostcardApp: App {
    @State private var manager = WallpaperManager()
    @State private var updater = AppUpdater()

    var body: some Scene {
        MenuBarExtra("Desktop Postcard", systemImage: "photo.on.rectangle.angled") {
            MenuContent(manager: manager, updater: updater)
        }
    }
}

struct MenuContent: View {
    let manager: WallpaperManager
    let updater: AppUpdater
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        if let item = manager.current {
            Text(item.title)
            if !item.caption.isEmpty && item.caption != item.title {
                Text(item.caption)
            }
            if !item.copyright.isEmpty {
                Text(item.copyright)
            }
            if let url = item.infoURL {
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
            Text(error)
            Button("Try Again") { Task { await manager.refresh() } }
                .disabled(manager.isLoading)
        }

        Divider()

        Toggle("Launch at Login", isOn: Binding(
            get: { launchAtLogin },
            set: { enabled in
                do {
                    if enabled {
                        try SMAppService.mainApp.register()
                    } else {
                        try SMAppService.mainApp.unregister()
                    }
                } catch {
                    NSLog("Desktop Postcard: could not change launch at login: \(error)")
                }
                launchAtLogin = SMAppService.mainApp.status == .enabled
            }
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
/// with no build number in parentheses and no copyright line.
@MainActor
private func showAbout() {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    // The build number, shown the Mac way as "Version 1.0.0 (2)", tells test builds apart.
    let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
    NSApplication.shared.activate()
    NSApplication.shared.orderFrontStandardAboutPanel(options: [
        .applicationName: "Desktop Postcard",
        .applicationVersion: version,
        .version: build,
        NSApplication.AboutPanelOptionKey(rawValue: "Copyright"): "",
    ])
}
