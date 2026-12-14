import AppKit
for size in [16, 32, 128, 256, 512] {
    for density in [1, 2] {
        let pixels = size * density
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let factor = CGFloat(pixels) / 40
        NSGraphicsContext.current!.cgContext.scaleBy(x: factor, y: factor)
        let base = NSBezierPath(roundedRect: NSRect(x: 2, y: 2, width: 36, height: 36), xRadius: 9, yRadius: 9)
        NSGradient(starting: NSColor(white: 0.23, alpha: 1), ending: NSColor(white: 0.07, alpha: 1))!.draw(in: base, angle: -90)
        let pad = NSBezierPath(roundedRect: NSRect(x: 7, y: 10, width: 26, height: 20), xRadius: 4, yRadius: 4)
        NSColor.white.setStroke()
        pad.lineWidth = 1.75
        pad.stroke()
        for (x, color) in [(10.5, NSColor.systemOrange), (26.5, NSColor.systemBlue)] {
            color.setFill()
            NSBezierPath(roundedRect: NSRect(x: x, y: 14, width: 3, height: 12), xRadius: 1.5, yRadius: 1.5).fill()
        }
        let name = "icon_\(size)x\(size)" + (density == 2 ? "@2x" : "") + ".png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent(name))
    }
}
