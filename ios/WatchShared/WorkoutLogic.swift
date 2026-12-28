// Watch rules with no screen and no HealthKit, so a macOS script can check them
// (tool/watch_logic_selftest.sh). The screens only draw what these decide.
import Foundation

/// How a load is drawn and stepped, from the equipment name the phone sends.
enum LoadKind: String {
    case barbell, dumbbell, stack, plate

    init(equipment: String?) {
        let name = (equipment ?? "").lowercased()
        if name.contains("dumbbell") || name.contains("kettlebell") { self = .dumbbell }
        else if name == "barbell" { self = .barbell }
        else if name == "cable" || name == "machine" || name.contains("selectorized") { self = .stack }
        else { self = .plate }
    }
    /// One "fast" step: what the equipment actually comes in.
    var step: Double { self == .dumbbell ? 2 : 2.5 }
    /// Stands in for a best while there is none, so the drawing still grows.
    var nominalBest: Double {
        switch self {
        case .barbell, .plate: return 100
        case .stack: return 80
        case .dumbbell: return 40
        }
    }
}

enum LoadColour: String { case blue, green, yellow, orange, red, brown, purple, black }

enum WorkoutLogic {
    static let fineStep = 0.25
    static let barWeight = 20.0

    static func oneRepMax(_ kg: Double, _ reps: Double) -> Double {
        guard kg > 0 && reps >= 1 else { return 0 }
        if reps == 1 { return kg }
        return reps <= 12 ? (kg * (1 + reps / 30) + kg * 36 / (37 - reps)) / 2 : kg * (1 + reps / 30)
    }

    static func colour(kg: Double, best: Double) -> LoadColour {
        guard best > 0, kg > 0 else { return .blue }
        let share = kg / best
        switch share {
        case ..<0.5: return .blue
        case ..<0.6: return .green
        case ..<0.7: return .yellow
        case ..<0.78: return .orange
        case ..<0.85: return .red
        case ..<0.92: return .brown
        default: return share > 1 ? .black : .purple
        }
    }

    /// 0 (nothing loaded) to 1 (at or over the best).
    static func size(kg: Double, best: Double, kind: LoadKind) -> Double {
        let reference = best > 0 ? best : kind.nominalBest
        let floor = kind == .barbell ? barWeight : 0
        guard reference > floor else { return kg > floor ? 1 : 0 }
        return min(1, max(0, (kg - floor) / (reference - floor)))
    }

    /// `by` is the number of steps and their direction. Fine steps are 0.25 kg;
    /// fast ones land on the next whole step of the equipment.
    static func bump(_ kg: Double, by steps: Int, fast: Bool, kind: LoadKind) -> Double {
        var value = kg
        for _ in 0..<abs(steps) {
            if fast {
                let step = kind.step
                value = steps > 0
                    ? ((value / step + 1e-6).rounded(.down) + 1) * step
                    : ((value / step - 1e-6).rounded(.up) - 1) * step
            } else {
                value += steps > 0 ? fineStep : -fineStep
            }
        }
        // A barbell never goes under the bar. A weight already below it came
        // from a lighter bar, so it can still go down.
        let minimum = kind == .barbell && kg >= barWeight ? barWeight : 0
        return (min(999, max(minimum, value)) * 100).rounded() / 100
    }

    /// Plates on one side of a 20 kg bar, or nothing when no plates make it.
    static func platesPerSide(_ kg: Double) -> [Double] {
        var side = (kg - barWeight) / 2
        var plates: [Double] = []
        for plate in [25.0, 20, 15, 10, 5, 2.5, 1.25, 0.5, 0.25] {
            while side >= plate - 0.001 { plates.append(plate); side -= plate }
        }
        return side > 0.001 ? [] : plates
    }

    enum RestPhase: Equatable { case tired, recovering, almostReady, ready, count(Int), done }

    static func rest(remaining: Double, total: Double) -> RestPhase {
        if remaining <= 0 { return .done }
        if remaining <= 3 { return .count(Int(remaining.rounded(.up))) }
        if remaining <= 5 { return .ready }
        let elapsed = total > 0 ? 1 - remaining / total : 0
        if elapsed >= 0.72 { return .almostReady }
        if elapsed >= 0.30 { return .recovering }
        return .tired
    }

    struct Changes: Equatable {
        let setsLeft: Int
        let added: [String]
        let swapped: [String]
        let extraSets: [String: Int]
        var touchesRoutine: Bool { !added.isEmpty || !swapped.isEmpty || !extraSets.isEmpty }
    }

    /// Skipped sets come from the workout itself; everything that would change
    /// the routine comes from the watch's own edit list (see [RoutineEdits]).
    static func changes(payload: WatchJSON, edits: WatchJSON) -> Changes {
        let exercises = payload["exercises"] as? [WatchJSON] ?? []
        let setsLeft = exercises.flatMap { $0["sets"] as? [WatchJSON] ?? [] }
            .filter { $0["completed"] as? Bool != true }.count
        var extra: [String: Int] = [:]
        for row in RoutineEdits.extra(edits) {
            let count = WatchProtocol.int(row["count"])
            if count > 0 { extra[RoutineEdits.name(WatchProtocol.json(row["exercise"]))] = count }
        }
        return Changes(
            setsLeft: setsLeft,
            added: RoutineEdits.added(edits).map(RoutineEdits.name),
            swapped: RoutineEdits.swaps(edits).map { RoutineEdits.name(WatchProtocol.json($0["to"])) },
            extraSets: extra)
    }

    enum FinishStep { case askSets, askKeep, result }

    /// `askKeep`: the member's switch. Off, the routine is left as it is.
    static func nextStep(_ changes: Changes, routineId: String?, setsConfirmed: Bool,
                         askKeep: Bool = true) -> FinishStep {
        if changes.setsLeft > 0 && !setsConfirmed { return .askSets }
        if askKeep, let id = routineId, !id.isEmpty, changes.touchesRoutine { return .askKeep }
        return .result
    }
}

/// What the watch changed compared with the routine: exercises added, exercises
/// swapped and sets added. Kept beside the workout rather than on its exercises,
/// because a push from the phone replaces those with its own copies.
///
/// `{added: [exercise], swapped: [{from, to}], extraSets: [{exercise, count}]}`.
/// Removing something never removes it from the routine.
enum RoutineEdits {
    static func identity(_ exercise: WatchJSON) -> WatchJSON {
        var out: WatchJSON = ["name": name(exercise)]
        for key in ["catalogExerciseId", "slug", "equipmentVariant"] {
            if let value = exercise[key], !(value is NSNull) { out[key] = value }
        }
        return out
    }
    static func name(_ exercise: WatchJSON) -> String { exercise["name"] as? String ?? "Exercise" }
    static func same(_ a: WatchJSON, _ b: WatchJSON) -> Bool {
        if let x = a["catalogExerciseId"] as? NSNumber, let y = b["catalogExerciseId"] as? NSNumber { return x == y }
        if let x = a["slug"] as? String, let y = b["slug"] as? String { return x == y }
        return name(a) == name(b)
    }
    static func added(_ edits: WatchJSON) -> [WatchJSON] { edits["added"] as? [WatchJSON] ?? [] }
    static func swaps(_ edits: WatchJSON) -> [WatchJSON] { edits["swapped"] as? [WatchJSON] ?? [] }
    static func extra(_ edits: WatchJSON) -> [WatchJSON] { edits["extraSets"] as? [WatchJSON] ?? [] }

    static func added(_ edits: WatchJSON, _ exercise: WatchJSON) -> WatchJSON {
        var out = edits
        out["added"] = added(edits) + [identity(exercise)]
        return out
    }

    static func swapped(_ edits: WatchJSON, from: WatchJSON, to: WatchJSON) -> WatchJSON {
        var out = edits
        var new = added(edits)
        out["extraSets"] = extra(edits).filter { !same(WatchProtocol.json($0["exercise"]), from) }
        if let index = new.firstIndex(where: { same($0, from) }) {
            new[index] = identity(to)
            out["added"] = new
            return out
        }
        var list = swaps(edits)
        let index = list.firstIndex { same(WatchProtocol.json($0["to"]), from) }
        let origin = index.map { WatchProtocol.json(list[$0]["from"]) } ?? identity(from)
        if let index = index { list.remove(at: index) }
        if !same(origin, to) { list.append(["from": origin, "to": identity(to)]) }
        out["swapped"] = list
        return out
    }

    static func removed(_ edits: WatchJSON, _ exercise: WatchJSON) -> WatchJSON {
        var out = edits
        out["added"] = added(edits).filter { !same($0, exercise) }
        out["swapped"] = swaps(edits).filter { !same(WatchProtocol.json($0["to"]), exercise) }
        out["extraSets"] = extra(edits).filter { !same(WatchProtocol.json($0["exercise"]), exercise) }
        return out
    }

    static func setAdded(_ edits: WatchJSON, _ exercise: WatchJSON) -> WatchJSON { count(edits, exercise, 1) }
    static func setRemoved(_ edits: WatchJSON, _ exercise: WatchJSON) -> WatchJSON { count(edits, exercise, -1) }

    private static func count(_ edits: WatchJSON, _ exercise: WatchJSON, _ delta: Int) -> WatchJSON {
        // A new exercise carries all of its sets with it.
        if added(edits).contains(where: { same($0, exercise) }) { return edits }
        var list = extra(edits)
        let index = list.firstIndex { same(WatchProtocol.json($0["exercise"]), exercise) }
        let next = max(0, (index.map { WatchProtocol.int(list[$0]["count"]) } ?? 0) + delta)
        if let index = index { list.remove(at: index) }
        if next > 0 { list.append(["exercise": identity(exercise), "count": next]) }
        var out = edits
        out["extraSets"] = list
        return out
    }
}
