// Draws the Stash app icon (stacked cards, CRED-style) into an .iconset folder.
import AppKit

let outDir = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

func c(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}
func rr(_ r: CGRect, _ radius: CGFloat) -> CGPath { CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil) }

func card(_ ctx: CGContext, _ r: CGRect, top: UInt32, bottom: UInt32, edge: CGFloat) {
    let p = rr(r, 44)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 34, color: c(0x000000, 0.6))
    ctx.addPath(p); ctx.setFillColor(c(bottom)); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState(); ctx.addPath(p); ctx.clip()
    let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [c(top), c(bottom)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: r.maxY), end: CGPoint(x: 0, y: r.minY), options: [])
    ctx.restoreGState()
    ctx.addPath(rr(r.insetBy(dx: 1.5, dy: 1.5), 43)); ctx.setStrokeColor(c(0xFFFFFF, edge)); ctx.setLineWidth(3); ctx.strokePath()
}

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)

    let base = CGRect(x: 100, y: 100, width: 824, height: 824)
    let path = rr(base, 186)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: c(0x000000, 0.45))
    ctx.addPath(path); ctx.setFillColor(c(0x0B0B0D)); ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState(); ctx.addPath(path); ctx.clip()
    let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [c(0x232328), c(0x08080A)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(g, start: CGPoint(x: 300, y: 924), end: CGPoint(x: 700, y: 100), options: [])
    let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [c(0xD8C49A, 0.16), c(0xD8C49A, 0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 420), startRadius: 0, endCenter: CGPoint(x: 512, y: 420), endRadius: 420, options: [])

    card(ctx, CGRect(x: 312, y: 560, width: 400, height: 170), top: 0x26262B, bottom: 0x1A1A1E, edge: 0.07)
    card(ctx, CGRect(x: 266, y: 470, width: 492, height: 200), top: 0x303036, bottom: 0x202024, edge: 0.10)
    card(ctx, CGRect(x: 220, y: 280, width: 584, height: 270), top: 0x3D3D44, bottom: 0x26262B, edge: 0.16)

    ctx.addPath(rr(CGRect(x: 268, y: 462, width: 96, height: 26), 13)); ctx.setFillColor(c(0xD8C49A)); ctx.fillPath()
    ctx.addPath(rr(CGRect(x: 268, y: 400, width: 380, height: 22), 11)); ctx.setFillColor(c(0xF4F1EA, 0.6)); ctx.fillPath()
    ctx.addPath(rr(CGRect(x: 268, y: 350, width: 250, height: 22), 11)); ctx.setFillColor(c(0xF4F1EA, 0.28)); ctx.fillPath()
    ctx.restoreGState()

    ctx.addPath(rr(base.insetBy(dx: 2, dy: 2), 184)); ctx.setStrokeColor(c(0xFFFFFF, 0.10)); ctx.setLineWidth(4); ctx.strokePath()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128),
                   ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    try! render(px).write(to: URL(fileURLWithPath: "\(outDir)/icon_\(name).png"))
}
