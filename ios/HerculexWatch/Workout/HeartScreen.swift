// Heart rate over the workout: average, highest and the line between.
import SwiftUI

struct HeartScreen: View {
    /// Redraws on a colour change: with equal inputs it would keep the old one.
    let palette = HxTheme.palette
    let heart: HeartSummary
    let id: String

    var body: some View {
        HxCanvas { u in
            HxTitle(u: u, text: "Heart", x: 100)
            value(u, heart.average, "average", icon: true)
                .at(u, 28, 84 + u.clockShift, 160, 90, alignment: .topLeading)
            value(u, heart.highest, "highest", icon: false)
                .at(u, 208, 84 + u.clockShift, 132, 90, alignment: .topTrailing)
            graph(u).at(u, 14, 184 + u.clockShift, 340, 190)
            HealthLine(u: u, id: id).at(u, 14, 388, 340, 36)
        }
    }

    private func value(_ u: HxScale, _ bpm: Int, _ label: String, icon: Bool) -> some View {
        VStack(alignment: icon ? .leading : .trailing, spacing: 0) {
            HStack(spacing: u(7)) {
                if icon { Image(systemName: "heart.fill").font(.system(size: u(28))).foregroundStyle(HxTheme.red) }
                Text("\(bpm)").font(u.title(54)).monospacedDigit().lineLimit(1)
            }
            Text(label).font(u.text(22, bold: false)).foregroundStyle(HxTheme.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    /// The design's graph: 10 to 330 across, 14 to 174 down, in a 340 × 190 box.
    private func graph(_ u: HxScale) -> some View {
        Canvas { context, _ in
            let points = HeartSummary.plot(heart.samples).map {
                CGPoint(x: u(10 + 320 * $0[0]), y: u(14 + 160 * $0[1]))
            }
            guard let first = points.first, let last = points.last else { return }
            var line = Path()
            line.addLines(points)
            var area = line
            area.addLine(to: CGPoint(x: last.x, y: u(190)))
            area.addLine(to: CGPoint(x: first.x, y: u(190)))
            area.closeSubpath()
            context.fill(area, with: .linearGradient(
                Gradient(colors: [HxTheme.red.opacity(0.55), HxTheme.red.opacity(0)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: u(190))))
            let average = u(14 + 160 * HeartSummary.height(Double(heart.average), in: heart.samples))
            var dashed = Path()
            dashed.move(to: CGPoint(x: 0, y: average))
            dashed.addLine(to: CGPoint(x: u(340), y: average))
            context.stroke(dashed, with: .color(HxTheme.bar), style: StrokeStyle(lineWidth: u(2), dash: [u(6), u(7)]))
            context.stroke(line, with: .color(HxTheme.red),
                           style: StrokeStyle(lineWidth: u(5), lineCap: .round, lineJoin: .round))
            if let peak = points.min(by: { $0.y < $1.y }) {
                context.fill(Path(ellipseIn: CGRect(x: peak.x - u(8), y: peak.y - u(8), width: u(16), height: u(16))),
                             with: .color(.white))
            }
        }
        .accessibilityLabel("Heart rate during the workout")
    }
}
