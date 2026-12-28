import SwiftUI
import WatchKit
import UIKit
import UserNotifications

enum HxWatch {
    static let cyan = Color(red: 0.15, green: 0.82, blue: 0.93)
    static let blue = Color(red: 0.18, green: 0.36, blue: 0.8)
    static let orange = Color(red: 0.82, green: 0.4, blue: 0.24)
    static func name(_ object: WatchJSON) -> String { object["name"] as? String ?? "Exercise" }
    static func value(_ object: WatchJSON, _ key: String) -> String {
        WatchProtocol.number(object[key]).formatted(.number.precision(.fractionLength(0...1)))
    }
}

struct WatchHomeView: View {
    @EnvironmentObject var store: WatchStore
    @State private var path: [String]
    private let page: Int

    /// `path` and `page` are where the demo pictures start.
    init(path: [String] = [], page: Int = 0) {
        _path = State(initialValue: path)
        self.page = page
    }

    var body: some View {
        Group {
            if store.finishing {
                FinishFlow(keepTraining: {
                    path = store.active == nil ? [] : ["active", "set"]
                    store.finishing = false
                }, done: {
                    path = []
                    store.finishing = false
                })
            } else {
                home
            }
        }
        .onChange(of: store.discards) { _, _ in
            path = []
            store.finishing = false
            // After Home is back on screen, so the message is not lost with the flow.
            DispatchQueue.main.async { store.notice = "Workout discarded" }
        }
    }

    private var home: some View {
        NavigationStack(path: $path) {
            HomeScreen(page: page) { path.append($0) }
                .navigationDestination(for: String.self) { destination($0) }
                .onOpenURL { url in
                    guard url.scheme == "herculex" else { return }
                    path = [url.host ?? "nutrition"]
                }
                .alert("Herculex", isPresented: Binding(get: { store.notice != nil }, set: { if !$0 { store.notice = nil } })) {
                    Button("OK") { store.notice = nil }
                } message: { Text(store.notice ?? "") }
        }
    }

    /// Routes are also what the watch face pieces open (`herculex://<route>`).
    @ViewBuilder private func destination(_ route: String) -> some View {
        if route.hasPrefix("start:") {
            StartScreen(id: String(route.dropFirst(6))) { path = ["active", "set"] }
        } else {
            switch route {
            case "workouts": WorkoutsScreen { path.append($0) }
            case "active": StackScreen()
            case "set":
                let index = WorkoutLogic.currentExercise(store.exercises)
                SetScreen(exercise: index, set: WorkoutLogic.firstOpenSet(
                    store.exercises.indices.contains(index) ? store.exercises[index]["sets"] as? [WatchJSON] ?? [] : []))
            case "water": WatchQuickMacrosView(water: true)
            case "logfood": WatchQuickFoodView()
            case "rambler": WatchRamblerView()
            case "fasting": FastingScreen()
            case "cns": ReadinessScreen { path.append($0) }
            case "volume": MusclesScreen()
            case "music": NowPlayingView().ignoresSafeArea()
            case "summary":
                if let summary = store.summary { ResultScreen(session: summary) { path = [] } }
            case "settings": WatchSettingsView()
            default: WatchNutritionView()
            }
        }
    }
}

struct CrownNumber: View {
    let title: String
    @Binding var value: Double
    var step: Double = 1
    var maximum: Double = 9999
    var minimum: Double = 0
    var body: some View {
        VStack {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value.formatted(.number.precision(.fractionLength(0...2)))).font(.title3.monospacedDigit())
            HStack {
                Button { value = max(minimum, value - step) } label: { Image(systemName: "minus") }
                Button { value = min(maximum, value + step) } label: { Image(systemName: "plus") }
            }.buttonStyle(.bordered)
        }
        .focusable()
        .digitalCrownRotation($value, from: minimum, through: maximum, by: step,
                              sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true)
        .accessibilityLabel(title)
    }
}

struct WatchRestView: View {
    @EnvironmentObject var store: WatchStore
    @State private var seconds: Double = 90
    var body: some View {
        List {
            CrownNumber(title: "Rest · seconds", value: $seconds, step: 15, maximum: 600, minimum: 15)
            Button("Start rest") { store.startRest(seconds: Int(seconds)) }
            Button("Cancel rest") { store.cancelRest() }
        }.navigationTitle("Rest")
    }
}

struct WatchNutritionView: View {
    @EnvironmentObject var store: WatchStore
    var body: some View {
        List {
            ForEach([("Calories", "calories", "calorie_goal"), ("Protein", "protein", "protein_goal"), ("Carbs", "carbs", "carbs_goal"), ("Fat", "fats", "fat_goal"), ("Water · ml", "water_ml", "water_goal")], id: \.0) { title, key, goal in
                NavigationLink { WatchNutrientTrendView(nutrient: key) } label: {
                    VStack(alignment: .leading) {
                        Text(title).font(.caption)
                        Text("\(Int(store.macroValue(key))) / \(HxWatch.value(store.macros, goal))").font(.headline)
                        ProgressView(value: min(1, store.macroValue(key) / max(1, WatchProtocol.number(store.macros[goal]))))
                    }
                }
            }
            NavigationLink("Log food or recipe") { WatchQuickFoodView() }
            NavigationLink("Quick calories & macros") { WatchQuickMacrosView(water: false) }
            NavigationLink("Add water") { WatchQuickMacrosView(water: true) }
            NavigationLink("Rambler · voice or text") { WatchRamblerView() }
        }.navigationTitle("Nutrition")
    }
}

struct WatchQuickMacrosView: View {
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
                                ["kind": "food", "calories": Int(amount), "protein": Int(protein), "carbs": Int(carbs), "fats": Int(fats)])
            }
        }.navigationTitle(water ? "Water" : "Quick add")
    }
}

struct WatchQuickFoodView: View {
    @EnvironmentObject var store: WatchStore
    @State private var category = "suggested"
    var body: some View {
        List {
            Picker("Show", selection: $category) {
                Text("Suggested").tag("suggested"); Text("Recent").tag("recent"); Text("Recipes").tag("recipes")
            }
            let items = store.quickadd[category] as? [WatchJSON] ?? []
            if items.isEmpty { Text("No items cached. Sync with iPhone.").font(.footnote) }
            ForEach(Array(items.enumerated()), id: \.offset) { _, food in
                NavigationLink { WatchFoodPortionView(food: food) } label: {
                    VStack(alignment: .leading) {
                        Text(HxWatch.name(food))
                        Text("\(HxWatch.value(food, "kcal")) kcal · \(food["portionLabel"] as? String ?? "portion")").font(.caption2)
                    }
                }
            }
        }.navigationTitle("Food")
    }
}

struct WatchFoodPortionView: View {
    @EnvironmentObject var store: WatchStore
    let food: WatchJSON
    @State private var multiplier: Double = 1
    @State private var meal = "snack"
    var body: some View {
        List {
            Text(HxWatch.name(food))
            CrownNumber(title: "Portions", value: $multiplier, step: 0.25, maximum: 50, minimum: 0.25)
            Picker("Meal", selection: $meal) {
                ForEach(Array((store.quickadd["mealSlots"] as? [WatchJSON] ?? []).enumerated()), id: \.offset) { _, slot in
                    Text(slot["label"] as? String ?? "Meal").tag(slot["key"] as? String ?? "snack")
                }
            }
            Text("\(Int(WatchProtocol.number(food["kcal"]) * multiplier)) kcal").foregroundStyle(HxWatch.cyan)
            Button("Log food") {
                var values: WatchJSON = ["mealKey": meal, "foodId": food["foodId"] ?? 0,
                                         "portionAmount": WatchProtocol.number(food["portionAmount"]) * multiplier,
                                         "portionUnit": food["portionUnit"] ?? "g"]
                if let recipe = food["recipeId"] { values["recipeId"] = recipe; values["portionAmount"] = multiplier }
                store.command("quickaddCommand", values: values)
            }
        }.onAppear { meal = food["lastMealKey"] as? String ?? (store.quickadd["mealSlots"] as? [WatchJSON])?.first?["key"] as? String ?? "snack" }
    }
}

struct WatchRamblerView: View {
    @EnvironmentObject var store: WatchStore
    @State private var text = ""
    @State private var meal = "lunch"
    var body: some View {
        List {
            Text("Describe your food").font(.headline)
            TextField("Type or dictate", text: $text)
            Text("Use the microphone in the text input to dictate.").font(.caption2).foregroundStyle(.secondary)
            Picker("Meal", selection: $meal) {
                ForEach(["breakfast", "lunch", "dinner", "snack"], id: \.self) { Text($0.capitalized).tag($0) }
            }
            Button("Send to Rambler") {
                store.command("ramblerCommand", values: ["text": text, "mealKey": meal]); text = ""
            }.disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Text("Saved requests wait for iPhone. AI analysis needs internet.").font(.caption2).foregroundStyle(.secondary)
        }.navigationTitle("Rambler")
    }
}

struct WatchNutrientTrendView: View {
    @EnvironmentObject var store: WatchStore
    let nutrient: String
    var body: some View {
        List {
            ForEach(Array(WatchProtocol.array(store.macros["nutrient_trends_json"]).enumerated()), id: \.offset) { _, day in
                HStack {
                    Text(day["day"] as? String ?? day["date"] as? String ?? "")
                    Spacer(); Text(HxWatch.value(day, nutrient == "water_ml" ? "water" : nutrient))
                }.font(.caption)
            }
        }.navigationTitle(nutrient.capitalized)
    }
}

struct WatchSettingsView: View {
    @EnvironmentObject var store: WatchStore
    var body: some View {
        List {
            Text(store.status).font(.caption2)
            Button("Sync with iPhone") { store.requestSync() }
            Button("Enable rest alerts") { UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in } }
            Text("Apple Health access can be changed in Settings → Health. Manual workout logging works without it.").font(.caption2)
        }.navigationTitle("Settings")
    }
}
