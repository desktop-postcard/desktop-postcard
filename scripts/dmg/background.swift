// Draws the disk image's window background, in the same style as Cutout's: white (Finder draws the
// icon names black on any background picture, so a dark panel can't work), the heading
// "Drag Desktop Postcard to Applications" and a thin arrow between the two icons. Finder draws the
// icons and their names on top, at the positions in settings.py (centers, in points), so keep the
// numbers below in step with those.
//
// Runs on the Mac build machine (scripts/make-dmg.sh), so the heading is set in the Mac's own font.
//   swift scripts/dmg/background.swift <output folder>
// Writes background.png (1x) and background@2x.png there.
import AppKit

let width = 520.0, height = 320.0  // the window's content size in points (= the 1x image); 20 more
                                    // than the content needs, for Finder's bottom bar
let headingY = 56.0                 // heading center, from the top
let iconY = 141.0                   // icon centers, from the top (settings.py icon_locations)
let arrowX = 260.0                  // between the icons at x 149 and 371 (settings.py icon_locations)
let heading = "Drag Desktop Postcard to Applications"

func draw(scale: Double, to url: URL) throws {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    else { throw NSError(domain: "background", code: 1) }
    rep.size = NSSize(width: width, height: height)  // 1 point = scale pixels (sets the PNG's DPI)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    // Draw in top-left coordinates, like the positions in settings.py.
    let flip = NSAffineTransform()
    flip.translateX(by: 0, yBy: height)
    flip.scaleX(by: 1, yBy: -1)
    flip.concat()

    NSColor.white.setFill()
    NSRect(x: 0, y: 0, width: width, height: height).fill()

    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 17, weight: .semibold),
        .foregroundColor: NSColor(srgbRed: 0x1d / 255, green: 0x1d / 255, blue: 0x1f / 255, alpha: 1),
        .kern: -0.17,
        .paragraphStyle: paragraph,
    ]
    let text = NSAttributedString(string: heading, attributes: attributes)
    let textHeight = text.size().height
    NSGraphicsContext.current?.saveGraphicsState()
    // Text draws upright only in an unflipped context, so undo the flip around the heading.
    let unflip = NSAffineTransform()
    unflip.translateX(by: 0, yBy: height)
    unflip.scaleX(by: 1, yBy: -1)
    unflip.concat()
    text.draw(in: NSRect(x: 0, y: height - headingY - textHeight / 2, width: width, height: textHeight))
    NSGraphicsContext.current?.restoreGraphicsState()

    // A thin arrow, 64 × 20 points, centered between the icons.
    let arrow = NSBezierPath()
    let left = arrowX - 32, top = iconY - 10
    arrow.move(to: NSPoint(x: left + 2, y: top + 10))
    arrow.line(to: NSPoint(x: left + 60, y: top + 10))
    arrow.move(to: NSPoint(x: left + 52, y: top + 3))
    arrow.line(to: NSPoint(x: left + 60, y: top + 10))
    arrow.line(to: NSPoint(x: left + 52, y: top + 17))
    arrow.lineWidth = 2
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    NSColor(srgbRed: 0xb7 / 255, green: 0xbc / 255, blue: 0xc5 / 255, alpha: 1).setStroke()
    arrow.stroke()

    NSGraphicsContext.restoreGraphicsState()

    guard let png = rep.representation(using: .png, properties: [:])
    else { throw NSError(domain: "background", code: 2) }
    try png.write(to: url)
}

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write("usage: swift background.swift <output folder>\n".data(using: .utf8)!)
    exit(2)
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try draw(scale: 1, to: folder.appendingPathComponent("background.png"))
try draw(scale: 2, to: folder.appendingPathComponent("background@2x.png"))
