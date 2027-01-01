// The workout overview, the options and the exercise lists: what they show and
// what they change. No SwiftUI, so tool/watch_logic_selftest.sh can check it.
import Foundation

/// A set style as the watch offers it. Warm-up is a flag on the set, the rest
/// are its `setType`.
struct SetStyle: Equatable, Hashable {
    let id: String
    let title: String

    static let warmup = SetStyle(id: "warmup", title: "Warm-up")
    static let standard = SetStyle(id: "standard", title: "Standard")
    static let all: [SetStyle] = [
        warmup, standard,
        SetStyle(id: "drop", title: "Drop set"), SetStyle(id: "rest_pause", title: "Rest-pause"),
        SetStyle(id: "myo_reps", title: "Myo reps"), SetStyle(id: "partials", title: "Partials"),
        SetStyle(id: "pause", title: "Pause reps"), SetStyle(id: "negatives", title: "Negatives"),
        SetStyle(id: "forced", title: "Forced reps"), SetStyle(id: "pyramid", title: "Pyramid"),
        SetStyle(id: "cheat", title: "Cheat reps"), SetStyle(id: "mechanical_drop", title: "Mechanical drop"),
        SetStyle(id: "giant", title: "Giant set"), SetStyle(id: "pre_exhaustion", title: "Pre-exhaustion"),
        SetStyle(id: "twenty_ones", title: "21s"), SetStyle(id: "volume_20x60", title: "20 × 60 %"),
        SetStyle(id: "down_sets", title: "Down sets"), SetStyle(id: "amrap", title: "AMRAP"),
        SetStyle(id: "emom", title: "EMOM"), SetStyle(id: "for_time", title: "For time"),
    ]

    static func of(_ set: WatchJSON) -> SetStyle {
        if set["isWarmup"] as? Bool == true { return warmup }
        let type = set["setType"] as? String ?? standard.id
        return all.first { $0.id == type } ?? standard
    }

    func apply(_ set: WatchJSON) -> WatchJSON {
        var out = set
        out["isWarmup"] = self == Self.warmup
        out["setType"] = self == Self.warmup ? Self.standard.id : id
        return out
    }
}

struct WorkoutTool: Equatable {
    let id: String
    let title: String
}

extension WorkoutLogic {
    /// The overview's columns: how many whole ones fit in `width` and how wide
    /// each is drawn, so none is ever cut at the sides.
    static func columnFit(count: Int, width: Double, minimum: Double, gap: Double) -> (shown: Int, width: Double) {
        guard count > 0 else { return (0, 0) }
        let shown = max(1, min(count, Int((width + gap) / (minimum + gap))))
        return (shown, max(0, (width - gap * Double(shown - 1)) / Double(shown)))
    }

    /// The column the row opens at, with `chosen` among those shown.
    static func firstColumn(count: Int, shown: Int, chosen: Int) -> Int {
        max(0, min(chosen - shown / 2, count - shown))
    }

    /// The first set still to do; the last one when all are done.
    static func firstOpenSet(_ sets: [WatchJSON]) -> Int {
        sets.firstIndex { $0["completed"] as? Bool != true } ?? max(0, sets.count - 1)
    }

    /// The first exercise with a set to do; in a superset the partner that is
    /// furthest behind, unless the lifter does them one by one.
    static func currentExercise(_ exercises: [WatchJSON], rotating: Bool = true) -> Int {
        func done(_ index: Int) -> [Bool] {
            (exercises[index]["sets"] as? [WatchJSON] ?? []).map { $0["completed"] as? Bool == true }
        }
        guard let first = exercises.indices.first(where: { done($0).contains(false) }) else {
            return max(0, exercises.count - 1)
        }
        guard rotating else { return first }
        // `min` keeps the first of equals, so a round starts at its first exercise.
        return partners(exercises, of: first).filter { done($0).contains(false) }
            .min { done($0).filter { $0 }.count < done($1).filter { $0 }.count } ?? first
    }

    /// One tap on "Rest time" moves to the next length; 0 is no rest.
    static func nextRest(_ seconds: Int) -> Int {
        let choices = [30, 60, 90, 120, 150, 180, 240, 300]
        return choices.first { $0 > seconds } ?? 0
    }

    static let tools: [WorkoutTool] = [
        WorkoutTool(id: "belt", title: "Belt"), WorkoutTool(id: "knee_sleeves", title: "Knee sleeves"),
        WorkoutTool(id: "wrist_wraps", title: "Wrist wraps"), WorkoutTool(id: "straps", title: "Straps"),
        WorkoutTool(id: "fat_grips", title: "Fat grips"), WorkoutTool(id: "chains", title: "Chains"),
    ]

    static func toolsLabel(_ ids: [String]) -> String {
        if ids.isEmpty { return "None" }
        if ids.count > 1 { return "\(ids.count) tools" }
        return tools.first { $0.id == ids[0] }?.title ?? "1 tool"
    }

    static func roundRPE(_ value: Double) -> Double { min(10, max(6, (value * 2).rounded() / 2)) }

    static func repsLeft(_ rpe: Double) -> String {
        let words = ["4 reps left", "3–4 reps left", "3 reps left", "2–3 reps left", "2 reps left",
                     "1–2 reps left", "1 rep left", "Maybe 1 more", "Nothing left"]
        return words[min(8, max(0, Int(((rpe - 6) * 2).rounded())))]
    }

    /// The phone's RPE switch, from the running workout or the synced ones.
    static func rpeEnabled(payload: WatchJSON, workouts: [WatchJSON]) -> Bool {
        if let value = payload["rpeEnabled"] as? Bool { return value }
        if let value = WatchProtocol.json(payload["template"])["rpeEnabled"] as? Bool { return value }
        return workouts.contains { $0["rpeEnabled"] as? Bool == true }
    }

    /// The catalogue to choose from: what matches the search and is not already
    /// there, the same muscles first.
    static func offer(_ catalog: [WatchJSON], muscles: Set<String>, without: [WatchJSON], search: String) -> [WatchJSON] {
        let wanted = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let open = catalog.filter { item in
            (wanted.isEmpty || (item["name"] as? String ?? "").localizedCaseInsensitiveContains(wanted))
                && !without.contains { RoutineEdits.same($0, item) }
        }
        let close = open.filter { muscles.contains($0["muscle"] as? String ?? "") }
        return close + open.filter { !muscles.contains($0["muscle"] as? String ?? "") }
    }

    /// What the synced workouts know about an exercise from last time.
    static func pastTemplate(_ item: WatchJSON, in workouts: [WatchJSON]) -> WatchJSON? {
        workouts.flatMap { $0["exercises"] as? [WatchJSON] ?? [] }.first {
            RoutineEdits.same($0, item) && ($0["lastReps"] != nil || $0["lastWeight"] != nil)
        }
    }

    /// Puts `fresh` in place of an exercise with as many sets. Sets already done
    /// stay where they are, and the new exercise takes the rest.
    static func swapping(_ exercises: [WatchJSON], at index: Int, for fresh: WatchJSON,
                         newId: () -> String) -> [WatchJSON] {
        guard exercises.indices.contains(index) else { return exercises }
        var old = exercises[index]
        let sets = old["sets"] as? [WatchJSON] ?? []
        let done = sets.filter { $0["completed"] as? Bool == true }
        let left = done.isEmpty ? sets : sets.filter { $0["completed"] as? Bool != true }
        let count = max(1, left.count)
        let row = (fresh["sets"] as? [WatchJSON])?.first ?? ["setType": "standard"]
        var next = fresh
        next["supersetGroup"] = old["supersetGroup"] ?? NSNull()
        next["sets"] = (0..<count).map { offset -> WatchJSON in
            var set = row
            set["wireId"] = newId()
            set["setIndex"] = offset + 1
            set["weight"] = 0; set["reps"] = 0; set["completed"] = false
            // A warm-up stays a warm-up, and a drop set a drop set.
            if left.indices.contains(offset) {
                set["isWarmup"] = left[offset]["isWarmup"] as? Bool == true
                let type = left[offset]["setType"] as? String ?? ""
                if ["drop", "down_sets"].contains(type) { set["setType"] = type }
            }
            return set
        }
        var out = exercises
        if done.isEmpty {
            out[index] = next
        } else {
            old["sets"] = done
            out[index] = old
            out.insert(next, at: index + 1)
        }
        return out
    }
}
