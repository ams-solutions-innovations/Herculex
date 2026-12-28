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
