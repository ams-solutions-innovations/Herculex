// The sliding strip of numbers under a value.
import SwiftUI

struct ValueStrip: View {
    let u: HxScale
    let value: Double
    var tick: Double = WorkoutLogic.fineStep
    /// Ticks between two labelled ones.
    var every: Int = 8
    var label: (Double) -> String = { WorkoutLogic.number($0) }
    /// Steps and their direction; `fast` asks for whole equipment steps.
    let onBump: (Int, Bool) -> Void
    @State private var consumed: CGFloat = 0

    var body: some View {
        Canvas { context, canvas in
            let spacing = u(11), middle = canvas.width / 2
            let here = Int((value / tick).rounded())
            for offset in -16...16 {
                let index = here + offset
                guard index >= 0 else { continue }
                let x = middle + CGFloat(offset) * spacing
                let height = index % max(1, every / 2) == 0 ? u(22) : every == 8 && index % 2 == 0 ? u(15) : u(10)
                context.fill(Path(roundedRect: CGRect(x: x - u(1.5), y: u(2), width: u(3), height: height), cornerRadius: u(1.5)),
                             with: .color(HxTheme.muted))
                if index % every == 0 {
                    context.draw(Text(label(Double(index) * tick)).font(u.text(23)).foregroundStyle(.white),
                                 at: CGPoint(x: x, y: u(40)))
                }
            }
            context.fill(Path(roundedRect: CGRect(x: middle - u(3), y: 0, width: u(6), height: u(26)), cornerRadius: u(3)),
                         with: .color(HxTheme.yellow))
        }
        .frame(width: u(340), height: u(56))
        .mask {
            LinearGradient(stops: [.init(color: .clear, location: 0.16), .init(color: .black, location: 0.24),
                                   .init(color: .black, location: 0.76), .init(color: .clear, location: 0.84)],
                           startPoint: .leading, endPoint: .trailing)
        }
        .contentShape(Rectangle())
        .highPriorityGesture(DragGesture(minimumDistance: 3)
            .onChanged { drag in
                let move = WorkoutLogic.drag(travel: Double(drag.translation.width - consumed),
                                             speed: Double(drag.velocity.width))
                guard move.steps != 0 else { return }
                consumed += CGFloat(move.used)
                onBump(move.steps, move.fast)
            }
            .onEnded { _ in consumed = 0 })
        .accessibilityElement()
        .accessibilityLabel("Slide to change")
        .accessibilityValue(label(value))
        .accessibilityAdjustableAction { direction in onBump(direction == .increment ? 1 : -1, false) }
    }
}
