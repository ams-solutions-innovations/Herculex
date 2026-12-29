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

    enum FinishStep { case askSets, confirm, askKeep, result }

    /// `askKeep`: the member's switch. Off, the routine is left as it is.
    /// `unasked`: the last set opened this, not a Finish button, so one more
    /// tap has to say the workout is over.
    static func nextStep(_ changes: Changes, routineId: String?, setsConfirmed: Bool,
                         askKeep: Bool = true, unasked: Bool = false) -> FinishStep {
        if changes.setsLeft > 0 && !setsConfirmed { return .askSets }
        if unasked && !setsConfirmed { return .confirm }
        if askKeep, let id = routineId, !id.isEmpty, changes.touchesRoutine { return .askKeep }
        return .result
    }
}

/// How the workout differs from the routine it started from: exercises added,
/// exercises swapped and sets added. Worked out from the workout as it is now,
/// so it does not matter whether the watch or the phone made the change.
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


    static func swap(from: WatchJSON, to: WatchJSON) -> WatchJSON { ["from": identity(from), "to": identity(to)] }

    /// The routine as the workout started: `[{exercise, sets}]`.
    static func baseline(_ exercises: [WatchJSON]) -> [WatchJSON] {
        exercises.map { ["exercise": identity(WatchProtocol.json($0["template"])), "sets": workingSets($0)] }
    }

    /// Warm-ups and the tails of drop and down sets are not sets of their own.
    private static func workingSets(_ exercise: WatchJSON) -> Int {
        (exercise["sets"] as? [WatchJSON] ?? []).filter {
            $0["isWarmup"] as? Bool != true && !["drop", "down_sets"].contains($0["setType"] as? String ?? "")
        }.count
    }

    /// One row per exercise, however many times it is in the list.
    private static func tally(_ rows: [(WatchJSON, Int)]) -> [(exercise: WatchJSON, sets: Int)] {
        var out: [(exercise: WatchJSON, sets: Int)] = []
        for (exercise, sets) in rows {
            if let at = out.firstIndex(where: { same($0.exercise, exercise) }) { out[at].sets += sets }
            else { out.append((exercise, sets)) }
        }
        return out
    }

    /// `swaps`: every swap either device made, in any order.
    static func since(_ baseline: [WatchJSON], now exercises: [WatchJSON], swaps made: [WatchJSON]) -> WatchJSON {
        guard !baseline.isEmpty else { return [:] }
        let before = tally(baseline.map { (WatchProtocol.json($0["exercise"]), WatchProtocol.int($0["sets"])) })
        let after = tally(exercises.map { (identity(WatchProtocol.json($0["template"])), workingSets($0)) })
        var rows = after.map { row in
            (exercise: row.exercise, sets: row.sets, planned: before.first { same($0.exercise, row.exercise) }?.sets)
        }
        /// The routine's exercise this one stands in for, through every swap between them.
        func origin(of exercise: WatchJSON) -> Int? {
            var seen = [exercise], open = [exercise]
            while let here = open.popLast() {
                for swap in made where same(WatchProtocol.json(swap["to"]), here) {
                    let from = WatchProtocol.json(swap["from"])
                    if seen.contains(where: { same($0, from) }) { continue }
                    if let found = before.firstIndex(where: { same($0.exercise, from) }) { return found }
                    seen.append(from); open.append(from)
                }
            }
            return nil
        }
        var added: [WatchJSON] = [], swapped: [WatchJSON] = [], extra: [WatchJSON] = []
        var replaced = Set<Int>(), folded = Set<Int>()
        // Replacements first: each takes over the sets of what it replaced,
        // including any already done under the old name.
        for i in rows.indices where !folded.contains(i) {
            guard let old = origin(of: rows[i].exercise), !replaced.contains(old) else { continue }
            replaced.insert(old)
            let left = after.firstIndex { same($0.exercise, before[old].exercise) }
            if left == nil || rows[i].planned == nil {
                swapped.append(["from": before[old].exercise, "to": rows[i].exercise])
            }
            rows[i].planned = (rows[i].planned ?? 0) + before[old].sets
            if let left = left { rows[i].sets += after[left].sets; folded.insert(left) }
        }
        for i in rows.indices where !folded.contains(i) {
            guard let planned = rows[i].planned else { added.append(rows[i].exercise); continue }
            if rows[i].sets > planned { extra.append(["exercise": rows[i].exercise, "count": rows[i].sets - planned]) }
        }
        return ["added": added, "swapped": swapped, "extraSets": extra]
    }
}
