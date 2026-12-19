// Adds a Retina display of 1440 x 900 points (2880 x 1800 pixels)
// to the CI runner, makes it the only screen by mirroring the runner's own display onto it, and
// keeps it alive until the process is stopped.
//
// Build: swiftc -O -import-objc-header VirtualDisplay.h virtual-display.swift -o virtual-display
// Run:   ./virtual-display &   (prints "ready <displayID>" when the display is in use)
import AppKit
import CoreGraphics

let pointsWide = 1440, pointsHigh = 900

let descriptor = CGVirtualDisplayDescriptor()
descriptor.setDispatchQueue(DispatchQueue.main)
descriptor.name = "Screenshots"
descriptor.maxPixelsWide = UInt32(pointsWide * 2)
descriptor.maxPixelsHigh = UInt32(pointsHigh * 2)
descriptor.sizeInMillimeters = CGSize(width: 330, height: 206) // about a 15-inch 16:10 laptop panel
descriptor.vendorID = 0xD5C0
descriptor.productID = 0x0001
descriptor.serialNum = 0x0001

let display = CGVirtualDisplay(descriptor: descriptor)
let settings = CGVirtualDisplaySettings()
settings.hiDPI = 1
settings.modes = [
    CGVirtualDisplayMode(width: UInt(pointsWide), height: UInt(pointsHigh), refreshRate: 60),
    CGVirtualDisplayMode(width: UInt(pointsWide * 2), height: UInt(pointsHigh * 2), refreshRate: 60),
]
guard display.apply(settings) else {
    FileHandle.standardError.write("Could not apply the virtual display settings\n".data(using: .utf8)!)
    exit(1)
}
let virtualID = display.displayID

func activeDisplays() -> [CGDirectDisplayID] {
    var count: UInt32 = 0
    CGGetActiveDisplayList(0, nil, &count)
    var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
    CGGetActiveDisplayList(count, &ids, &count)
    return Array(ids.prefix(Int(count)))
}

// Give the window server a moment to add the display, then mirror every other display onto it so
// the virtual one is the main (and only visible) screen with the menu bar.
DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
    var config: CGDisplayConfigRef?
    CGBeginDisplayConfiguration(&config)
    for id in activeDisplays() where id != virtualID {
        CGConfigureDisplayMirrorOfDisplay(config, id, virtualID)
    }
    let result = CGCompleteDisplayConfiguration(config, .forSession)
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
        let main = CGMainDisplayID()
        print("mirror result \(result.rawValue); main display \(main), virtual \(virtualID); "
              + "main is \(CGDisplayPixelsWide(main)) x \(CGDisplayPixelsHigh(main)) px, "
              + "\(Int(CGDisplayBounds(main).width)) x \(Int(CGDisplayBounds(main).height)) pt")
        print(main == virtualID ? "ready \(virtualID)" : "not-main \(virtualID)")
        fflush(stdout)
    }
}

signal(SIGTERM) { _ in exit(0) }
RunLoop.main.run()
