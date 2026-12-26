import AppKit

// Draw a compact camera at each native Finder icon resolution.
for size in [16, 32, 128, 256, 512] {
    for scale in 1...2 {
        let side = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.scaleBy(x: CGFloat(side) / 1024, y: CGFloat(side) / 1024)
        let square = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
                                  xRadius: 186, yRadius: 186)
        NSGradient(starting: .init(white: 0.29, alpha: 1), ending: .init(white: 0.07, alpha: 1))!
            .draw(in: square, angle: -90)
        NSColor(white: 0.92, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: 188, y: 286, width: 648, height: 446),
                     xRadius: 64, yRadius: 64).fill()
        NSBezierPath(roundedRect: NSRect(x: 257, y: 714, width: 118, height: 55),
                     xRadius: 14, yRadius: 14).fill()
        func lens(_ radius: CGFloat, _ color: NSColor) {
            color.setFill()
            NSBezierPath(ovalIn: NSRect(x: 534-radius, y: 508-radius, width: 2*radius, height: 2*radius)).fill()
        }
        lens(199, .black)
        lens(181, .systemOrange)
        lens(168, .darkGray)
        lens(150, .black)
        lens(110, NSColor(red: 0.07, green: 0.16, blue: 0.24, alpha: 1))
        NSColor(white: 1, alpha: 0.8).setFill()
        NSBezierPath(ovalIn: NSRect(x: 457, y: 522, width: 62, height: 62)).fill()
        NSGraphicsContext.current = nil
        let suffix = scale == 1 ? "" : "@2x"
        let path = "\(CommandLine.arguments[1])/icon_\(size)x\(size)\(suffix).png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }
}
