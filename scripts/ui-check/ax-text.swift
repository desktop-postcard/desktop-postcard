// Prints every piece of text macOS's accessibility reports inside one window of an app, one per
// line. AppleScript's "entire contents" doesn't reach inside SwiftUI grids; this walks the tree.
// Usage: ax-text <process name> <window title>
//        ax-text <process name> --all      the text in all of its windows (About has no title)
//        ax-text <process name> --policy   prints "Foreground" (Dock icon) or "UIElement" (menu bar only)
//        ax-text <process name> --click <text>   clicks that text in one of its windows with the mouse
//        ax-text --pages                   the addresses of the web pages open in any app's windows
import AppKit
import ApplicationServices

func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var value: AnyObject?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}

func windows(of app: NSRunningApplication) -> [AXUIElement] {
    attribute(AXUIElementCreateApplication(app.processIdentifier), kAXWindowsAttribute) as? [AXUIElement] ?? []
}

let args = CommandLine.arguments

if args.count == 2, args[1] == "--pages" {
    // Browsers report the address as the window's document, or on the web page inside it.
    func pages(_ element: AXUIElement, depth: Int) {
        if let address = attribute(element, kAXDocumentAttribute) as? String { print(address) }
        if attribute(element, kAXRoleAttribute) as? String == "AXWebArea" {
            if let address = attribute(element, kAXURLAttribute) as? URL { print(address.absoluteString) }
            return
        }
        guard depth < 12 else { return }
        for child in attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] { pages(child, depth: depth + 1) }
    }
    for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
        for window in windows(of: app) { pages(window, depth: 0) }
    }
    exit(0)
}

guard args.count == 3 || (args.count == 4 && args[2] == "--click"),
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

if args[2] == "--click" {
    /// Where the text is on screen: its own characters inside a longer text, or the whole element.
    func frame(of text: String, in element: AXUIElement, depth: Int) -> CGRect? {
        for name in [kAXValueAttribute, kAXTitleAttribute, kAXDescriptionAttribute] {
            guard let whole = attribute(element, name) as? String else { continue }
            let found = (whole as NSString).range(of: text)
            guard found.location != NSNotFound else { continue }
            var rect = CGRect.zero
            var range = CFRange(location: found.location, length: found.length)
            var bounds: AnyObject?
            if let value = AXValueCreate(.cfRange, &range),
               AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString,
                                                          value, &bounds) == .success,
               let bounds, AXValueGetValue(bounds as! AXValue, .cgRect, &rect), !rect.isEmpty { return rect }
            var origin = CGPoint.zero, size = CGSize.zero
            if whole == text, let position = attribute(element, kAXPositionAttribute),
               let extent = attribute(element, kAXSizeAttribute),
               AXValueGetValue(position as! AXValue, .cgPoint, &origin),
               AXValueGetValue(extent as! AXValue, .cgSize, &size) { return CGRect(origin: origin, size: size) }
        }
        guard depth < 40 else { return nil }
        for child in attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
            if let rect = frame(of: text, in: child, depth: depth + 1) { return rect }
        }
        return nil
    }
    guard let rect = windows(of: app).lazy.compactMap({ frame(of: args[3], in: $0, depth: 0) }).first else {
        print("not found: \(args[3])")
        exit(1)
    }
    let point = CGPoint(x: rect.midX, y: rect.midY)
    print("clicking \(args[3]) at \(Int(point.x)), \(Int(point.y))")
    for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
        CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?
            .post(tap: .cghidEventTap)
        usleep(150_000)
    }
    exit(0)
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

for window in windows(of: app)
where args[2] == "--all" || attribute(window, kAXTitleAttribute) as? String == args[2] {
    walk(window, depth: 0)
}
