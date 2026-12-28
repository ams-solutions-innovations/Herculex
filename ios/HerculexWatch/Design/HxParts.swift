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
            Text(title).font(u.title(size)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7)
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
    var body: some View {
        Text(text).font(u.title(30)).lineLimit(1)
            .at(u, x, 18 + u.clockShift, 232 - x, 44, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}
