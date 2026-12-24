import AppKit
import Observation
import ServiceManagement

/// Launch at Login: whether it's on, and what to say when macOS doesn't allow turning it on.
@MainActor @Observable
final class LoginItem {
    private(set) var isEnabled = SMAppService.mainApp.status == .enabled

    init() {
        // It can also be changed in System Settings, so look again each time a menu opens.
        NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func setEnabled(_ enabled: Bool) {
        let failure: Error?
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            failure = nil
        } catch {
            NSLog("Desktop Postcard: could not change launch at login: \(error)")
            failure = error
        }
        refresh()
        guard isEnabled != enabled else { return }
        let needsApproval = SMAppService.mainApp.status == .requiresApproval
        // After the menu has finished closing, so the message isn't shown from inside it.
        Task { explain(turningOn: enabled, needsApproval: needsApproval, failure: failure) }
    }

    private func refresh() {
        let enabled = SMAppService.mainApp.status == .enabled
        if isEnabled != enabled { isEnabled = enabled }
    }

    private func explain(turningOn: Bool, needsApproval: Bool, failure: Error?) {
        let alert = NSAlert()
        alert.messageText = turningOn ? "Launch at Login is still off" : "Launch at Login is still on"
        if needsApproval {
            alert.informativeText = """
                macOS needs your permission first. In Login Items, turn on Desktop Postcard.
                """
        } else {
            let detail = failure.map { " \($0.localizedDescription)" } ?? ""
            alert.informativeText = "macOS didn't accept the change.\(detail) You can also change it in Login Items."
        }
        alert.addButton(withTitle: "Open Login Items")
        alert.addButton(withTitle: "Not Now").keyEquivalent = "\u{1b}"  // Escape
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn {
            SMAppService.openSystemSettingsLoginItems()
        }
    }
}
