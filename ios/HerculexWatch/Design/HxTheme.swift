// Colours, type and sizes of the watch look (docs/superpowers/specs/2026-12-28-apple-watch-redesign.md).
import SwiftUI

enum HxTheme {
    static let tile = hex(0x161E2E)
    static let blue = hex(0x0A84FF)
    static let deepBlue = hex(0x0063CC)
    static let primary = hex(0x0A6CE0)
    static let secondary = hex(0xCBD5E1)
    static let muted = hex(0x7F92B3)
    static let green = hex(0x30D158)
    static let red = hex(0xFF453A)
    static let amber = hex(0xFF9F0A)
    static let purple = hex(0xBF5AF2)
    static let cyan = hex(0x64D2FF)
    static let yellow = hex(0xFFD60A)
    static let button = hex(0x202A3C)
    static let arrow = hex(0x2B3B58)
    static let dim = hex(0x3B4C69)
    static let bar = hex(0x94A3B8)
    static let heartTile = hex(0x3A1418)
    static let repBlue = hex(0x4DA3FF)

    static func hex(_ value: UInt32) -> Color {
        Color(red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }

    /// The rest ring's colour after `elapsed` (0 to 1) of the rest.
    static func rest(elapsed: Double) -> Color {
        let parts = WorkoutLogic.restColour(elapsed: elapsed)
        return Color(red: Double(parts[0]) / 255, green: Double(parts[1]) / 255, blue: Double(parts[2]) / 255)
    }

    static func load(_ colour: LoadColour) -> Color {
        switch colour {
        case .blue: return blue
        case .green: return green
        case .yellow: return yellow
        case .orange: return amber
        case .red: return red
        case .brown: return hex(0xA5673A)
        case .purple: return purple
        case .black: return .black
        }
    }
}

/// The design is drawn on a 368 × 448 board: twice the 44 mm screen in points.
/// `u(62)` is 31 pt there and scales with the other watch sizes.
struct HxScale {
    let k: CGFloat
    /// The system clock sits lower on the large watches, so what is drawn under
    /// it moves down by this much, in design units.
    let clockShift: CGFloat
    init(size: CGSize) {
        k = min(size.width / 184, size.height / 224)
        clockShift = size.height >= 240 ? 7 : 0
    }
    func callAsFunction(_ px: CGFloat) -> CGFloat { px * k / 2 }

    /// How far text of this design size may shrink to fit.
    func fit(_ px: CGFloat, _ wanted: CGFloat) -> CGFloat { TextFit.factor(points: self(px), wanted: wanted) }

    /// Space Grotesk, for titles and numbers. Never under 11 pt.
    func title(_ px: CGFloat) -> Font { .custom("SpaceGrotesk-Light_Bold", fixedSize: max(11, self(px))) }
    /// Manrope, for the rest.
    func text(_ px: CGFloat, bold: Bool = true) -> Font {
        .custom(bold ? "Manrope-Bold" : "Manrope-SemiBold", fixedSize: max(11, self(px)))
    }
}

/// A full-screen board in design coordinates; children are placed with `at`.
struct HxCanvas<Content: View>: View {
    @ViewBuilder let content: (HxScale) -> Content
    var body: some View {
        GeometryReader { geometry in
            let u = HxScale(size: geometry.size)
            ZStack(alignment: .topLeading) { content(u) }
                .frame(width: u(368), height: u(448), alignment: .topLeading)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .ignoresSafeArea()
        .background(Color.black.ignoresSafeArea())
    }
}

extension View {
    func at(_ u: HxScale, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat,
            alignment: Alignment = .center) -> some View {
        frame(width: u(width), height: u(height), alignment: alignment).offset(x: u(x), y: u(y))
    }
}
