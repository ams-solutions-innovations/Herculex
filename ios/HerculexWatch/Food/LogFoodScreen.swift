// Log food: say it, pick something eaten before, or type the numbers.
import SwiftUI
import WatchKit

struct LogFoodScreen: View {
    @EnvironmentObject var store: WatchStore
    @State private var category: String?
    @State private var added: (row: String, meal: String)?
    let open: (String) -> Void

    private static let categories = [("recent", "Recent"), ("suggested", "Suggested"), ("recipes", "Recipes")]

    /// Recent first, as the Home tile says; suggestions until there is one.
    private var shown: String {
        category ?? ((store.quickadd["recent"] as? [WatchJSON] ?? []).isEmpty ? "suggested" : "recent")
    }

    var body: some View {
        let u = HxScale(size: WKInterfaceDevice.current().screenBounds.size)
        let items = store.quickadd[shown] as? [WatchJSON] ?? []
        ScrollView {
            VStack(spacing: u(10)) {
                rambler(u)
                chips(u)
                ForEach(FoodLogic.rows(items)) { row(u, $0.id, $0.food) }
                if store.cache["quickadd"] == nil {
                    note(u, "Open Herculex on your iPhone")
                } else if items.isEmpty {
                    note(u, "Nothing here yet")
                }
                Button { open("quick") } label: {
                    Text("Calories by hand").font(u.title(28)).lineLimit(1).minimumScaleFactor(u.fit(28, 0.8))
                        .frame(maxWidth: .infinity, minHeight: u(80))
                        .background(HxTheme.button, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, u(12))
        }
        .navigationTitle("Log food")
    }

    private func note(_ u: HxScale, _ text: String) -> some View {
        Text(text).font(u.text(24, bold: false)).foregroundStyle(HxTheme.secondary)
            .multilineTextAlignment(.center).padding(.vertical, u(16))
    }

    private func rambler(_ u: HxScale) -> some View {
        let shape = RoundedRectangle(cornerRadius: u(36), style: .continuous)
        let ink = HxTheme.hex(0x1C1000)
        return Button { open("rambler") } label: {
            HStack(spacing: u(10)) {
                Image(systemName: "mic.fill").font(.system(size: u(32))).foregroundStyle(HxTheme.amber)
                    .frame(width: u(66), height: u(66)).background(ink, in: Circle())
                VStack(alignment: .leading, spacing: 0) {
                    Text("Rambler").font(u.title(30)).lineLimit(1)
                    Text("Say what you ate").font(u.text(22)).lineLimit(1).minimumScaleFactor(u.fit(22, 0.8))
                }
                .foregroundStyle(ink)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, u(12))
            .frame(maxWidth: .infinity, minHeight: u(104))
            .background(HxTheme.amber, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func chips(_ u: HxScale) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: u(8)) {
                ForEach(Self.categories, id: \.0) { key, label in
                    Button { category = key; added = nil } label: {
                        Text(label).font(u.text(22)).lineLimit(1)
                            .padding(.horizontal, u(20)).frame(minHeight: u(52))
                            .background(shown == key ? HxTheme.deepBlue : HxTheme.tile, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(shown == key ? .isSelected : [])
                }
            }
        }
    }

    private var slots: [MealChoice] { FoodLogic.slots(store.quickadd) }

    private func label(of meal: String) -> String { slots.first { $0.key == meal }?.label ?? meal.capitalized }

    /// Tap the name to choose the portion and meal; tap + to log one as it is.
    private func row(_ u: HxScale, _ id: String, _ food: WatchJSON) -> some View {
        let done = added?.row == id
        return HStack(spacing: u(6)) {
            NavigationLink {
                PortionScreen(food: food) { confirm(id, meal: $0) }
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text(HxWatch.name(food)).font(u.title(27)).lineLimit(1).minimumScaleFactor(u.fit(27, 0.85))
                    Text(done ? "Added to \(added?.meal ?? "")" : FoodLogic.line(food)).font(u.text(22, bold: false))
                        .foregroundStyle(done ? HxTheme.green : HxTheme.secondary).lineLimit(1).minimumScaleFactor(u.fit(22, 0.8))
                }
                .frame(maxWidth: .infinity, minHeight: u(96), alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button {
                let meal = FoodLogic.meal(for: food, at: Date(), slots: slots.map(\.key))
                if store.command("quickaddCommand", values: FoodLogic.quickAdd(food, portions: 1, meal: meal), quiet: true) {
                    confirm(id, meal: meal)
                }
            } label: {
                Image(systemName: done ? "checkmark" : "plus").font(.system(size: u(24), weight: .bold))
                    .foregroundStyle(HxTheme.green)
                    .frame(width: u(56), height: u(56)).background(HxTheme.hex(0x173A28), in: Circle())
                    .frame(width: u(72), height: u(96)).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add \(HxWatch.name(food))")
        }
        .padding(.leading, u(22)).padding(.trailing, u(8))
        .background(HxTheme.tile, in: RoundedRectangle(cornerRadius: u(34), style: .continuous))
    }

    private func confirm(_ id: String, meal: String) {
        added = (id, label(of: meal).lowercased())
        Task {
            try? await Task.sleep(for: .seconds(3))
            if added?.row == id { added = nil }
        }
    }
}

/// How much of it, and which meal.
struct PortionScreen: View {
    @EnvironmentObject var store: WatchStore
    @Environment(\.dismiss) private var dismiss
    @State private var portions = 1.0
    @State private var meal = ""
    @State private var choosing = false
    /// The food it was opened with: a sync that reorders the list cannot swap it.
    @State private var food: WatchJSON
    let done: (String) -> Void

    init(food: WatchJSON, done: @escaping (String) -> Void) {
        _food = State(initialValue: food)
        self.done = done
    }

    private var slots: [MealChoice] { FoodLogic.slots(store.quickadd) }

    var body: some View {
        HxCanvas { u in
            HxTitle(u: u, text: "Portion", x: 90, width: 180)
            Text(HxWatch.name(food)).font(u.title(28)).lineLimit(1).minimumScaleFactor(u.fit(28, 0.7))
                .at(u, 20, 82 + u.clockShift, 328, 36)
            HxArrow(u: u, symbol: "minus", label: "Smaller") { step(-0.25) }.at(u, 20, 150, 58, 70)
            VStack(spacing: 0) {
                Text(portions.formatted(.number.precision(.fractionLength(0...2)))).font(u.title(80))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(u.fit(80, 0.6))
                Text(portions == 1 ? "portion" : "portions").font(u.text(22, bold: false))
                    .foregroundStyle(HxTheme.secondary)
            }
            .accessibilityElement(children: .combine)
            .at(u, 84, 128, 200, 118)
            HxArrow(u: u, symbol: "plus", label: "Bigger") { step(0.25) }.at(u, 290, 150, 58, 70)
            Text("\(Int((WatchProtocol.number(food["kcal"]) * portions).rounded())) kcal").font(u.title(30))
                .foregroundStyle(HxTheme.green).lineLimit(1)
                .at(u, 20, 252, 328, 36)
            Button { choosing = true } label: {
                HStack(spacing: u(8)) {
                    Text(slots.first { $0.key == meal }?.label ?? "Meal").font(u.text(24)).lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: u(18), weight: .bold))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(HxTheme.button, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Changes the meal")
            .at(u, 74, 294, 220, 54)
            HxWideButton(u: u, title: "Log food", fill: HxTheme.green, ink: HxTheme.hex(0x04140A), size: 30) {
                let values = FoodLogic.quickAdd(food, portions: portions, meal: meal)
                if store.command("quickaddCommand", values: values, quiet: true) {
                    done(meal)
                    dismiss()
                }
            }
            .at(u, 30, 356, 308, 76)
        }
        .focusable()
        .digitalCrownRotation($portions, from: 0.25, through: 50, by: 0.25, sensitivity: .low,
                              isContinuous: false, isHapticFeedbackEnabled: true)
        .confirmationDialog("Meal", isPresented: $choosing) {
            ForEach(slots, id: \.key) { slot in Button(slot.label) { meal = slot.key } }
        }
        .onAppear {
            if meal.isEmpty { meal = FoodLogic.meal(for: food, at: Date(), slots: slots.map(\.key)) }
        }
    }

    private func step(_ delta: Double) { portions = min(50, max(0.25, portions + delta)) }
}

/// Numbers typed by hand: calories and macros, or another amount of water.
struct QuickEntryScreen: View {
    @EnvironmentObject var store: WatchStore
    let water: Bool
    @State private var amount: Double = 250
    @State private var protein: Double = 0
    @State private var carbs: Double = 0
    @State private var fats: Double = 0

    var body: some View {
        List {
            CrownNumber(title: water ? "Water · ml" : "Calories · kcal", value: $amount, step: water ? 50 : 10)
            if !water {
                CrownNumber(title: "Protein · g", value: $protein)
                CrownNumber(title: "Carbs · g", value: $carbs)
                CrownNumber(title: "Fat · g", value: $fats)
            }
            Button("Save") {
                store.command("macroCommand", values: water ? ["kind": "water", "waterMl": Int(amount)] :
                                ["kind": "food", "calories": Int(amount), "protein": Int(protein),
                                 "carbs": Int(carbs), "fats": Int(fats)])
            }
        }.navigationTitle(water ? "Water" : "Calories")
    }
}
