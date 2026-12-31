// Prints every piece of text macOS's accessibility reports inside one window of an app, one per
// line. AppleScript's "entire contents" doesn't reach inside SwiftUI grids; this walks the tree.
// Usage: ax-text <process name> <window title>
//        ax-text <process name> --all      the text in all of its windows (About has no title)
//        ax-text <process name> --policy   prints "Foreground" (Dock icon) or "UIElement" (menu bar only)
import AppKit
import ApplicationServices

let args = CommandLine.arguments
guard args.count == 3,
      let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == args[1] })
else { exit(1) }

if args[2] == "--policy" {
    switch app.activationPolicy {
    case .regular: print("Foreground")
    case .accessory: print("UIElement")
    default: print("Background")
    }
    exit(0)
}

func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var value: AnyObject?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}

var seen = 0
func walk(_ element: AXUIElement, depth: Int) {
    seen += 1
    guard depth < 40, seen < 20_000 else { return }
    for name in [kAXValueAttribute, kAXTitleAttribute, kAXDescriptionAttribute, "AXLabel"] {
        if let text = attribute(element, name) as? String, !text.isEmpty { print(text) }
    }
    for child in attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
        walk(child, depth: depth + 1)
    }
}

let root = AXUIElementCreateApplication(app.processIdentifier)
for window in attribute(root, kAXWindowsAttribute) as? [AXUIElement] ?? []
where args[2] == "--all" || attribute(window, kAXTitleAttribute) as? String == args[2] {
    walk(window, depth: 0)
}
