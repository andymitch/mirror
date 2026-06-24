import AppKit

// Renders AppIcon.icns: a dark rounded-rect tile with a white
// rear-view-mirror glyph (matching the menu-bar icon) centered on it.

func drawIcon(px N: CGFloat) -> NSImage {
    let img = NSImage(size: NSSize(width: N, height: N), flipped: false) { _ in
        guard let ctx = NSGraphicsContext.current else { return false }

        // Rounded-rect tile (macOS-style padding).
        let margin = N * 0.085
        let tile = NSRect(x: margin, y: margin, width: N - margin * 2, height: N - margin * 2)
        let radius = tile.width * 0.225
        let tilePath = NSBezierPath(roundedRect: tile, xRadius: radius, yRadius: radius)

        let grad = NSGradient(colors: [
            NSColor(calibratedRed: 0.23, green: 0.23, blue: 0.25, alpha: 1),
            NSColor(calibratedRed: 0.10, green: 0.10, blue: 0.11, alpha: 1),
        ])
        grad?.draw(in: tilePath, angle: -90)

        // White mirror glyph, centered. Natural glyph box is 22 x 16.
        let glyphW: CGFloat = 22, glyphH: CGFloat = 16
        let scale = (tile.width * 0.62) / glyphW
        let drawW = glyphW * scale, drawH = glyphH * scale
        let ox = tile.midX - drawW / 2
        let oy = tile.midY - drawH / 2

        ctx.saveGraphicsState()
        let t = NSAffineTransform()
        t.translateX(by: ox, yBy: oy)
        t.scale(by: scale)
        t.concat()

        NSColor.white.setFill()
        // Stem + ball mount.
        NSBezierPath(roundedRect: NSRect(x: 9.6, y: 9.5, width: 2.4, height: 4.0),
                     xRadius: 1.1, yRadius: 1.1).fill()
        NSBezierPath(ovalIn: NSRect(x: 8.7, y: 12.2, width: 3.4, height: 3.4)).fill()
        // Body.
        let body = NSBezierPath(roundedRect: NSRect(x: 1.3, y: 2.5, width: 19.4, height: 8.4),
                                xRadius: 2.6, yRadius: 2.6)
        body.fill()
        // Glare stripes punched through to the tile.
        ctx.saveGraphicsState()
        body.setClip()
        ctx.compositingOperation = .clear
        let stripe = NSBezierPath()
        stripe.lineWidth = 1.5
        stripe.lineCapStyle = .round
        stripe.move(to: NSPoint(x: 5.0, y: 3.2)); stripe.line(to: NSPoint(x: 10.0, y: 10.2))
        stripe.move(to: NSPoint(x: 8.0, y: 3.2)); stripe.line(to: NSPoint(x: 13.0, y: 10.2))
        stripe.stroke()
        ctx.restoreGraphicsState()

        ctx.restoreGraphicsState()
        return true
    }
    return img
}

func writePNG(_ img: NSImage, px: Int, to url: URL) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                              bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                              isPlanar: false, colorSpaceName: .deviceRGB,
                              bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: px, height: px)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    img.draw(in: NSRect(x: 0, y: 0, width: px, height: px))
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

// (point size, @1x, @2x filenames)
let specs: [(Int, String)] = [
    (16, "icon_16x16.png"), (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"), (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"), (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"), (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"), (1024, "icon_512x512@2x.png"),
]
for (px, name) in specs {
    writePNG(drawIcon(px: CGFloat(px)), px: px, to: out.appendingPathComponent(name))
}
print("wrote \(out.path)")
