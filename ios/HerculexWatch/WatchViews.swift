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
                    path = store.active == nil ? [] : HomeLogic.startedPath(exercises: store.exercises.count)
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
            StartScreen(id: String(route.dropFirst(6))) {
                path = HomeLogic.startedPath(exercises: store.exercises.count)
            }
        } else if route.hasPrefix("edit:") {
            EditHomeScreen(selected: String(route.dropFirst(5))) { path.append($0) }
        } else {
            switch route {
            case "colours": WatchColoursScreen()
            case "workouts": WorkoutsScreen { path.append($0) }
            case "active": StackScreen()
            case "set":
                let index = WorkoutLogic.currentExercise(store.exercises, rotating: store.training.supersetScroll)
                SetScreen(exercise: index, set: WorkoutLogic.firstOpenSet(
                    store.exercises.indices.contains(index) ? store.exercises[index]["sets"] as? [WatchJSON] ?? [] : []))
            case "week": FoodWeekScreen()
            case "water": WaterScreen { path.append($0) }
            case "water:other": QuickEntryScreen(water: true)
            case "logfood": LogFoodScreen { path.append($0) }
            case "quick": QuickEntryScreen(water: false)
            case "rambler": RamblerScreen()
            case "fasting": FastingScreen()
            case "cns": ReadinessScreen { path.append($0) }
            case "volume": MusclesScreen()
            case "music": NowPlayingView().ignoresSafeArea()
            case "summary":
                if let summary = store.summary { ResultScreen(session: summary) { path = [] } }
                else { Text("No finished workout yet").multilineTextAlignment(.center).padding() }
            case "settings": WatchSettingsView()
            default: FoodScreen { path.append($0) }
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
            Button("Start rest") { store.startRest(seconds: Int(seconds), byHand: true) }
            Button("Cancel rest") { store.skipRest() }
        }.navigationTitle("Rest")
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
