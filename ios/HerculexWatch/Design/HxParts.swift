// Small pieces the redesigned screens share.
import SwiftUI

/// The round arrow at each end of a value row.
struct HxArrow: View {
    let u: HxScale
    let symbol: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: u(22), weight: .bold))
                .frame(width: u(44), height: u(44)).background(HxTheme.arrow, in: Circle())
                .frame(width: u(58), height: u(54)).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// A rounded tile; `ringed` marks the value the crown changes.
struct HxCard: View {
    /// Redraws on a colour change: with equal inputs it would keep the old one.
    let palette = HxTheme.palette
    let u: HxScale
    let radius: CGFloat
    let ringed: Bool
    var body: some View {
        RoundedRectangle(cornerRadius: u(radius), style: .continuous)
            .fill(HxTheme.tile)
            .overlay {
                RoundedRectangle(cornerRadius: u(radius), style: .continuous)
                    .strokeBorder(ringed ? HxTheme.blue : .clear, lineWidth: u(3))
            }
    }
}

/// The wide pill at the bottom of the finish screens.
struct HxWideButton: View {
    let u: HxScale
    let title: String
    let fill: Color
    var ink: Color = .white
    var size: CGFloat = 32
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(u.title(size)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(u.fit(size, 0.7))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(fill, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// A screen title on the clock's line. The system title of a watch screen sits
/// under the clock and would cover what is drawn there.
struct HxTitle: View {
    let u: HxScale
    let text: String
    /// Past the back button, where there is one.
    var x: CGFloat = 28
    /// Up to the clock.
    var width: CGFloat?
    var body: some View {
        Text(text).font(u.title(30)).lineLimit(1).allowsTightening(true)
            .at(u, x, 18 + u.clockShift, width ?? 232 - x, 44, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A progress ring with something in the middle. `width` is in design units.
struct HxRing<Content: View>: View {
    let u: HxScale
    let width: CGFloat
    let fraction: Double
    let tint: Color
    let track: Color
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: u(width)).padding(u(width) / 2)
            // Nothing done draws nothing: a round cap would show a dot at 0.
            if fraction > 0 {
                Circle().trim(from: 0, to: min(1, fraction))
                    .stroke(tint, style: StrokeStyle(lineWidth: u(width), lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(u(width) / 2)
            }
            content()
        }
    }
}

extension View {
    /// Newer watches blur what scrolls under the clock. On a screen drawn to the
    /// very top that only smears the title.
    @ViewBuilder func hxSharpTop() -> some View {
        if #available(watchOS 26.0, *) { scrollEdgeEffectHidden(true, for: .top) } else { self }
    }
}
