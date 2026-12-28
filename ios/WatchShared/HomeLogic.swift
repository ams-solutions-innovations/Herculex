// What Home shows: the one card and the three tiles under it. No SwiftUI, so
// tool/watch_logic_selftest.sh can check it.
import Foundation

/// The things Home can hold, in the member's order.
enum HomeTile: String, CaseIterable {
    case workout, food, readiness, water, fasting, heart
    static let standard: [HomeTile] = [.workout, .food, .readiness, .water]
}

/// The big card: one state at a time.
enum HomeCard: Equatable {
    case live(done: Int, total: Int)
    /// The routine planned for today, by its place in the list.
    case today(Int)
    /// Nothing planned: how many routines there are to choose from.
    case browse(Int)
    case noData
}

struct TileValue: Equatable {
    let text: String
    let unit: String
    /// How much of the ring is filled, 0 to 1.
    let fraction: Double
}

enum HomeLogic {
    /// `active` is nil when no workout runs, `workouts` when the phone has not
    /// sent any yet.
    static func card(active: [WatchJSON]?, workouts: [WatchJSON]?, isToday: (WatchJSON) -> Bool) -> HomeCard {
        if let exercises = active {
            let sets = exercises.flatMap { $0["sets"] as? [WatchJSON] ?? [] }
            return .live(done: sets.filter { $0["completed"] as? Bool == true }.count, total: sets.count)
        }
        guard let workouts = workouts else { return .noData }
        if let index = workouts.firstIndex(where: isToday) { return .today(index) }
        return .browse(workouts.count)
    }

    /// Where a workout that has just started opens: its first set, or the
    /// overview when it has no exercise yet, which is where they are added.
    static func startedPath(exercises: Int) -> [String] { exercises > 0 ? ["active", "set"] : ["active"] }

    static func shown(_ tiles: [HomeTile]) -> [HomeTile] { Array(tiles.filter { $0 != .workout }.prefix(3)) }
    static func workoutFirst(_ tiles: [HomeTile]) -> Bool { tiles.first == .workout }

    /// How many sets a routine plans for one exercise: what a started workout gets.
    static func plannedSets(_ exercise: WatchJSON) -> Int {
        let planned = (exercise["plannedSets"] as? [WatchJSON])?.count ?? 0
        return planned > 0 ? planned : max(1, WatchProtocol.int(exercise["targetSets"]))
    }

    /// Beside the number of sets done. A free workout starts with none planned.
    static func setsCaption(total: Int) -> String { total > 0 ? "of \(total) sets" : "sets" }
    static func setCounts(_ routine: WatchJSON) -> [Int] {
        (routine["exercises"] as? [WatchJSON] ?? []).map(plannedSets)
    }

    private static func share(_ value: Double, of whole: Double) -> Double {
        whole > 0 ? min(1, max(0, value / whole)) : 0
    }

    static func food(eaten: Double, goal: Double) -> TileValue? {
        guard goal > 0 else { return nil }
        let left = Int(goal.rounded()) - Int(eaten.rounded())
        return TileValue(text: left.formatted(), unit: "kcal left", fraction: share(Double(left), of: goal))
    }

    static func readiness(_ cns: WatchJSON) -> TileValue? {
        guard cns["readiness_pct"] != nil, !(cns["status"] as? String ?? "").isEmpty else { return nil }
        let percent = WatchProtocol.int(cns["readiness_pct"])
        return TileValue(text: "\(percent)%", unit: "Ready", fraction: share(Double(percent), of: 100))
    }

    /// Litres with one or two decimals: 1.25, 0.5, 2.0.
    static func litres(_ ml: Double) -> String {
        var text = String(format: "%.2f", ml / 1000)
        if text.hasSuffix("0") { text.removeLast() }
        return text
    }

    static func water(ml: Double, goal: Double) -> TileValue? {
        guard goal > 0 else { return nil }
        return TileValue(text: litres(ml), unit: "litres", fraction: share(ml, of: goal))
    }

    static func fasting(_ fast: WatchJSON, now: Int64) -> TileValue? {
        guard fast["hasActiveFast"] != nil else { return nil }
        guard fast["hasActiveFast"] as? Bool == true else { return TileValue(text: "Off", unit: "fasting", fraction: 0) }
        let elapsed = max(0, (Double(now) - WatchProtocol.number(fast["startedAtEpochMs"])) / 1000)
        return TileValue(text: hours(Int(elapsed)), unit: "fasting",
                         fraction: share(elapsed, of: WatchProtocol.number(fast["targetSeconds"])))
    }

    /// The average of the last workout, on a ring out of 200 bpm.
    static func heart(average: Int?) -> TileValue? {
        guard let average = average, average > 0 else { return nil }
        return TileValue(text: "\(average)", unit: "average", fraction: share(Double(average), of: 200))
    }

    /// Hours and minutes: 13:24.
    static func hours(_ seconds: Int) -> String {
        String(format: "%d:%02d", max(0, seconds) / 3600, max(0, seconds) / 60 % 60)
    }

    /// A running stopwatch: 24:10, then 1:02:03.
    static func clock(_ seconds: Int) -> String {
        let value = max(0, seconds)
        return value < 3600 ? String(format: "%d:%02d", value / 60, value % 60)
            : String(format: "%d:%02d:%02d", value / 3600, value / 60 % 60, value % 60)
    }
}

/// The smallest a text may be squeezed to: never under 11 pt on the watch.
enum TextFit {
    static func factor(points: Double, wanted: Double) -> Double {
        max(wanted, min(1, 11 / max(11, points)))
    }
}
