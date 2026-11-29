import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

/// CRED-inspired: near-black surfaces, warm off-white type, one restrained champagne accent,
/// tactile (neumorphic) depth instead of flat colour.
enum Theme {
    static let bg = Color(hex: 0x0B0B0D)
    static let raised = Color(hex: 0x16161A)
    static let text1 = Color(hex: 0xF4F1EA)
    static let text2 = Color(hex: 0xF4F1EA, alpha: 0.58)
    static let text3 = Color(hex: 0xF4F1EA, alpha: 0.32)
    static let hairline = Color.white.opacity(0.06)
    static let champagne = Color(hex: 0xD8C49A)

    static let edge = LinearGradient(colors: [.white.opacity(0.15), .white.opacity(0.03)],
                                     startPoint: .top, endPoint: .bottom)

    static let springSnappy = Animation.spring(response: 0.26, dampingFraction: 0.84)
    static let springPop = Animation.spring(response: 0.34, dampingFraction: 0.76)
    /// Keyboard navigation: fast and critically damped — no overshoot to wobble on key-repeat.
    static let springNav = Animation.spring(response: 0.2, dampingFraction: 1)
    /// Reordering (pin / unpin / delete): row, highlight and scroll all share this one spring.
    static let springMove = Animation.spring(response: 0.38, dampingFraction: 0.9)
}

/// Fixed list metrics so row positions are known up front (lets scroll + highlight move in lockstep).
enum ListMetrics {
    static let label: CGFloat = 34
    static let rowSlot: CGFloat = 52   // row height + gap
    static let rowHeight: CGFloat = 50
    static let bottomPad: CGFloat = 10
}

enum Layout {
    static let width: CGFloat = 780
    static let height: CGFloat = 470
    static let margin: CGFloat = 44          // room for the drop shadow
    static var windowSize: CGSize { CGSize(width: width + margin * 2, height: height + margin * 2) }
}

struct Hairline: View {
    var vertical = false
    var body: some View {
        Rectangle().fill(Theme.hairline)
            .frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
    }
}

/// A physical-looking key, CRED-style.
struct Keycap: View {
    let label: String
    var body: some View {
        Text(label)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.text1.opacity(0.85))
            .padding(.horizontal, 5)
            .frame(minWidth: 19, minHeight: 19)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.black.opacity(0.7)).offset(y: 1.5)
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: 0x2C2C31), Color(hex: 0x1A1A1D)],
                                             startPoint: .top, endPoint: .bottom))
                }
            )
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Theme.edge, lineWidth: 1))
    }
}

struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 9.5, weight: .bold))
            .tracking(1.6)
            .foregroundStyle(Theme.text3)
            .padding(.leading, 12)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity, minHeight: ListMetrics.label, maxHeight: ListMetrics.label, alignment: .bottomLeading)
    }
}
