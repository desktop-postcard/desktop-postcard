// Works the app's windows through macOS's accessibility, for check.sh.
// Usage: ax-press <process name> --text             prints the text in all of its windows, one per line
//        ax-press <process name> <button title>...  presses the first enabled button with one of these
//                                                   titles and prints its title; exits 1 if there is none
import AppKit
import ApplicationServices

let args = CommandLine.arguments
guard args.count >= 3,
      let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == args[1] })
else { exit(1) }
let printsText = args[2] == "--text"
let titles = Set(args.dropFirst(2))

func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var value: AnyObject?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}

func walk(_ element: AXUIElement, depth: Int) {
    guard depth < 40 else { return }
    let title = attribute(element, kAXTitleAttribute) as? String ?? ""
    if printsText {
        if !title.isEmpty { print(title) }
        if let value = attribute(element, kAXValueAttribute) as? String, !value.isEmpty { print(value) }
    } else if attribute(element, kAXRoleAttribute) as? String == kAXButtonRole, titles.contains(title),
              attribute(element, kAXEnabledAttribute) as? Bool == true,
              AXUIElementPerformAction(element, kAXPressAction as CFString) == .success {
        print(title)
        exit(0)
    }
    for child in attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
        walk(child, depth: depth + 1)
    }
}

for window in attribute(AXUIElementCreateApplication(app.processIdentifier), kAXWindowsAttribute) as? [AXUIElement] ?? [] {
    walk(window, depth: 0)
}
exit(printsText ? 0 : 1)
