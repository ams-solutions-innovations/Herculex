// Today's food as a ring and three bars, and the week of one of them.
import SwiftUI
import WatchKit

struct FoodScreen: View {
    @EnvironmentObject var store: WatchStore
    let open: (String) -> Void

    var body: some View {
        let eaten = store.macroValue("calories")
        let goal = WatchProtocol.number(store.macros["calorie_goal"])
        let energy = HomeLogic.food(eaten: eaten, goal: goal)
        HxCanvas { u in
            HxTitle(u: u, text: "Food", x: 100)
            if let energy = energy {
                HxRing(u: u, width: 20, fraction: energy.fraction, tint: HxTheme.food, track: HxTheme.track(HxTheme.food, classic: 0x173A28)) {
                    VStack(spacing: u(2)) {
                        Text(energy.text).font(u.title(44)).monospacedDigit().lineLimit(1).minimumScaleFactor(u.fit(44, 0.7))
                        Text("kcal left").font(u.text(22, bold: false)).foregroundStyle(HxTheme.secondary).lineLimit(1)
                    }
                    .padding(.horizontal, u(24))
                }
                .accessibilityElement(children: .combine)
                .at(u, 14, 92 + u.clockShift, 186, 186)
                Button { open("week") } label: { bars(u) }
                    .buttonStyle(.plain)
                    .accessibilityHint("Shows the week")
                    .at(u, 214, 96 + u.clockShift, 138, 180)
                Text("\(Int(eaten.rounded()).formatted()) of \(Int(goal.rounded()).formatted()) kcal eaten")
                    .font(u.text(23, bold: false)).foregroundStyle(HxTheme.secondary).lineLimit(1).minimumScaleFactor(u.fit(23, 0.8))
                    .at(u, 14, 298, 340, 34)
            } else {
                PhoneNeeded(u: u).at(u, 30, 110, 308, 200)
            }
            Button { open("water") } label: {
                Image(systemName: "drop.fill").font(.system(size: u(36))).foregroundStyle(HxTheme.water)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(HxTheme.track(HxTheme.water, classic: 0x12305A), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Water")
            .at(u, 14, 346, 84, 84)
            HxWideButton(u: u, title: "Log food", fill: HxTheme.green, ink: HxTheme.hex(0x04140A)) { open("logfood") }
                .at(u, 108, 346, 246, 84)
        }
    }

    private func bars(_ u: HxScale) -> some View {
        VStack(spacing: u(14)) {
            bar(u, .protein, HxTheme.repBlue)
            bar(u, .carbs, HxTheme.hex(0x34C759))
            bar(u, .fats, HxTheme.yellow)
        }
        .contentShape(Rectangle())
    }

    private func bar(_ u: HxScale, _ nutrient: Nutrient, _ tint: Color) -> some View {
        let value = store.macroValue(nutrient.key)
        let fill = FoodLogic.share(value, of: WatchProtocol.number(store.macros[nutrient.goalKey]))
        return VStack(spacing: u(6)) {
            HStack(alignment: .firstTextBaseline, spacing: u(4)) {
                Text(nutrient.amount(value)).font(u.title(30)).monospacedDigit().lineLimit(1)
                Spacer(minLength: 0)
                Text(nutrient.title).font(u.text(22, bold: false)).foregroundStyle(HxTheme.secondary).lineLimit(1)
                    .minimumScaleFactor(u.fit(22, 0.8))
            }
            HxBar(fraction: fill, tint: tint).frame(height: u(10))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(nutrient.title) \(nutrient.amount(value)) grams")
    }
}

/// A thin bar. At zero it is empty.
struct HxBar: View {
    /// Redraws on a colour change: with equal inputs it would keep the old one.
    let palette = HxTheme.palette
    let fraction: Double
    let tint: Color
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(HxTheme.button)
                if fraction > 0 {
                    Capsule().fill(tint).frame(width: max(geometry.size.height, geometry.size.width * min(1, fraction)))
                }
            }
        }
    }
}

/// Seven days of one nutrient against its goal. The others are a scroll away.
struct FoodWeekScreen: View {
    @EnvironmentObject var store: WatchStore
    @State private var nutrient = Nutrient.protein

    var body: some View {
        let u = HxScale(size: WKInterfaceDevice.current().screenBounds.size)
        let value = store.macroValue(nutrient.key)
        let goal = WatchProtocol.number(store.macros[nutrient.goalKey])
        // A goal of 0 is still a week of food, only without a goal line.
        let week = FoodLogic.week(WatchProtocol.array(store.macros["nutrient_trends_json"]), nutrient,
                                  today: WatchProtocol.day(), todayValue: value, goal: goal)
        ScrollViewReader { scroll in
            ScrollView {
                VStack(spacing: u(10)) {
                    board(u, week, value: value, goal: goal)
                        .frame(width: u(368), height: u(448), alignment: .topLeading).id("top")
                    if let week = week { days(u, week) }
                    ForEach(Nutrient.allCases.filter { $0 != nutrient }, id: \.self) { other in
                        Button {
                            nutrient = other
                            scroll.scrollTo("top", anchor: .top)
                        } label: {
                            Text(other.title).font(u.title(28))
                                .frame(width: u(340), height: u(76))
                                .background(HxTheme.tile, in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, u(16))
            }
            .ignoresSafeArea()
            .hxSharpTop()
        }
    }

    /// The bars' numbers, day by day.
    private func days(_ u: HxScale, _ week: FoodWeek) -> some View {
        VStack(spacing: u(6)) {
            ForEach(Array(week.days.enumerated()), id: \.offset) { _, day in
                HStack {
                    Text(day.name).foregroundStyle(day.today ? Color.white : HxTheme.muted)
                    Spacer()
                    Text("\(day.amount) \(nutrient.unit)").monospacedDigit()
                }
                .font(u.text(24)).lineLimit(1)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, u(30))
        .padding(.bottom, u(10))
    }

    private func board(_ u: HxScale, _ week: FoodWeek?, value: Double, goal: Double) -> some View {
        ZStack(alignment: .topLeading) {
            HxTitle(u: u, text: nutrient.title, x: 90, width: 180)
            if let week = week {
                total(u, value: value, goal: goal).at(u, 24, 86 + u.clockShift, 320, 76, alignment: .leading)
                chart(u, week, goal: goal)
            } else {
                PhoneNeeded(u: u).at(u, 30, 150, 308, 180)
            }
        }
    }

    private func total(_ u: HxScale, value: Double, goal: Double) -> some View {
        let big = Text(nutrient.amount(value)).font(u.title(68)).monospacedDigit()
        let rest = Text(goal > 0 ? "of \(nutrient.amount(goal)) \(nutrient.unit) today" : "\(nutrient.unit) today").font(u.text(24, bold: false))
            .foregroundStyle(HxTheme.secondary)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: u(8)) { big.lineLimit(1); rest.lineLimit(1) }
            VStack(alignment: .leading, spacing: 0) {
                Text(nutrient.amount(value)).font(u.title(46)).monospacedDigit().lineLimit(1)
                rest.lineLimit(1).minimumScaleFactor(u.fit(24, 0.8))
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// The bars stand on 390 and are at most 190 tall, as in the design.
    @ViewBuilder private func chart(_ u: HxScale, _ week: FoodWeek, goal: Double) -> some View {
        if let line = week.goalHeight {
            let y = 390 - 190 * line
            Path { path in
                path.move(to: CGPoint(x: u(18), y: u(y)))
                path.addLine(to: CGPoint(x: u(350), y: u(y)))
            }
            .stroke(HxTheme.classic(0x52617A, or: HxTheme.dim), style: StrokeStyle(lineWidth: u(2), dash: [u(8), u(6)]))
            Text("goal \(nutrient.amount(goal))").font(u.text(22, bold: false)).foregroundStyle(HxTheme.muted)
                .lineLimit(1).at(u, 190, y - 32, 158, 28, alignment: .trailing)
        }
        HStack(alignment: .bottom, spacing: u(8)) {
            ForEach(Array(week.days.enumerated()), id: \.offset) { _, day in
                VStack(spacing: u(6)) {
                    RoundedRectangle(cornerRadius: u(12), style: .continuous)
                        .fill(day.today ? HxTheme.repBlue : HxTheme.classic(0x2B374E, or: HxTheme.button))
                        .frame(height: u(190 * day.height))
                    Text(day.label).font(u.text(22)).foregroundStyle(day.today ? Color.white : HxTheme.muted)
                        .frame(height: u(28))
                }
                .frame(maxWidth: .infinity)
            }
        }
        .at(u, 18, 200, 332, 224, alignment: .bottom)
        .accessibilityHidden(true)
    }
}
