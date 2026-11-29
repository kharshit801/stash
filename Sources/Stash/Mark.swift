import AppKit
import SwiftUI

/// The Stash mark: a square cut by a 45° capsule and two corner triangles; the gaps form the S.
/// Geometry lives on a 512×512, y-down grid (mark in 64…448) — the same numbers as docs/assets/brand/*.svg.
enum StashMark {
    static func draw(in ctx: CGContext, color: CGColor) {
        ctx.saveGState()
        ctx.setStrokeColor(color)
        ctx.setFillColor(color)
        // 45° capsule: round ends touch two opposite edges of the 384 square (64…448).
        ctx.setLineWidth(180.48)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: 154.24, y: 154.24))
        ctx.addLine(to: CGPoint(x: 357.76, y: 357.76))
        ctx.strokePath()
        // Corner triangles (legs 0.42 of the side).
        for tri in [[CGPoint(x: 286.72, y: 64), CGPoint(x: 448, y: 64), CGPoint(x: 448, y: 225.28)],
                    [CGPoint(x: 64, y: 286.72), CGPoint(x: 64, y: 448), CGPoint(x: 225.28, y: 448)]] {
            ctx.addLines(between: tri)
            ctx.closePath()
        }
        ctx.fillPath()
        ctx.restoreGState()
    }

    /// Monochrome template image: tints itself for light/dark menu bars and SwiftUI foreground styles.
    static func templateImage(size: CGFloat) -> NSImage {
        let img = NSImage(size: NSSize(width: size, height: size), flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let k = (size - 2) / 384          // 1pt inset, like SF Symbols in the menu bar
            ctx.translateBy(x: 1 - 64 * k, y: 1 - 64 * k)
            ctx.scaleBy(x: k, y: k)
            draw(in: ctx, color: NSColor.black.cgColor)
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "Stash"
        return img
    }
}

/// The "stash." wordmark: heavy lowercase with a champagne full stop.
struct Wordmark: View {
    var size: CGFloat = 14
    var color: Color = Theme.text1

    var body: some View {
        HStack(spacing: 0) {
            Text("stash").foregroundStyle(color)
            Text(".").foregroundStyle(Theme.champagne)
        }
        .font(.system(size: size, weight: .heavy))
        .tracking(-size * 0.03)
    }
}
