// Draws made-up landscape wallpapers (sky, sun, layered hills, like the app icon) with titles and
// credits, for test runs before real stand-in photos are chosen. Nothing here is a real photo.
//
// Usage: swift placeholders.swift <out folder>   (writes 1.jpg ... 4.jpg and items.json)
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

struct Scene {
    let title, caption, credit: String
    let sky: [NSColor]
    let sun: NSColor
    let sunAt: CGPoint
    let hills: [NSColor]
}

func rgb(_ hex: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

let scenes = [
    Scene(title: "Morning over the valley", caption: "Green hills at sunrise", credit: "Illustration: Desktop Postcard",
          sky: [rgb(0xF7C59F), rgb(0x8EC5FC)], sun: rgb(0xFFF1C1), sunAt: CGPoint(x: 0.72, y: 0.62),
          hills: [rgb(0x9CC9A0), rgb(0x6FAE7A), rgb(0x3F7F56), rgb(0x24543A)]),
    Scene(title: "Lavender evening", caption: "Rolling fields at dusk", credit: "Illustration: Desktop Postcard",
          sky: [rgb(0xFBD3E9), rgb(0x6A5ACD)], sun: rgb(0xFFD6A5), sunAt: CGPoint(x: 0.3, y: 0.42),
          hills: [rgb(0xB497D6), rgb(0x8A6FBF), rgb(0x5B4A8E), rgb(0x33295A)]),
    Scene(title: "Desert light", caption: "Dunes in the afternoon", credit: "Illustration: Desktop Postcard",
          sky: [rgb(0xFFE6B3), rgb(0x7FB8E6)], sun: rgb(0xFFFFFF), sunAt: CGPoint(x: 0.55, y: 0.78),
          hills: [rgb(0xF2C48D), rgb(0xE0A867), rgb(0xC9854A), rgb(0x9C5E33)]),
    Scene(title: "Blue hour by the coast", caption: "Headlands after sunset", credit: "Illustration: Desktop Postcard",
          sky: [rgb(0xFFB199), rgb(0x1E3C72)], sun: rgb(0xFFE3B0), sunAt: CGPoint(x: 0.8, y: 0.36),
          hills: [rgb(0x4B6C9A), rgb(0x35507A), rgb(0x22365A), rgb(0x121F38)]),
]

let width = 2880, height = 1800
var items: [[String: String]] = []
for (number, scene) in scenes.enumerated() {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let w = CGFloat(width), h = CGFloat(height)
    NSGradient(colors: scene.sky.reversed())!.draw(in: NSRect(x: 0, y: 0, width: w, height: h), angle: 90)
    scene.sun.withAlphaComponent(0.35).setFill()
    NSBezierPath(ovalIn: NSRect(x: scene.sunAt.x * w - 260, y: scene.sunAt.y * h - 260, width: 520, height: 520)).fill()
    scene.sun.setFill()
    NSBezierPath(ovalIn: NSRect(x: scene.sunAt.x * w - 170, y: scene.sunAt.y * h - 170, width: 340, height: 340)).fill()
    for (layer, color) in scene.hills.enumerated() {
        let base = h * (0.5 - CGFloat(layer) * 0.11)
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 0, y: 0))
        path.line(to: NSPoint(x: 0, y: base))
        let phase = CGFloat(layer) * 1.7 + CGFloat(number)
        var x: CGFloat = 0
        while x <= w {
            let y = base + sin(x / w * .pi * 2.2 + phase) * h * 0.06 + sin(x / w * .pi * 5.3 + phase * 2) * h * 0.02
            path.line(to: NSPoint(x: x, y: y))
            x += 12
        }
        path.line(to: NSPoint(x: w, y: 0))
        path.close()
        color.setFill()
        path.fill()
    }
    NSGraphicsContext.current = nil
    let file = "\(number + 1).jpg"
    try rep.representation(using: .jpeg, properties: [.compressionFactor: 0.9])!.write(to: out.appendingPathComponent(file))
    items.append(["id": "placeholder-\(number + 1)", "title": scene.title, "caption": scene.caption,
                  "copyright": scene.credit, "file": file])
}
let json = try JSONSerialization.data(withJSONObject: items, options: [.prettyPrinted])
try json.write(to: out.appendingPathComponent("items.json"))
print("Wrote \(items.count) placeholder wallpapers to \(out.path)")
