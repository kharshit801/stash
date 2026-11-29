import AppKit
import SwiftUI

/// The Stash mark: a hook plus its 180° copy form the S, with a diagonal cut where they meet.
/// Geometry lives on a 512×512, y-down grid — the same numbers as docs/assets/brand/*.svg.
enum StashMark {
    static func draw(in ctx: CGContext, color: CGColor) {
        ctx.saveGState()
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.setStrokeColor(color)
        ctx.setFillColor(color)
        ctx.setLineWidth(96)
        ctx.setLineCap(.round)
        ctx.addPath(hooks)
        ctx.strokePath()
        for c in [CGPoint(x: 368, y: 136), CGPoint(x: 144, y: 376)] {
            ctx.fillEllipse(in: CGRect(x: c.x - 58, y: c.y - 58, width: 116, height: 116))
        }
        ctx.setBlendMode(.clear)
        ctx.setLineWidth(15)
        ctx.move(to: CGPoint(x: 228, y: 314))
        ctx.addLine(to: CGPoint(x: 284, y: 198))
        ctx.strokePath()
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    private static let hooks: CGPath = {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 356, y: 136))
        p.addLine(to: CGPoint(x: 196, y: 136))
        p.addArc(center: CGPoint(x: 196, y: 196), radius: 60, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: true)
        p.addLine(to: CGPoint(x: 316, y: 256))
        p.move(to: CGPoint(x: 156, y: 376))
        p.addLine(to: CGPoint(x: 316, y: 376))
        p.addArc(center: CGPoint(x: 316, y: 316), radius: 60, startAngle: .pi / 2, endAngle: -.pi / 2, clockwise: true)
        p.addLine(to: CGPoint(x: 196, y: 256))
        return p
    }()

    /// Monochrome template image: tints itself for light/dark menu bars and SwiftUI foreground styles.
    static func templateImage(size: CGFloat) -> NSImage {
        let img = NSImage(size: NSSize(width: size, height: size), flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.translateBy(x: -size * 0.06, y: -size * 0.06)
            ctx.scaleBy(x: size / 512 * 1.12, y: size / 512 * 1.12)
            draw(in: ctx, color: NSColor.black.cgColor)
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "Stash"
        return img
    }
}

/// Mark + STASH, as in the brand lockup.
struct Wordmark: View {
    var size: CGFloat = 12
    var color: Color = Theme.text1
    private static let glyph = StashMark.templateImage(size: 32)

    var body: some View {
        HStack(spacing: size * 0.5) {
            Image(nsImage: Self.glyph).renderingMode(.template).resizable()
                .frame(width: size * 1.35, height: size * 1.35)
            Text("STASH").font(.system(size: size, weight: .heavy)).tracking(size * 0.2)
        }
        .foregroundStyle(color)
    }
}
