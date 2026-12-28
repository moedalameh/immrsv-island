// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

// Draws Resources/AppIcon.icns. Run: swift scripts/make-icon.swift
import AppKit
let dir = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
for (size, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let px = size * scale
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let k = CGFloat(px) / 1024
    let plate = NSBezierPath(roundedRect: NSRect(x: 100 * k, y: 100 * k, width: 824 * k, height: 824 * k), xRadius: 186 * k, yRadius: 186 * k)
    NSGradient(colors: [NSColor(red: 0.30, green: 0.62, blue: 1, alpha: 1), NSColor(red: 0.42, green: 0.28, blue: 0.95, alpha: 1)])!.draw(in: plate, angle: -60)
    NSColor.black.setFill()
    NSBezierPath(roundedRect: NSRect(x: 212 * k, y: 424 * k, width: 600 * k, height: 176 * k), xRadius: 88 * k, yRadius: 88 * k).fill()
    for (i, c) in [NSColor(red: 0.35, green: 0.78, blue: 1, alpha: 1), NSColor(red: 0.72, green: 0.56, blue: 1, alpha: 1)].enumerated() {
        c.setFill()
        NSBezierPath(ovalIn: NSRect(x: (i == 0 ? 268 : 692) * k, y: 480 * k, width: 64 * k, height: 64 * k)).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent("icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"))
}
let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil"); p.arguments = ["-c", "icns", dir.path, "-o", "Resources/AppIcon.icns"]
try p.run(); p.waitUntilExit()
