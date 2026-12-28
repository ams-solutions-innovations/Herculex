// Home's second page: everything else, with the rarely used things at the end.
import SwiftUI
import WatchKit

struct MoreScreen: View {
    @EnvironmentObject var store: WatchStore
    let open: (String) -> Void

    var body: some View {
        let u = HxScale(size: WKInterfaceDevice.current().screenBounds.size)
        ScrollView {
            VStack(spacing: u(10)) {
                Text("Herculex").font(u.title(30)).accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, u(14))
                LazyVGrid(columns: [GridItem(.flexible(), spacing: u(10)), GridItem(.flexible())], spacing: u(10)) {
                    tile(u, "dumbbell.fill", HxTheme.blue, "Workouts",
                         store.cache["workouts"] == nil ? "—" : "\(store.workouts.count)", "workouts")
                    tile(u, "figure.arms.open", HxTheme.amber, "Muscles",
                         BodyLogic.week(store.macros).map { "\($0.sets) sets" } ?? "—", "volume")
                    tile(u, "timer", HxTheme.fast, "Fasting",
                         HomeLogic.fasting(store.fasting, now: WatchProtocol.now)?.text ?? "—", "fasting")
                    tile(u, "slider.horizontal.3", HxTheme.secondary, "Home", "Edit", "edit:workout")
                    tile(u, "mic.fill", HxTheme.amber, "Rambler", "Say it", "rambler")
                    tile(u, "plus.circle.fill", HxTheme.green, "Log food", "Recent", "logfood")
                    ForEach(LayoutLogic.offHome(store.layout), id: \.self) { offHome(u, $0) }
                }
                row(u, "music.note", "Now Playing", "music")
                if store.summary != nil { row(u, "checkmark.circle", "Last workout", "summary") }
                row(u, "gearshape.fill", "Settings", "settings")
                Button { store.requestSync() } label: {
                    Label(store.status, systemImage: "arrow.triangle.2.circlepath")
                        .font(u.text(22, bold: false)).foregroundStyle(HxTheme.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: u(64))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Syncs with your iPhone")
            }
            .padding(.horizontal, u(14))
        }
    }

    /// A screen whose Home tile is hidden or out of room.
    @ViewBuilder private func offHome(_ u: HxScale, _ screen: HomeTile) -> some View {
        switch screen {
        case .food:
            tile(u, "fork.knife", HxTheme.green, "Food",
                 HomeLogic.food(eaten: store.macroValue("calories"),
                                goal: WatchProtocol.number(store.macros["calorie_goal"]))?.text ?? "—", "nutrition")
        case .readiness:
            tile(u, "bolt.fill", HxTheme.ready, "Readiness",
                 HomeLogic.readiness(WatchProtocol.json(store.cache["cns"]))?.text ?? "—", "cns")
        case .water:
            tile(u, "drop.fill", HxTheme.water, "Water",
                 HomeLogic.water(ml: store.macroValue("water_ml"),
                                 goal: WatchProtocol.number(store.macros["water_goal"]))?.text ?? "—", "water")
        case .workout, .fasting, .heart: EmptyView()
        }
    }

    private func tile(_ u: HxScale, _ symbol: String, _ tint: Color, _ label: String, _ value: String, _ route: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: u(30), style: .continuous)
        return Button { open(route) } label: {
            VStack(alignment: .leading, spacing: u(12)) {
                // On the small watch a long name gets the icon's room.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: u(6)) {
                        Image(systemName: symbol).font(.system(size: u(22))).foregroundStyle(tint)
                        name(u, label, HxTheme.secondary)
                    }
                    name(u, label, tint)
                }
                Text(value).font(u.title(34)).monospacedDigit().lineLimit(1).minimumScaleFactor(u.fit(34, 0.7))
            }
            .padding(.horizontal, u(12))
            .frame(maxWidth: .infinity, minHeight: u(108), alignment: .leading)
            .background(HxTheme.tile, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func name(_ u: HxScale, _ label: String, _ colour: Color) -> some View {
        Text(label).font(u.text(22, bold: false)).tracking(-0.2).foregroundStyle(colour).fixedSize()
    }

    private func row(_ u: HxScale, _ symbol: String, _ title: String, _ route: String) -> some View {
        Button { open(route) } label: {
            HStack(spacing: u(14)) {
                Image(systemName: symbol).font(.system(size: u(28))).foregroundStyle(HxTheme.secondary)
                Text(title).font(u.title(26)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, u(22))
            .frame(maxWidth: .infinity, minHeight: u(76))
            .background(HxTheme.tile, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
