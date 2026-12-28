// What happens at the end of a workout: the result numbers, the changes worth
// keeping and the records on the way. No screen, so the self-test can check it.
import Foundation

struct WorkoutResult {
    let minutes: Int
    let setsDone: Int
    let setsAll: Int
    let kgLifted: Int
    let kcal: Int
    let heart: HeartSummary?
    /// Without Health access nothing is measured: unknown, not zero.
    var kcalText: String { kcal > 0 ? "\(kcal)" : "–" }
}

/// A set that beat the best estimated 1RM.
struct LiftRecord: Equatable {
    let kg: Double
    let gain: Double
}

struct ChangeRow: Equatable {
    let badge: String
    let name: String
}

extension WorkoutLogic {
    private static func isWeightAndReps(_ template: WatchJSON) -> Bool {
        fields(metric: template["loggingMetric"] as? String) == [.weight, .reps]
    }

    static func result(_ body: WatchJSON) -> WorkoutResult {
        let exercises = body["exercises"] as? [WatchJSON] ?? []
        var done = 0, all = 0, lifted = 0.0
        for exercise in exercises {
            let counts = isWeightAndReps(WatchProtocol.json(exercise["template"]))
            for set in exercise["sets"] as? [WatchJSON] ?? [] {
                all += 1
                guard set["completed"] as? Bool == true else { continue }
                done += 1
                if counts && set["isWarmup"] as? Bool != true {
                    lifted += WatchProtocol.number(set["weight"]) * WatchProtocol.number(set["reps"])
                }
            }
        }
        let start = WatchProtocol.number(body["startedAtEpochMs"]), end = WatchProtocol.number(body["endedAtEpochMs"])
        let heart = WatchProtocol.json(body["heartRate"])
        let highest = WatchProtocol.int(heart["highest"])
        return WorkoutResult(
            minutes: start > 0 && end > start ? Int(((end - start) / 60_000).rounded()) : 0,
            setsDone: done, setsAll: all, kgLifted: Int(lifted.rounded()),
            kcal: Int(WatchProtocol.number(body["activeEnergyKcal"]).rounded()),
            heart: highest > 0 ? HeartSummary(average: WatchProtocol.int(heart["average"]), highest: highest,
                                              samples: heart["samples"] as? [[Int]] ?? []) : nil)
    }

    /// Nil without a best from the phone: a set that only beats earlier sets of
    /// today is not a record. `previous` is the exercise's sets before this one
    /// was saved, so saving the same set again is not a second record.
    static func record(template: WatchJSON, set: WatchJSON, previous: [WatchJSON]) -> LiftRecord? {
        let best = WatchProtocol.number(template["bestOneRepMaxKg"])
        guard best > 0, set["isWarmup"] as? Bool != true, isWeightAndReps(template) else { return nil }
        func estimate(_ row: WatchJSON, _ weight: String = "weight", _ reps: String = "reps") -> Double {
            oneRepMax(WatchProtocol.number(row[weight]), WatchProtocol.number(row[reps]))
        }
        let today = previous
            .filter { $0["completed"] as? Bool == true && $0["isWarmup"] as? Bool != true }
            .map { estimate($0) }.max() ?? 0
        let baseline = max(best, estimate(template, "lastWeight", "lastReps"), today)
        let reached = estimate(set)
        guard reached > baseline + 0.4 else { return nil }
        return LiftRecord(kg: reached, gain: reached - baseline)
    }

    static func changeRows(_ changes: Changes) -> [ChangeRow] {
        changes.extraSets.keys.sorted().map { name in
            let count = changes.extraSets[name] ?? 0
            return ChangeRow(badge: count == 1 ? "+1 set" : "+\(count) sets", name: name)
        }
        + changes.added.map { ChangeRow(badge: "New", name: $0) }
        + changes.swapped.map { ChangeRow(badge: "Swap", name: $0) }
    }

    /// Whether the phone's "end" means the workout was thrown away there.
    static func discards(endOutcome: Any?) -> Bool {
        endOutcome as? String == "discarded" || removes(endOutcome: endOutcome)
    }
    /// The answer to "keep or discard?": it goes even if already finished here.
    static func removes(endOutcome: Any?) -> Bool { endOutcome as? String == "removed" }

    /// What to say about Apple Health under workout `id`. `status` is Health's
    /// latest word and belongs to `statusId` only; nil says nothing.
    static func healthLine(id: String, saved: WatchJSON, pending: WatchJSON,
                           statusId: String?, status: String) -> String? {
        if saved[id] != nil { return "Saved in Apple Health" }
        if statusId == id { return status }
        return pending[id] != nil ? "Health save pending" : nil
    }

    /// The last message of a workout. `routine` is what the watch kept about the
    /// routine it started from; empty for a free workout.
    static func closing(_ body: WatchJSON, now: Int64, energy: Double, heart: HeartSummary?,
                        routine: WatchJSON, keepInRoutine: Bool, notes: [String]) -> WatchJSON {
        var out = body
        out["endedAtEpochMs"] = now
        out["activeEnergyKcal"] = energy
        if let heart = heart { out["heartRate"] = heart.json }
        if !notes.isEmpty { out["notes"] = notes }
        if keepInRoutine, let routineId = routine["routineId"] {
            out["keepInRoutine"] = true
            out["routineId"] = routineId
            out["routineEdits"] = WatchProtocol.json(routine["edits"])
        }
        return out
    }
}
