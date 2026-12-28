// Debug builds only: `-demo <screen>` opens one screen with a sample Push A
// workout, for pictures in the simulator. Release builds contain none of it.
#if DEBUG
import SwiftUI

enum WatchDemo {
    static var screen: String? { UserDefaults.standard.string(forKey: "demo") }

    private static func exercise(_ name: String, _ equipment: String, sets: Int, kg: Double, reps: Int,
                                 last: (Double, Int)?, best: Double, done: Int = 0, metric: String = "weight_reps") -> WatchJSON {
        var template: WatchJSON = ["name": name, "equipment": equipment, "loggingMetric": metric, "restSeconds": 90]
        if let last = last { template["lastWeight"] = last.0; template["lastReps"] = last.1 }
        if best > 0 { template["bestOneRepMaxKg"] = best }
        let rows: [WatchJSON] = (0..<sets).map { index in
            let complete = index < done
            return ["wireId": "demo_\(name)_\(index)", "setIndex": index + 1, "weight": complete ? kg : 0,
                    "reps": complete ? reps : 0, "completed": complete, "setType": "standard",
                    "targetWeightKg": kg, "targetReps": reps]
        }
        return ["wireId": "demo_\(name)", "template": template, "sets": rows]
    }

    private static var exercises: [WatchJSON] {
        [exercise("Incline dumbbell press", "dumbbell", sets: 4, kg: 30, reps: 10, last: (30, 9), best: 40, done: 2),
         exercise("Barbell bench press", "barbell", sets: 4, kg: 85, reps: 8, last: (80, 7), best: 98),
         exercise("Cable fly", "cable", sets: 3, kg: 17.5, reps: 12, last: (15, 12), best: 26),
         exercise("Cable lateral raise", "cable", sets: 3, kg: 7.5, reps: 15, last: (7.5, 14), best: 14),
         exercise("Weighted dips", "plate", sets: 3, kg: 102.25, reps: 10, last: (100, 9), best: 100),
         exercise("Triceps pushdown", "cable", sets: 2, kg: 0, reps: 0, last: nil, best: 0),
         exercise("Plank", "body", sets: 3, kg: 0, reps: 0, last: nil, best: 0, metric: "time")]
    }

    private static var longExercises: [WatchJSON] {
        (0..<6).map { exercise("Lift \($0 + 1)", "barbell", sets: 4, kg: 60, reps: 8, last: nil, best: 0,
                               done: $0 < 5 ? 4 : 0) }
    }

    /// Fills the store in memory with the sample workout.
    static func load(into store: WatchStore) {
        let started = WatchProtocol.now - 1_450_000
        let template: WatchJSON = ["name": "Push A", "routineId": 1]
        let body: WatchJSON = ["template": template, "startedAtEpochMs": started, "exercises": exercises]
        store.active = WatchProtocol.envelope(entity: "active_workout", id: "demo", revision: 1, payload: body)
        let shelf: [(String, String, String)] = [
            ("Incline dumbbell press", "incline-dumbbell-press", "Chest"), ("Overhead press", "overhead-press", "Shoulders"),
            ("Machine press", "incline-press-machine", "Chest"), ("Pec deck", "pec-deck", "Chest"),
            ("Dumbbell bench press", "dumbbell-bench-press", "Chest"), ("Barbell row", "barbell-row", "Back")]
        let rows = shelf.enumerated().map { ["catalogExerciseId": $0.offset + 1, "name": $0.element.0,
                                            "slug": $0.element.1, "muscle": $0.element.2] as WatchJSON }
        store.cache["catalog"] = ["catalog_json": WatchProtocol.encode(rows)]
        // As if the last exercise and one set of the first were added today.
        var baseline = Array(RoutineEdits.baseline(exercises).dropLast())
        if let sets = baseline.first?["sets"] as? Int { baseline[0]["sets"] = sets - 1 }
        _ = store.transport.disk.update { $0["routine"] = ["sessionId": "demo", "routineId": 1, "baseline": baseline] }
        WorkoutHealth.shared.showDemo(heartRate: 124)
        loadPhoneData(into: store)
        // These screens are seen between workouts, or with nothing from the phone.
        let idle = ["home", "homeempty", "workouts", "start", "readiness", "muscles", "fasting",
                    "fastingoff", "endfast", "more", "food", "protein", "water", "logfood", "portion", "rambler", "heard", "face", "free",
                    "edit", "colours"]
        if let screen = screen, idle.contains(screen) { store.active = nil }
        if screen == "homeempty" || UserDefaults.standard.bool(forKey: "empty") { store.cache = [:] }
        // A workout just started with nothing in it.
        if screen == "free" {
            let body: WatchJSON = ["template": ["name": "Free workout"], "startedAtEpochMs": WatchProtocol.now,
                                   "exercises": [WatchJSON]()]
            store.active = WatchProtocol.envelope(entity: "active_workout", id: "demo", revision: 1, payload: body)
        }
        // `-many 10`: a long routine with a long name, one set done. `-at 7`
        // finishes the first seven exercises, so the overview opens further on.
        let many = UserDefaults.standard.integer(forKey: "many")
        let at = UserDefaults.standard.integer(forKey: "at")
        if many > 0, screen != "face" {
            let lifts = (0..<many).map { index in
                exercise(index == 0 ? "Clean" : "Lift \(index + 1)", "dumbbell", sets: [3, 3, 2, 4][index % 4],
                         kg: 16, reps: 5, last: (16, 5), best: 24, done: index < at ? 4 : index == at ? 1 : 0)
            }
            let body: WatchJSON = ["template": ["name": "NIMAŠ ČASA | 8 MIN | Kettlebell", "routineId": 1],
                                   "startedAtEpochMs": WatchProtocol.now - 80_000, "exercises": lifts]
            store.active = WatchProtocol.envelope(entity: "active_workout", id: "demo", revision: 1, payload: body)
        }
        // `-long 1`: over an hour in, 20 of 24 sets done.
        if UserDefaults.standard.bool(forKey: "long") {
            let body: WatchJSON = ["template": template, "startedAtEpochMs": WatchProtocol.now - 3_723_000,
                                   "exercises": longExercises]
            if screen != "face" {
                store.active = WatchProtocol.envelope(entity: "active_workout", id: "demo", revision: 1, payload: body)
            }
        }
        if UserDefaults.standard.bool(forKey: "next") {
            var fast = WatchProtocol.json(store.cache["fasting"])
            fast["nextFastEpochMs"] = WatchProtocol.now + 26_000_000
            store.cache["fasting"] = fast
        }
        // `-layoutFile <path>`: the phone's `layout` message, read from the Mac.
        let message = UserDefaults.standard.string(forKey: "layoutFile")
            .flatMap { try? String(contentsOfFile: $0, encoding: .utf8) }
        store.cache["layout"] = message.map { ["layout_json": $0] }
        store.applyLayout()
    }

    private static func routine(_ name: String, _ id: String, today: Bool, _ sets: [(String, String, Int)]) -> WatchJSON {
        var row: WatchJSON = ["id": id, "name": name,
                              "exercises": sets.map { ["name": $0.0, "slug": $0.1, "targetSets": $0.2] as WatchJSON }]
        if today { row["scheduledToday"] = true; row["scheduledDate"] = WatchProtocol.day() }
        return row
    }

    /// What the phone sends between workouts.
    private static func loadPhoneData(into store: WatchStore) {
        let muscles: [(String, Int)] = [("Chest", 14), ("Lats", 10), ("Front Delts", 9), ("Quads", 8), ("Triceps", 8),
                                        ("Side Delts", 6), ("Back", 6), ("Biceps", 6), ("Hamstrings", 5),
                                        ("Glutes", 5), ("Traps", 4), ("Rear Delts", 3)]
        let week: [(String, Int, Int)] = [("Tue", 118, 1650), ("Wed", 85, 1500), ("Thu", 121, 1720), ("Fri", 154, 1900),
                                          ("Sat", 195, 2300), ("Sun", 174, 2050), ("Mon", 74, 756)]
        store.cache["macros"] = [
            "day": WatchProtocol.day(), "calories": 756, "protein": 74, "carbs": 61, "fats": 24, "water_ml": 1250,
            "calorie_goal": 1800, "protein_goal": 200, "carbs_goal": 138, "fat_goal": 50, "water_goal": 2500,
            "weekly_sets": 52, "weekly_tonnage": 14200,
            "weekly_volume_json": WatchProtocol.encode(muscles.map {
                ["muscle": $0.0, "sets": $0.1, "tonnage": $0.1 * 270] as WatchJSON }),
            "nutrient_trends_json": WatchProtocol.encode(week.map {
                ["day": $0.0, "protein": $0.1, "calories": $0.2, "carbs": $0.1, "fats": $0.1 / 3, "water": 0] as WatchJSON }),
        ]
        store.cache["cns"] = ["readiness_pct": 49, "status": "MODERATE"]
        store.cache["fasting"] = UserDefaults.standard.string(forKey: "demo") == "fastingoff"
            ? ["hasActiveFast": false, "lastFastDurationSeconds": 58_000]
            : ["hasActiveFast": true, "startedAtEpochMs": WatchProtocol.now - 48_240_000, "targetSeconds": 57_600]
        store.cache["workouts"] = ["workouts_json": WatchProtocol.encode([
            routine("Push A", "1", today: true, [("Incline dumbbell press", "incline-dumbbell-press", 4),
                                                ("Barbell bench press", "barbell-bench-press", 4),
                                                ("Cable fly", "cable-fly-high-to-low", 3),
                                                ("Weighted dips", "chest-dips", 3),
                                                ("Cable lateral raise", "cable-lateral-raise", 3),
                                                ("Triceps pushdown", "tricep-pushdown-rope", 2)]),
            routine("Pull A", "2", today: false, [("Pull-up", "pull-up", 5), ("Barbell row", "barbell-row", 4),
                                                  ("Lat pulldown", "lat-pulldown", 4), ("Face pull", "face-pull", 3),
                                                  ("Curl", "dumbbell-curl", 2), ("Hammer curl", "hammer-curl", 2)]),
            routine("Legs", "3", today: false, [("Squat", "barbell-back-squat", 5), ("Romanian deadlift", "romanian-deadlift", 4),
                                                ("Leg press", "leg-press", 3), ("Leg curl", "lying-leg-curl", 3),
                                                ("Calf raise", "standing-calf-raise", 3)]),
        ])]
        func food(_ name: String, _ label: String, _ kcal: Int, _ id: Int) -> WatchJSON {
            ["name": name, "portionLabel": label, "kcal": kcal, "protein": 20, "carbs": 8, "fat": 4, "foodId": id,
             "portionAmount": 1, "portionUnit": "serving"]
        }
        let slots = [("breakfast", "Breakfast"), ("lunch", "Lunch"), ("dinner", "Dinner"), ("snack", "Snacks")]
        store.cache["quickadd"] = ["quickadd_json": WatchProtocol.encode([
            "mealSlots": slots.map { ["key": $0.0, "label": $0.1] },
            "suggested": [food("Banana", "1 medium", 105, 4)],
            "recent": [food("Greek yoghurt", "200 g", 146, 1), food("Whey shake", "1 scoop", 120, 2),
                       food("Chicken and rice", "1 plate", 520, 3), food("Banana", "1 medium", 105, 4)], "recipes": [],
        ] as WatchJSON)]
    }

    /// The sample workout as if it had just been finished.
    private static var finished: WatchJSON {
        let beats = (0..<40).map { index -> [Int] in
            let wave = [-18, -6, 14, 2, 18, -12, 8, 0][index % 8]
            return [index * 78, 116 + index / 2 + wave]
        }
        let started = WatchProtocol.now - 3_120_000
        let complete = exercises.map { exercise -> WatchJSON in
            var exercise = exercise
            exercise["sets"] = (exercise["sets"] as? [WatchJSON] ?? []).map { set -> WatchJSON in
                var set = set
                set["completed"] = true
                set["weight"] = set["targetWeightKg"]; set["reps"] = set["targetReps"]
                return set
            }
            return exercise
        }
        let body: WatchJSON = ["template": ["name": "Push A"], "startedAtEpochMs": started,
                               "exercises": complete]
        let closed = WorkoutLogic.closing(body, now: WatchProtocol.now, energy: 399, heart: HeartSummary.make(beats),
                                          routine: [:], keepInRoutine: false, notes: [])
        return WatchProtocol.envelope(entity: "active_workout", id: "demo", revision: 2, payload: closed)
    }

    /// `-demo set -exercise 4 -set 0 -big weight`
    @ViewBuilder static func view(_ screen: String) -> some View {
        let defaults = UserDefaults.standard
        let big: SetField? = defaults.string(forKey: "big") == "weight" ? .weight
            : defaults.string(forKey: "big") == "reps" ? .reps : nil
        // The finish screens are the root of their own stack, as in the app.
        switch screen {
        case "asksets": NavigationStack { AskSetsScreen(keepTraining: {}, finish: {}) }
        case "askkeep": NavigationStack { AskKeepScreen { _ in } }
        case "result": NavigationStack { ResultScreen(session: finished) {} }
        case "record":
            NavigationStack {
                RecordScreen(record: LiftRecord(kg: 41.2, gain: 1.2), slug: "incline-dumbbell-press", button: "Rest") {}
                    .toolbar(.hidden, for: .navigationBar)
            }
        // The real Home, driven into the finish: `flow` asks about the sets
        // left, `flowresult` has nothing to ask, `flowdiscard` throws it away.
        // Home and what opens from it, through the real navigation.
        case "home", "homelive", "homeempty": WatchHomeView()
        case "more": WatchHomeView(page: 1)
        case "edit": WatchHomeView(path: ["edit:\(defaults.string(forKey: "tile") ?? "food")"])
        case "colours": WatchHomeView(path: ["edit:workout", "colours"])
        case "workouts": WatchHomeView(path: ["workouts"])
        case "start": WatchHomeView(path: ["start:1"])
        case "readiness": WatchHomeView(path: ["cns"])
        case "muscles": WatchHomeView(path: ["volume"])
        case "fasting", "fastingoff": WatchHomeView(path: ["fasting"])
        case "endfast": NavigationStack { FastingScreen(asking: true) }
        case "food": WatchHomeView(path: ["nutrition"])
        case "protein": WatchHomeView(path: ["nutrition", "week"])
        case "free": WatchHomeView(path: HomeLogic.startedPath(exercises: 0))
        case "face": FaceDemo()
        case "water": WatchHomeView(path: ["water"])
        case "logfood": WatchHomeView(path: ["logfood"])
        case "rambler": WatchHomeView(path: ["rambler"])
        case "flow", "flowresult", "flowdiscard":
            WatchHomeView().task {
                try? await Task.sleep(for: .seconds(1))
                drive(screen, WatchStore.shared)
            }
        default: pushed(screen, big: big)
        }
    }

    /// The watch face pieces at about the size the face gives them.
    private struct FaceDemo: View {
        @EnvironmentObject var store: WatchStore

        var body: some View {
            let live = UserDefaults.standard.bool(forKey: "live")
            let active = live ? demoWorkout : [:]
            func data(_ metric: String, _ title: String, _ icon: String) -> FaceData {
                FaceData.make(metric: metric, title: title, icon: icon, cache: store.cache, active: active,
                              updatedAt: Date(), date: Date())
            }
            // `-lower 1` leaves out the top pieces, so the rest fit one picture.
            let lower = UserDefaults.standard.bool(forKey: "lower")
            return ScrollView {
                VStack(spacing: 8) {
                    if !lower {
                        FaceView(data: data("workout", "Workout", "dumbbell.fill"), family: .accessoryRectangular)
                            .frame(width: 166, height: 60)
                        HStack(spacing: 6) {
                            ForEach([("calories", "Calories", "fork.knife"), ("cns", "Readiness", "bolt.fill"),
                                     ("rambler", "Rambler", "mic.fill")], id: \.0) { metric, title, icon in
                                FaceView(data: data(metric, title, icon), family: .accessoryCircular)
                                    .frame(width: 47, height: 47)
                            }
                        }
                        HStack(spacing: 6) {
                            ForEach([("workout", "Workout", "dumbbell.fill"), ("water_ml", "Water", "waterbottle.fill"),
                                     ("fasting", "Fasting", "timer")], id: \.0) { metric, title, icon in
                                FaceView(data: data(metric, title, icon), family: .accessoryCircular)
                                    .frame(width: 47, height: 47)
                            }
                        }
                    }
                    ForEach([("protein", "Protein", "p.circle.fill"), ("rambler", "Rambler", "mic.fill")], id: \.0) { metric, title, icon in
                        FaceView(data: data(metric, title, icon), family: .accessoryRectangular)
                            .frame(width: 166, height: 60)
                    }
                    FaceView(data: data("calories", "Calories", "fork.knife"), family: .accessoryInline).font(.footnote)
                }
                .frame(maxWidth: .infinity)
            }
        }

        private var demoWorkout: WatchJSON {
            let long = UserDefaults.standard.bool(forKey: "long")
            let body: WatchJSON = ["startedAtEpochMs": WatchProtocol.now - (long ? 3_723_000 : 1_450_000),
                                   "exercises": long ? WatchDemo.longExercises : WatchDemo.exercises]
            return WatchProtocol.envelope(entity: "active_workout", id: "demo", revision: 1, payload: body)
        }
    }

    private static func drive(_ screen: String, _ store: WatchStore) {
        switch screen {
        case "flowdiscard": store.finish(discard: true)
        case "flowresult":
            var body = store.payload
            body["exercises"] = WatchProtocol.payload(finished)["exercises"]
            store.active = WatchProtocol.envelope(entity: "active_workout", id: "demo", revision: 1, payload: body)
            _ = store.transport.disk.update { $0.removeValue(forKey: "routine") }
            store.askToFinish()
        default: store.askToFinish()
        }
    }

    // Pushed, as in the app, so the system back button is in the picture.
    private static func pushed(_ screen: String, big: SetField?) -> some View {
        let defaults = UserDefaults.standard
        return NavigationStack {
            Color.black.navigationDestination(isPresented: .constant(true)) {
                switch screen {
                case "portion":
                    PortionScreen(food: ["name": "Greek yoghurt", "portionLabel": "200 g", "kcal": 146, "foodId": 1,
                                         "portionAmount": 200, "portionUnit": "g"]) { _ in }
                case "heard": RamblerScreen(heard: "Two eggs, toast and a glass of milk")
                case "rest":
                    RestScreen(next: SetPosition(exercise: 0, set: 2),
                               frozen: (defaults.double(forKey: "left"), 90))
                case "stack": StackScreen()
                case "heart": HeartScreen(heart: WorkoutLogic.result(WatchProtocol.payload(finished)).heart!, id: "demo")
                case "options": OptionsScreen(position: SetPosition(exercise: 0, set: 2))
                case "style": StylePicker(position: SetPosition(exercise: 0, set: 2))
                case "tools": ToolsPicker(position: SetPosition(exercise: 0, set: 2))
                case "note": NotePicker(position: SetPosition(exercise: 0, set: 2))
                case "rpe": RPEScreen(position: SetPosition(exercise: 0, set: 2))
                case "add": ExercisePicker(replacing: nil) {}
                case "swap": ExercisePicker(replacing: 0) {}
                default:
                    SetScreen(exercise: defaults.integer(forKey: "exercise"), set: defaults.integer(forKey: "set"), holdBig: big)
                }
            }
        }
    }
}
#endif
