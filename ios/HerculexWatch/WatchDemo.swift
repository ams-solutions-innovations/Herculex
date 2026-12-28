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
        WorkoutHealth.shared.showDemo(heartRate: 124)
    }

    /// `-demo set -exercise 4 -set 0 -big weight`
    @ViewBuilder static func view(_ screen: String) -> some View {
        let defaults = UserDefaults.standard
        let big: SetField? = defaults.string(forKey: "big") == "weight" ? .weight
            : defaults.string(forKey: "big") == "reps" ? .reps : nil
        // Pushed, as in the app, so the system back button is in the picture.
        NavigationStack {
            Color.black.navigationDestination(isPresented: .constant(true)) {
                switch screen {
                case "rest":
                    RestScreen(next: SetPosition(exercise: 0, set: 2),
                               frozen: (defaults.double(forKey: "left"), 90))
                case "stack": StackScreen()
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
