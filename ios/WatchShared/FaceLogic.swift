// What the watch face pieces say. No SwiftUI, so tool/watch_logic_selftest.sh
// can check it.
import Foundation

struct FaceColumn: Equatable {
    let done: Int
    let total: Int
}

enum FaceWorkout: Equatable {
    case live(done: Int, total: Int, since: Date, exercises: [FaceColumn])
    case today(name: String, exercises: Int)
    case idle
}

struct FacePiece: Equatable {
    let text: String
    let unit: String
    /// How much of the ring or bar is filled, 0 to 1.
    let fraction: Double
    /// Shorter text for the round piece, when `text` does not fit it.
    var round: String? = nil
}

enum FaceLogic {
    /// `active` is the running workout's envelope, empty when none runs.
    static func workout(active: WatchJSON, workouts: [WatchJSON]?, day: String) -> FaceWorkout {
        if !active.isEmpty {
            let body = WatchProtocol.payload(active)
            let columns = (body["exercises"] as? [WatchJSON] ?? []).map { exercise -> FaceColumn in
                let sets = exercise["sets"] as? [WatchJSON] ?? []
                return FaceColumn(done: sets.filter { $0["completed"] as? Bool == true }.count, total: sets.count)
            }
            return .live(done: columns.reduce(0) { $0 + $1.done }, total: columns.reduce(0) { $0 + $1.total },
                         since: Date(timeIntervalSince1970: WatchProtocol.number(body["startedAtEpochMs"]) / 1000),
                         exercises: columns)
        }
        let planned = workouts?.first { $0["scheduledToday"] as? Bool == true && $0["scheduledDate"] as? String == day }
        guard let routine = planned else { return .idle }
        return .today(name: routine["name"] as? String ?? "Workout",
                      exercises: (routine["exercises"] as? [WatchJSON] ?? []).count)
    }

    /// One number for the face, or nil when the phone has sent nothing to show.
    /// `day` is the date the face is drawn for.
    static func piece(_ metric: String, cache: WatchJSON, day: String, now: Date) -> FacePiece? {
        let macros = WatchProtocol.json(cache["macros"])
        switch metric {
        case "cns":
            let cns = WatchProtocol.json(cache["cns"])
            guard let ready = HomeLogic.readiness(cns) else { return nil }
            return FacePiece(text: "\(WatchProtocol.int(cns["readiness_pct"]))", unit: "% ready", fraction: ready.fraction)
        case "fasting":
            let fast = WatchProtocol.payload(WatchProtocol.json(cache["fasting"]))
            guard let value = HomeLogic.fasting(fast, now: Int64(now.timeIntervalSince1970 * 1000)) else { return nil }
            return FacePiece(text: value.text, unit: value.unit, fraction: value.fraction)
        case "weekly_sets", "weekly_tonnage":
            guard macros[metric] != nil else { return nil }
            let value = WatchProtocol.number(macros[metric])
            // Five figures of kilos do not fit a round piece.
            if metric == "weekly_tonnage", value >= 10_000 {
                return FacePiece(text: (value / 1000).formatted(.number.precision(.fractionLength(1))),
                                 unit: "tonnes", fraction: 0)
            }
            return FacePiece(text: Int(value.rounded()).formatted(),
                             unit: metric == "weekly_sets" ? "sets" : "kg", fraction: 0)
        default:
            guard let nutrient = Nutrient.allCases.first(where: { $0.key == metric }),
                  macros["day"] as? String == day else { return nil }
            let eaten = WatchProtocol.number(macros[nutrient.key])
            let goal = WatchProtocol.number(macros[nutrient.goalKey])
            guard macros[nutrient.goalKey] != nil else { return nil }
            if nutrient == .calories, let left = HomeLogic.food(eaten: eaten, goal: goal) {
                let over = goal.rounded() - eaten.rounded()
                let round = over <= -1000
                    ? (over / 1000).formatted(.number.precision(.fractionLength(1))) + "k" : nil
                return FacePiece(text: left.text, unit: left.unit, fraction: left.fraction, round: round)
            }
            return FacePiece(text: nutrient.amount(eaten), unit: nutrient.unit, fraction: FoodLogic.share(eaten, of: goal))
        }
    }

    /// Where a tap on the piece goes (`herculex://<route>`).
    static func route(_ metric: String, live: Bool) -> String {
        switch metric {
        case "workout": return live ? "active" : "workouts"
        case "weekly_sets", "weekly_tonnage": return "volume"
        case "water_ml": return "water"
        case "fasting", "cns", "rambler": return metric
        default: return "nutrition"
        }
    }
}
