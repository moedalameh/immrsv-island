// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import AppKit

enum Shell {
    /// Runs a tool off the main thread and returns its standard output. One that takes longer than `limit` seconds is stopped.
    static func run(_ path: String, _ args: [String], environment: [String: String]? = nil, folder: URL? = nil, limit: Double? = nil) async -> String {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let p = Process(), out = Pipe()
                p.executableURL = URL(fileURLWithPath: path)
                p.arguments = args
                if let environment { p.environment = environment }
                if let folder { p.currentDirectoryURL = folder }
                p.standardOutput = out
                p.standardError = FileHandle.nullDevice
                p.standardInput = FileHandle.nullDevice
                guard (try? p.run()) != nil else { return cont.resume(returning: "") }
                let stop = DispatchWorkItem { if p.isRunning { p.terminate() } }
                if let limit { DispatchQueue.global().asyncAfter(deadline: .now() + limit, execute: stop) }
                let data = out.fileHandleForReading.readDataToEndOfFile()
                stop.cancel()
                p.waitUntilExit()
                cont.resume(returning: String(decoding: data, as: UTF8.self))
            }
        }
    }
}

enum Format {
    /// Bytes per second as a short number and unit that never gets wider than four digits.
    static func speed(_ bytes: Double, bits: Bool) -> (value: String, unit: String) {
        let units = bits ? ["Kbps", "Mbps", "Gbps"] : ["KB/s", "MB/s", "GB/s"]
        var v = (bits ? bytes * 8 : bytes) / 1000
        var i = 0
        while v >= 999.5, i < units.count - 1 { v /= 1000; i += 1 }
        return (i == 0 || v >= 99.95 ? String(format: "%.0f", v) : String(format: "%.1f", v), units[i])
    }

    static func clock(_ seconds: Double) -> String {
        let s = Int(max(0, seconds).rounded(.down))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }

    static func until(_ date: Date) -> String {
        let m = max(1, Int(date.timeIntervalSinceNow / 60))
        return m < 60 ? "\(m)m" : m < 1440 ? "\(m / 60)h" : "\(m / 1440)d"
    }

    static func ago(_ date: Date) -> String {
        let s = Date().timeIntervalSince(date)
        if s < 60 { return "now" }
        if s < 3600 { return "\(Int(s / 60))m" }
        if s < 86400 { return "\(Int(s / 3600))h" }
        return "\(Int(s / 86400))d"
    }
}

extension NSImage {
    func thumbnail(_ side: CGFloat) -> NSImage {
        guard size.width > 0, size.height > 0 else { return self }
        let k = min(1, side / max(size.width, size.height))
        let t = NSSize(width: max(1, size.width * k), height: max(1, size.height * k))
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(t.width * 2), pixelsHigh: Int(t.height * 2),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return self }
        rep.size = t
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        draw(in: NSRect(origin: .zero, size: t))
        NSGraphicsContext.restoreGraphicsState()
        let out = NSImage(size: t)
        out.addRepresentation(rep)
        return out
    }

    /// Average colour, lifted so it stays readable on black.
    var accent: NSColor? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1, pixelsHigh: 1, bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        draw(in: NSRect(x: 0, y: 0, width: 1, height: 1))
        NSGraphicsContext.restoreGraphicsState()
        guard let c = rep.colorAt(x: 0, y: 0)?.usingColorSpace(.deviceRGB) else { return nil }
        return NSColor(hue: c.hueComponent, saturation: min(1, c.saturationComponent * 1.3), brightness: max(0.82, c.brightnessComponent), alpha: 1)
    }
}
