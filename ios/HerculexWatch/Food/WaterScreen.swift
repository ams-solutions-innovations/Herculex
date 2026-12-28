// The bottle and the two quick pours.
import SwiftUI
import WatchKit

struct WaterScreen: View {
    @EnvironmentObject var store: WatchStore
    let open: (String) -> Void

    var body: some View {
        let ml = store.macroValue("water_ml")
        let goal = WatchProtocol.number(store.macros["water_goal"])
        HxCanvas { u in
            HxTitle(u: u, text: "Water", x: 100)
            if goal > 0 {
                bottle(u, fill: FoodLogic.share(ml, of: goal)).at(u, 34, 98 + u.clockShift, 112, 230)
                VStack(alignment: .leading, spacing: u(4)) {
                    Text(HomeLogic.litres(ml)).font(u.title(80)).monospacedDigit().lineLimit(1).minimumScaleFactor(u.fit(80, 0.6))
                    Text("of \(HomeLogic.litres(goal)) litres").font(u.text(24, bold: false))
                        .foregroundStyle(HxTheme.secondary).lineLimit(1).minimumScaleFactor(u.fit(24, 0.8))
                }
                .accessibilityElement(children: .combine)
                .at(u, 176, 130, 178, 128, alignment: .leading)
            } else {
                PhoneNeeded(u: u).at(u, 30, 90, 308, 160)
            }
            Button { open("water:other") } label: {
                Text("Other").font(u.text(24)).lineLimit(1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(HxTheme.button, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Other amount")
            .at(u, goal > 0 ? 176 : 100, 270, goal > 0 ? 150 : 168, 56)
            pour(u, 250).at(u, 14, 350, 165, 84)
            pour(u, 500).at(u, 189, 350, 165, 84)
        }
    }

    private func pour(_ u: HxScale, _ ml: Int) -> some View {
        HxWideButton(u: u, title: "+\(ml)", fill: HxTheme.blue, ink: HxTheme.ink) {
            // The bottle filling is the answer; no popup over it.
            store.command("macroCommand", values: ["kind": "water", "waterMl": ml], quiet: true)
        }
        .accessibilityLabel("Add \(ml) millilitres")
    }

    private func bottle(_ u: HxScale, fill: Double) -> some View {
        let body = UnevenRoundedRectangle(cornerRadii: .init(topLeading: u(40), bottomLeading: u(26),
                                                             bottomTrailing: u(26), topTrailing: u(40)), style: .continuous)
        let inside = UnevenRoundedRectangle(cornerRadii: .init(topLeading: u(30), bottomLeading: u(16),
                                                               bottomTrailing: u(16), topTrailing: u(30)), style: .continuous)
        return VStack(spacing: u(6)) {
            RoundedRectangle(cornerRadius: u(8), style: .continuous).fill(HxTheme.water)
                .frame(width: u(44), height: u(24))
            ZStack(alignment: .bottom) {
                Rectangle().fill(HxTheme.classic(0x0D1B2A, or: HxTheme.tile))
                Rectangle().fill(HxTheme.classic(0x0A84FF, or: HxTheme.water)).frame(height: u(178) * fill)
            }
            .frame(width: u(90), height: u(178))
            .clipShape(inside)
            .frame(width: u(112), height: u(200))
            .overlay { body.strokeBorder(HxTheme.water, lineWidth: u(5)) }
        }
        .accessibilityHidden(true)
    }
}
