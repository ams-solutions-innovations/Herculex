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
    @State private var path: [String] = []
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
            List {
                Button { store.requestSync() } label: {
                    Label { Text(store.status).font(.caption2) } icon: { Image(systemName: "arrow.triangle.2.circlepath") }
                }
                if store.active != nil { tile("Active workout", icon: "figure.strengthtraining.traditional", route: "active", color: .green) }
                tile("Workouts", icon: "dumbbell.fill", route: "workouts", color: HxWatch.blue)
                tile("Nutrition", icon: "fork.knife", route: "nutrition", color: HxWatch.orange)
                tile("Fasting", icon: "timer", route: "fasting", color: .purple)
                tile("CNS readiness", icon: "heart.fill", route: "cns", color: .green)
                tile("Weekly volume", icon: "chart.bar.fill", route: "volume", color: HxWatch.blue)
                tile("Rambler", icon: "mic.fill", route: "rambler", color: HxWatch.orange)
                tile("Now Playing", icon: "music.note", route: "music", color: .pink)
                if store.summary != nil { tile("Last workout", icon: "checkmark.circle", route: "summary", color: .green) }
                NavigationLink("Settings") { WatchSettingsView() }
            }
            .navigationTitle("Herculex")
            .navigationDestination(for: String.self) { route in
                switch route {
                case "workouts": WatchWorkoutsView()
                case "active": StackScreen()
                case "set":
                    let index = WorkoutLogic.currentExercise(store.exercises)
                    SetScreen(exercise: index, set: WorkoutLogic.firstOpenSet(
                        store.exercises.indices.contains(index) ? store.exercises[index]["sets"] as? [WatchJSON] ?? [] : []))
                case "nutrition": WatchNutritionView()
                case "fasting": WatchFastingView()
                case "cns": WatchCnsView()
                case "volume": WatchVolumeView()
                case "rambler": WatchRamblerView()
                case "music": NowPlayingView().ignoresSafeArea()
                case "summary":
                    if let summary = store.summary { ResultScreen(session: summary) { path = [] } }
                default: WatchNutritionView()
                }
            }
            .onOpenURL { url in
                guard url.scheme == "herculex" else { return }
                path = [url.host ?? "nutrition"]
            }
            .alert("Herculex", isPresented: Binding(get: { store.notice != nil }, set: { if !$0 { store.notice = nil } })) {
                Button("OK") { store.notice = nil }
            } message: { Text(store.notice ?? "") }
        }
    }
    private func tile(_ title: String, icon: String, route: String, color: Color) -> some View {
        NavigationLink(value: route) {
            Label(title, systemImage: icon).font(.headline).padding(.vertical, 8)
        }.listRowBackground(RoundedRectangle(cornerRadius: 22).fill(color.gradient))
    }
}

struct WatchWorkoutsView: View {
    @EnvironmentObject var store: WatchStore
    @State private var folder = "All"
    var body: some View {
        List {
            if store.active != nil { NavigationLink("Resume workout") { StackScreen() } }
            NavigationLink { WatchStartWorkoutView(template: nil) } label: { Label("Free workout", systemImage: "plus") }
            if store.workouts.isEmpty { Text("Open Herculex on iPhone and sync your routines.").font(.footnote) }
            let folders = Array(Set(store.workouts.compactMap { $0["folderName"] as? String })).sorted()
            if !folders.isEmpty {
                Picker("Folder", selection: $folder) {
                    Text("All").tag("All")
                    ForEach(folders, id: \.self) { Text($0).tag($0) }
                }
            }
            ForEach(Array(store.workouts.filter { folder == "All" || $0["folderName"] as? String == folder }.enumerated()), id: \.offset) { _, template in
                NavigationLink { WatchStartWorkoutView(template: template) } label: {
                    VStack(alignment: .leading) {
                        if store.isToday(template) { Text("TODAY").font(.caption2).foregroundStyle(HxWatch.cyan) }
                        Text(HxWatch.name(template))
                        if let folderName = template["folderName"] as? String { Text(folderName).font(.caption2).foregroundStyle(.secondary) }
                        Text("\((template["exercises"] as? [WatchJSON] ?? []).count) exercises").font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }.navigationTitle("Workouts")
    }
}

struct WatchStartWorkoutView: View {
    @EnvironmentObject var store: WatchStore
    let template: WatchJSON?
    var body: some View {
        List {
            Text(template.map(HxWatch.name) ?? "Free workout").font(.headline)
            ForEach(Array((template?["exercises"] as? [WatchJSON] ?? []).enumerated()), id: \.offset) { _, exercise in
                VStack(alignment: .leading) {
                    Text(HxWatch.name(exercise))
                    Text("\(WatchProtocol.int(exercise["targetSets"])) sets").font(.caption2).foregroundStyle(.secondary)
                }
            }
            if store.active == nil {
                Button("Start workout") {
                    store.start(template)
                    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
                }.tint(.green)
            }
            if store.active != nil { NavigationLink("Open workout") { StackScreen() } }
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

struct WatchFastingView: View {
    @EnvironmentObject var store: WatchStore
    @State private var hours: Double = 16
    @State private var stop = false
    var body: some View {
        List {
            if store.fasting["hasActiveFast"] as? Bool == true {
                let start = Date(timeIntervalSince1970: WatchProtocol.number(store.fasting["startedAtEpochMs"]) / 1000)
                Text(start, style: .timer).font(.title2.monospacedDigit()).foregroundStyle(.purple)
                Text("Goal · \(Int(WatchProtocol.number(store.fasting["targetSeconds"]) / 3600))h")
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    let elapsed = Int(context.date.timeIntervalSince(start) / 3600)
                    let stages = WatchProtocol.array(loadStages())
                    if let stage = stages.last(where: { WatchProtocol.int($0["hour"]) <= elapsed }) {
                        Text(stage["stageName"] as? String ?? "Fasting").font(.headline)
                        Text(stage["shortMessage"] as? String ?? "").font(.caption2)
                    }
                }
                Button("End fast") { stop = true }.tint(.orange)
            } else {
                CrownNumber(title: "Goal · hours", value: $hours, maximum: 72, minimum: 1)
                Button("Start fast") { store.toggleFast(hours: Int(hours)) }.tint(.purple)
                if let next = store.fasting["nextFastEpochMs"] as? NSNumber {
                    Text("Next: " + Date(timeIntervalSince1970: next.doubleValue / 1000).formatted()).font(.caption2)
                }
                let duration = WatchProtocol.int(store.fasting["lastFastDurationSeconds"])
                if duration > 0 { Text("Last fast · \(duration / 3600)h \(duration / 60 % 60)m").font(.caption2) }
            }
        }.navigationTitle("Fasting")
            .confirmationDialog("End this fast?", isPresented: $stop) { Button("End fast") { store.toggleFast(hours: Int(hours)) } }
    }
    private func loadStages() -> String {
        guard let url = Bundle.main.url(forResource: "fasting_stages", withExtension: "json"), let data = try? Data(contentsOf: url) else { return "[]" }
        return String(data: data, encoding: .utf8) ?? "[]"
    }
}

struct WatchCnsView: View {
    @EnvironmentObject var store: WatchStore
    var body: some View {
        let cns = WatchProtocol.json(store.cache["cns"])
        VStack(spacing: 12) {
            Image(systemName: "heart.fill").foregroundStyle(.green)
            Text("\(HxWatch.value(cns, "readiness_pct"))%").font(.largeTitle)
            Text(cns["status"] as? String ?? "Sync with iPhone").font(.headline)
            Text("CNS readiness").font(.caption2).foregroundStyle(.secondary)
        }.navigationTitle("CNS")
    }
}

struct WatchVolumeView: View {
    @EnvironmentObject var store: WatchStore
    var body: some View {
        List {
            Text("\(HxWatch.value(store.macros, "weekly_tonnage")) kg").font(.title3)
            Text("\(HxWatch.value(store.macros, "weekly_sets")) sets this week")
            ForEach(Array(WatchProtocol.array(store.macros["weekly_volume_json"]).enumerated()), id: \.offset) { _, row in
                VStack(alignment: .leading) {
                    Text(row["label"] as? String ?? row["muscle"] as? String ?? row["name"] as? String ?? "Volume")
                    Text("\(HxWatch.value(row, "sets")) sets · \(HxWatch.value(row, "tonnage")) kg").font(.caption2)
                }
            }
        }.navigationTitle("Weekly volume")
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
