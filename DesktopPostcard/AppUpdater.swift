// The updater is built only when project.yml includes the Sparkle package; without it this file
// compiles an empty stand-in.
#if canImport(Sparkle)
import AppKit
import Observation
import Sparkle

/// Automatic updates for the direct download, using Sparkle.
///
/// Debug builds never start it.
/// Once a day Sparkle reads the appcast; it sends only the IP address the request
/// comes from and the user agent "Desktop Postcard" (no system profile, no ID).
@MainActor @Observable
final class AppUpdater {
    /// macOS runs a quarantined app that was opened where it was downloaded from
    /// a random read-only folder, and it can't update itself from there.
    static let isTranslocated = Bundle.main.bundlePath.contains("/AppTranslocation/")

    /// Running from somewhere other than /Applications or ~/Applications, such as
    /// Downloads. Updates would land wherever the app is, so ask to move it first.
    static var isOutsideApplications: Bool {
        if isTranslocated { return true }
        let folder = Bundle.main.bundleURL.deletingLastPathComponent().standardizedFileURL.path
        // The sandbox points the home folder at the app's container; ask for the real one.
        let home = getpwuid(getuid()).flatMap { String(validatingCString: $0.pointee.pw_dir) } ?? ""
        return !(folder.hasPrefix("/Applications") || folder.hasPrefix(home + "/Applications"))
    }

    /// The updater is running (direct download, release build, signing key set).
    private(set) var isEnabled = false
    private(set) var canCheckForUpdates = false
    /// A background check found an update and is waiting for the user to look.
    fileprivate(set) var updateAvailable = false

    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    @ObservationIgnored private let driverDelegate = UserDriverDelegate()
    @ObservationIgnored private var canCheckObservation: NSKeyValueObservation?

    init() {
        #if !DEBUG
        let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? ""
        guard !key.isEmpty else {
            NSLog("Desktop Postcard: no update signing key in this build, updates are off")
            return
        }
        driverDelegate.owner = self
        let controller = SPUStandardUpdaterController(
            startingUpdater: false, updaterDelegate: nil, userDriverDelegate: driverDelegate)
        let updater = controller.updater
        updater.userAgentString = "Desktop Postcard"
        updater.sendsSystemProfile = false
        canCheckObservation = updater.observe(\.canCheckForUpdates, options: [.initial, .new]) {
            [weak self] _, change in
            // The value comes with the change, so the closure never reads the main-actor updater.
            let canCheck = change.newValue ?? false
            Task { @MainActor in self?.canCheckForUpdates = canCheck }
        }
        controller.startUpdater()
        self.controller = controller
        isEnabled = true
        #endif
    }

    func checkForUpdates() {
        if Self.isOutsideApplications {
            Self.explainMoveToApplications()
            return
        }
        NSApp.activate()
        controller?.checkForUpdates(nil)
    }

    /// The app can't move itself: the sandbox doesn't allow writing to Applications.
    static func explainMoveToApplications() {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Move Desktop Postcard to Applications"
        alert.informativeText = """
            Desktop Postcard can only update itself when it's in your Applications folder. \
            Quit it, drag Desktop Postcard into Applications in the Finder, and open it from \
            there. If a copy stays where it was, such as in Downloads, you can delete it.
            """
        alert.addButton(withTitle: "Quit Desktop Postcard")
        alert.addButton(withTitle: "Later")
        if alert.runModal() == .alertFirstButtonReturn {
            NSApp.terminate(nil)
        }
    }
}

/// Sparkle's "gentle reminders" for menu bar apps: an update found in the
/// background doesn't pop up a window over whatever the user is doing (except
/// right at launch); the menu shows "Update Available…" instead. Sparkle calls it on the main
/// thread, so it lives on the main actor like `AppUpdater`.
@MainActor
private final class UserDriverDelegate: NSObject, @preconcurrency SPUStandardUserDriverDelegate {
    weak var owner: AppUpdater?

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        immediateFocus
    }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        if handleShowingUpdate {
            // Show the update window in the Dock and app switcher while it's open.
            NSApp.setActivationPolicy(.regular)
            NSApp.activate()
        } else {
            owner?.updateAvailable = true
        }
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        owner?.updateAvailable = false
    }

    func standardUserDriverWillFinishUpdateSession() {
        owner?.updateAvailable = false
        NSApp.setActivationPolicy(.accessory)
    }
}
#else
import AppKit
import Observation

/// Without Sparkle there's no updater: the menu leaves out Check for Updates.
@MainActor @Observable
final class AppUpdater {
    static let isOutsideApplications = false
    let isEnabled = false
    let canCheckForUpdates = false
    let updateAvailable = false
    func checkForUpdates() {}
}
#endif
