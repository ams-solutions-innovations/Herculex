// Home: today's workout with three tiles, and the second page under it.
import SwiftUI
import WatchKit

struct HomeScreen: View {
    @EnvironmentObject var store: WatchStore
    /// Which page is open; the demo pictures can start on the second.
    @State var page = 0
    let open: (String) -> Void

    var body: some View {
        TabView(selection: $page) {
            HomeFront(tiles: store.layout.homeTiles, open: open).tag(0)
            MoreScreen(open: open).tag(1)
        }
        .tabViewStyle(.verticalPage)
    }
}

/// How a tile looks.
struct HomeTileStyle {
    let symbol: String
    let tint: Color
    let track: Color
    /// The unit said shorter, for a tile too narrow for the whole of it.
    let short: String
    let unit: String
    let route: String
    let name: String

    static func of(_ tile: HomeTile) -> HomeTileStyle {
        switch tile {
        case .workout: return HomeTileStyle(symbol: "play.fill", tint: HxTheme.blue, track: HxTheme.track(HxTheme.blue, classic: 0x0A2A55), short: "", unit: "", route: "workouts", name: "Workout")
        case .food: return HomeTileStyle(symbol: "flame.fill", tint: HxTheme.food, track: HxTheme.track(HxTheme.food, classic: 0x173A28), short: "kcal", unit: "kcal left", route: "nutrition", name: "Calories")
        case .readiness: return HomeTileStyle(symbol: "bolt.fill", tint: HxTheme.ready, track: HxTheme.track(HxTheme.ready, classic: 0x33204A), short: "Ready", unit: "Ready", route: "cns", name: "Readiness")
        case .water: return HomeTileStyle(symbol: "drop.fill", tint: HxTheme.water, track: HxTheme.track(HxTheme.water, classic: 0x12305A), short: "litres", unit: "litres", route: "water", name: "Water")
        case .fasting: return HomeTileStyle(symbol: "moon.fill", tint: HxTheme.fast, track: HxTheme.track(HxTheme.fast, classic: 0x14313D), short: "fast", unit: "fasting", route: "fasting", name: "Fasting")
        case .heart: return HomeTileStyle(symbol: "heart.fill", tint: HxTheme.red, track: HxTheme.heartTile, short: "avg", unit: "average", route: "summary", name: "Heart")
        }
    }
}

/// On its own, so a new reading redraws this line and not all of Home.
private struct HomeHeart: View {
    let u: HxScale
    @ObservedObject private var health = WorkoutHealth.shared
    var body: some View {
        if health.isLive && health.heartRate > 0 {
            HStack(spacing: u(5)) {
                Image(systemName: "heart.fill").font(.system(size: u(19)))
                Text("\(Int(health.heartRate))")
            }
        }
    }
}

private struct HomeFront: View {
    @EnvironmentObject var store: WatchStore
    let tiles: [HomeTile]
    let open: (String) -> Void

    private var workouts: [WatchJSON]? { store.cache["workouts"] == nil ? nil : store.workouts }
    private var card: HomeCard {
        HomeLogic.card(active: store.active == nil ? nil : store.exercises, workouts: workouts, isToday: store.isToday)
    }

    var body: some View {
        HxCanvas { u in
            HStack(spacing: u(12)) {
                Image("Mark").renderingMode(.template).resizable().scaledToFit()
                    .frame(width: u(46)).foregroundStyle(HxTheme.mark)
                Text("Today").font(u.title(30))
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .at(u, 28, 18 + u.clockShift, 200, 44, alignment: .leading)

            let first = HomeLogic.workoutFirst(tiles)
            big(u).at(u, 14, first ? 86 : 254, 340, 172)
            HStack(spacing: u(9)) {
                ForEach(HomeLogic.shown(tiles), id: \.self) { tile(u, $0) }
            }
            .at(u, 14, first ? 268 : 86, 340, 160)
        }
    }

    // MARK: card

    private func big(_ u: HxScale) -> some View {
        let shape = RoundedRectangle(cornerRadius: u(38), style: .continuous)
        return ZStack(alignment: .topLeading) {
            switch card {
            case .live(let done, let total): live(u, done: done, total: total)
            case .today(let index): today(u, index)
            case .browse(let count): browse(u, count)
            case .noData: noData(u)
            }
        }
        .frame(width: u(340), height: u(172), alignment: .topLeading)
        .foregroundStyle(card == .noData ? Color.white : HxTheme.ink)
        .background(card == .noData ? HxTheme.tile : HxTheme.blue)
        .clipShape(shape)
        .contentShape(shape)
        .accessibilityElement(children: .combine)
        .holdable(edit: { open("edit:workout") }, tap: tapCard)
    }

    private func tapCard() {
        switch card {
        case .live: open("active")
        case .today(let index): open("start:" + (workouts?[index]["id"] as? String ?? ""))
        case .browse(let count): open(count == 0 ? "start:" : "workouts")
        case .noData: store.requestSync()
        }
    }

    private func play(_ u: HxScale) -> some View {
        Image(systemName: "play.fill").font(.system(size: u(23))).foregroundStyle(HxTheme.playGlyph)
            .frame(width: u(52), height: u(52)).background(HxTheme.ink, in: Circle())
            .at(u, 20, 107, 52, 52)
    }

    @ViewBuilder private func heading(_ u: HxScale, _ title: String, _ line: String) -> some View {
        VStack(alignment: .leading, spacing: u(2)) {
            Text(title).font(u.title(42)).lineLimit(1).minimumScaleFactor(u.fit(42, 0.6))
            Text(line).font(u.text(24, bold: false)).lineLimit(1).minimumScaleFactor(u.fit(24, 0.8))
        }
        // Lifts white text off the art; dark text needs none.
        .shadow(color: HxTheme.deepBlue.opacity(HxTheme.palette == nil ? 0.6 : 0), radius: u(4))
        .at(u, 24, 15, 214, 84, alignment: .topLeading)
    }

    @ViewBuilder private func today(_ u: HxScale, _ index: Int) -> some View {
        let routine = workouts?[index] ?? [:]
        let exercises = routine["exercises"] as? [WatchJSON] ?? []
        FigureArt(slug: exercises.first?["slug"] as? String)
            .at(u, 168, 2, 182, 182)
        heading(u, HxWatch.name(routine), exercises.count == 1 ? "1 exercise" : "\(exercises.count) exercises")
        play(u)
    }

    @ViewBuilder private func browse(_ u: HxScale, _ count: Int) -> some View {
        Image(systemName: "dumbbell.fill").font(.system(size: u(76))).foregroundStyle(HxTheme.ink.opacity(0.35))
            .at(u, 204, 46, 120, 100)
        heading(u, count == 0 ? "Free workout" : "Workouts",
                count == 0 ? "No routines yet" : count == 1 ? "1 routine" : "\(count) routines")
        play(u)
    }

    private func noData(_ u: HxScale) -> some View {
        VStack(spacing: u(8)) {
            Text("Open Herculex on your iPhone").font(u.title(30)).multilineTextAlignment(.center)
                .lineLimit(2).minimumScaleFactor(u.fit(30, 0.8))
            Text("Tap to sync").font(u.text(22, bold: false)).foregroundStyle(HxTheme.secondary)
        }
        .padding(.horizontal, u(20))
        .frame(width: u(340), height: u(172))
    }

    @ViewBuilder private func live(_ u: HxScale, done: Int, total: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: u(8)) {
            Text("\(done)").font(u.title(58)).monospacedDigit()
            Text(HomeLogic.setsCaption(total: total)).font(u.text(24))
        }
        .lineLimit(1)
        .at(u, 24, 12, 200, 70, alignment: .leading)
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let started = WatchProtocol.number(store.payload["startedAtEpochMs"]) / 1000
            VStack(alignment: .leading, spacing: 0) {
                Text(HomeLogic.clock(Int(context.date.timeIntervalSince1970 - started)))
                if store.layout.switches.heart { HomeHeart(u: u) }
            }
            .font(u.text(24)).monospacedDigit().lineLimit(1)
        }
        .at(u, 86, 96, 96, 66, alignment: .bottomLeading)
        columns(u).at(u, 184, 70, 136, 84, alignment: .bottomTrailing)
        play(u)
    }

    /// One column per exercise, one block per set, filled when done.
    private func columns(_ u: HxScale) -> some View {
        let rows = store.exercises.map { ($0["sets"] as? [WatchJSON] ?? []).map { $0["completed"] as? Bool == true } }
        let count = CGFloat(max(1, rows.count)), most = CGFloat(max(1, rows.map(\.count).max() ?? 1))
        let width = min(17, (136 - 5 * (count - 1)) / count)
        let height = min(16, (84 - 4 * (most - 1)) / most)
        return HStack(alignment: .bottom, spacing: u(min(5, width / 3))) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, sets in
                VStack(spacing: u(min(4, height / 3))) {
                    ForEach(Array(sets.enumerated().reversed()), id: \.offset) { _, done in
                        RoundedRectangle(cornerRadius: u(min(5, height / 3)), style: .continuous)
                            .fill(done ? HxTheme.ink : HxTheme.off)
                            .frame(width: u(width), height: u(height))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: tiles

    private func value(_ tile: HomeTile) -> TileValue? {
        switch tile {
        case .workout: return nil
        case .food: return HomeLogic.food(eaten: store.macroValue("calories"),
                                          goal: WatchProtocol.number(store.macros["calorie_goal"]))
        case .readiness: return HomeLogic.readiness(WatchProtocol.json(store.cache["cns"]))
        case .water: return HomeLogic.water(ml: store.macroValue("water_ml"),
                                            goal: WatchProtocol.number(store.macros["water_goal"]))
        case .fasting: return HomeLogic.fasting(store.fasting, now: WatchProtocol.now)
        case .heart: return HomeLogic.heart(average: store.summary.flatMap {
                WorkoutLogic.result(WatchProtocol.payload($0)).heart?.average })
        }
    }

    private func tile(_ u: HxScale, _ tile: HomeTile) -> some View {
        let style = HomeTileStyle.of(tile), value = value(tile)
        let shape = RoundedRectangle(cornerRadius: u(34), style: .continuous)
        return VStack(spacing: 0) {
            HxRing(u: u, width: 9, fraction: value?.fraction ?? 0, tint: style.tint, track: style.track) {
                Image(systemName: style.symbol).font(.system(size: u(24))).foregroundStyle(style.tint)
            }
            .frame(width: u(67), height: u(67))
            .padding(.top, u(9))
            Text(value?.text ?? "—").font(u.title(29)).monospacedDigit().lineLimit(1)
                .minimumScaleFactor(u.fit(29, 0.8)).padding(.top, u(9))
            ViewThatFits(in: .horizontal) {
                Text(style.unit).fixedSize()
                Text(style.short).fixedSize()
            }
            .font(u.text(22, bold: false)).tracking(-0.2).foregroundStyle(HxTheme.secondary)
            .padding(.horizontal, u(6))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(HxTheme.tile, in: shape)
        .contentShape(shape)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(style.name), \(value.map { "\($0.text) \($0.unit)" } ?? "no data")")
        .holdable(edit: { open("edit:" + tile.rawValue) }, tap: { open(style.route) })
    }
}

private extension View {
    /// Tap to open, hold to arrange. Not a Button: that would open the tile
    /// again when the finger lifts after a hold.
    func holdable(edit: @escaping () -> Void, tap: @escaping () -> Void) -> some View {
        onTapGesture(perform: tap)
            .onLongPressGesture(minimumDuration: 0.55) {
                WKInterfaceDevice.current().play(.click)
                edit()
            }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { tap() }
            .accessibilityAction(named: "Edit Home") { edit() }
    }
}
