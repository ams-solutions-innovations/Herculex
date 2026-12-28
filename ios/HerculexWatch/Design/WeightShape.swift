// The weight as a solid drawing: it grows with `size` and takes the colour of
// how heavy it is for this member.
import SwiftUI

struct WeightShape: View {
    /// Redraws on a colour change: with equal inputs it would keep the old one.
    let palette = HxTheme.palette
    let kind: LoadKind
    /// Nil draws in the theme's accent: the member turned weight colours off.
    let colour: LoadColour?
    /// 0 (nothing loaded) to 1 (at or over the best).
    let size: Double

    var body: some View {
        Canvas { context, canvas in
            let width = canvas.width, height = canvas.height, middle = canvas.height / 2
            let t = CGFloat(min(1, max(0, size)))
            let fill = colour.map(HxTheme.load) ?? HxTheme.blue
            // Black would vanish on black, so a new best is outlined in white.
            let outline: CGFloat = colour == .black ? (height > 30 ? 2 : 1.5) : 0

            func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ radius: CGFloat,
                     _ shade: Color, outlined: Bool = false) {
                let rect = CGRect(x: x, y: y, width: w, height: h)
                let path = Path(roundedRect: rect, cornerRadius: min(radius, min(w, h) / 2))
                context.fill(path, with: .color(shade))
                if outlined && outline > 0 { context.stroke(path, with: .color(.white), lineWidth: outline) }
            }

            switch kind {
            case .stack:
                let gap = height * 0.03, plate = (height - 9 * gap) / 10
                let pin = WorkoutLogic.stackPin(size: size)
                for index in 0..<10 {
                    let on = index < pin
                    box(width * 0.14, CGFloat(index) * (plate + gap), width * 0.58, plate, plate / 3,
                        on ? fill : HxTheme.dim, outlined: on)
                }
                if pin > 0 {
                    let y = CGFloat(pin - 1) * (plate + gap) + plate / 2
                    box(width * 0.72, y - height * 0.025, width * 0.1, height * 0.05, 1, .white)
                    box(width * 0.8, y - height * 0.09, height * 0.18, height * 0.18, height * 0.09, .white)
                }
            case .plate:
                let diameter = height * (0.42 + 0.58 * t), hole = diameter * 0.24
                box((width - diameter) / 2, middle - diameter / 2, diameter, diameter, diameter / 2, fill, outlined: true)
                box((width - hole) / 2, middle - hole / 2, hole, hole, hole / 2, HxTheme.tile)
            case .barbell:
                box(0, middle - height * 0.045, width, height * 0.09, height * 0.045, HxTheme.bar)
                let plateWidth = width * (0.045 + 0.13 * t), plateHeight = height * (0.4 + 0.6 * t)
                let collar = width * 0.2
                for right in [false, true] {
                    box(right ? width - collar - width * 0.015 : collar, middle - height * 0.11,
                        width * 0.015, height * 0.22, 1, HxTheme.bar)
                    // An empty bar has no plates.
                    if size > 0 {
                        box(right ? width - collar : collar - plateWidth, middle - plateHeight / 2,
                            plateWidth, plateHeight, min(height * 0.12, plateWidth / 3), fill, outlined: true)
                    }
                }
            case .dumbbell:
                let head = width * (0.13 + 0.13 * t), headHeight = height * (0.5 + 0.5 * t), grip = width * 0.13
                box(width / 2 - grip - 2, middle - height * 0.075, grip * 2 + 4, height * 0.15, height * 0.07, HxTheme.bar)
                for right in [false, true] {
                    box(right ? width / 2 + grip : width / 2 - grip - head, middle - headHeight / 2,
                        head, headHeight, min(height * 0.18, head / 3), fill, outlined: true)
                    box(right ? width / 2 + grip + head + 1.5 : width / 2 - grip - head - 1.5 - head * 0.42,
                        middle - headHeight * 0.31, head * 0.42, headHeight * 0.62, min(height * 0.1, head / 5),
                        fill, outlined: true)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// The reps as marks: blue up to last time, green beyond it.
struct RepsShape: View {
    /// Redraws on a colour change: with equal inputs it would keep the old one.
    let palette = HxTheme.palette
    let reps: Int
    let last: Int

    var body: some View {
        Canvas { context, canvas in
            let width = canvas.width, height = canvas.height
            let count = max(reps, last, 1)
            // The thin strip under the reps stays one row; the large one wraps.
            let thin = height <= 20
            let columns = thin ? max(12, count) : count > 20 ? 15 : count > 12 ? 10 : 12
            let rows = min(3, (count + columns - 1) / columns)
            let gap = thin && count > 20 ? 1 : max(1.5, width * 0.022)
            let mark = (width - CGFloat(columns - 1) * gap) / CGFloat(columns)
            let tallest: CGFloat = thin ? height : (rows == 1 ? height * 0.75 : height * 0.43)
            let tall = min(tallest, (height - CGFloat(rows - 1) * gap * 1.5) / CGFloat(rows))
            let top = (height - CGFloat(rows) * tall - CGFloat(rows - 1) * gap * 1.5) / 2
            for index in 0..<min(count, rows * columns) {
                let rect = CGRect(x: CGFloat(index % columns) * (mark + gap),
                                  y: top + CGFloat(index / columns) * (tall + gap * 1.5), width: mark, height: tall)
                let shade: Color = index >= reps ? HxTheme.dim
                    : last == 0 || index < last ? HxTheme.repBlue : HxTheme.green
                context.fill(Path(roundedRect: rect, cornerRadius: min(3, mark / 3)), with: .color(shade))
            }
        }
        .accessibilityHidden(true)
    }
}
