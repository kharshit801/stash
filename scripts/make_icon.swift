// Draws the Stash app icon into an .iconset folder.
// macOS icon grid: 824×824 body at (100,100) on a 1024 canvas, continuous corners, soft ground shadow.
// The mark gets NeoPOP depth: a hard, solid extrusion to the bottom-right — no glow, no blur.
// Mark geometry matches Sources/Stash/Mark.swift and docs/assets/brand/*.svg (512 grid, y-down).
import AppKit

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func drawMark(_ ctx: CGContext, _ color: CGColor) {
    ctx.saveGState()
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.setStrokeColor(color); ctx.setFillColor(color)
    ctx.setLineWidth(96); ctx.setLineCap(.round)
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 356, y: 136)); p.addLine(to: CGPoint(x: 196, y: 136))
    p.addArc(center: CGPoint(x: 196, y: 196), radius: 60, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: true)
    p.addLine(to: CGPoint(x: 316, y: 256))
    p.move(to: CGPoint(x: 156, y: 376)); p.addLine(to: CGPoint(x: 316, y: 376))
    p.addArc(center: CGPoint(x: 316, y: 316), radius: 60, startAngle: .pi / 2, endAngle: -.pi / 2, clockwise: true)
    p.addLine(to: CGPoint(x: 196, y: 256))
    ctx.addPath(p); ctx.strokePath()
    for c in [CGPoint(x: 368, y: 136), CGPoint(x: 144, y: 376)] {
        ctx.fillEllipse(in: CGRect(x: c.x - 58, y: c.y - 58, width: 116, height: 116))
    }
    ctx.setBlendMode(.clear); ctx.setLineWidth(15)
    ctx.move(to: CGPoint(x: 228, y: 314)); ctx.addLine(to: CGPoint(x: 284, y: 198)); ctx.strokePath()
    ctx.endTransparencyLayer()
    ctx.restoreGState()
}

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let k = CGFloat(px) / 1024
    ctx.scaleBy(x: k, y: k)
    ctx.translateBy(x: 0, y: 1024); ctx.scaleBy(x: 1, y: -1)   // y-down, like the SVGs
    let space = CGColorSpace(name: CGColorSpace.sRGB)!

    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tile = CGPath(roundedRect: body, cornerWidth: 185.4, cornerHeight: 185.4, transform: nil)

    ctx.saveGState()   // ground shadow (offsets are in device space)
    ctx.setShadow(offset: CGSize(width: 0, height: -12 * k), blur: 28 * k, color: rgb(0x000000, 0.4))
    ctx.addPath(tile); ctx.setFillColor(rgb(0x0B0B0D)); ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()   // tile
    ctx.addPath(tile); ctx.clip()
    let fill = CGGradient(colorsSpace: space, colors: [rgb(0x1A1A1D), rgb(0x0B0B0D)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(fill, start: CGPoint(x: 0, y: 100), end: CGPoint(x: 0, y: 924), options: [])
    ctx.restoreGState()

    ctx.saveGState()   // top rim light
    ctx.addPath(CGPath(roundedRect: body.insetBy(dx: 1.5, dy: 1.5), cornerWidth: 184, cornerHeight: 184, transform: nil))
    ctx.setLineWidth(3); ctx.replacePathWithStrokedPath(); ctx.clip()
    let rim = CGGradient(colorsSpace: space, colors: [rgb(0xFFFFFF, 0.16), rgb(0xFFFFFF, 0.02)] as CFArray, locations: [0, 0.5])!
    ctx.drawLinearGradient(rim, start: CGPoint(x: 0, y: 100), end: CGPoint(x: 0, y: 924), options: [.drawsAfterEndLocation])
    ctx.restoreGState()

    let s = 824 * 0.56 / 356
    let origin = 512 - 256 * s
    let depth = 16 * s, steps = 14
    for i in stride(from: steps, through: 0, by: -1) {
        let o = depth * CGFloat(i) / CGFloat(steps)
        ctx.saveGState()
        ctx.translateBy(x: origin + o, y: origin + o); ctx.scaleBy(x: s, y: s)
        drawMark(ctx, i == 0 ? rgb(0xF4F1EA) : (i == 1 ? rgb(0x77736A) : rgb(0x5E5A52)))
        ctx.restoreGState()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let outDir = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128),
                   ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    try! render(px).write(to: URL(fileURLWithPath: "\(outDir)/icon_\(name).png"))
}
