// Muscles this week and the fast, as the watch shows them.
import Foundation

struct MuscleSets: Equatable {
    let muscle: String
    let sets: Double
    let tonnage: Double
}

struct BodyWeek: Equatable {
    let sets: Int
    let tonnage: Double
    /// Most sets first.
    let muscles: [MuscleSets]

    var line: String {
        if sets == 0 { return "No sets yet this week" }
        let top = muscles.prefix(2).map { "\($0.muscle) \(WorkoutLogic.number($0.sets))" }
        return (["\(sets) sets"] + top).joined(separator: " · ")
    }

    /// How hard a muscle was worked against the most worked one, 0 to 1.
    func load(_ muscle: String) -> Double {
        guard let most = muscles.first?.sets, most > 0 else { return 0 }
        return (muscles.first { $0.muscle == muscle }?.sets ?? 0) / most
    }
}

enum FastState: Equatable {
    case running(start: Date, target: Int, stage: String?, message: String?)
    case idle(last: Int?, next: Date?)
}

/// What a button on the fasting screen asks the phone for.
enum FastAction: String { case start, stop, discard }

enum BodyLogic {
    /// The command for a button, or nil when what it was meant for is gone:
    /// the phone may have ended that fast, or begun one, in the meantime.
    /// `startedAt` is the fast the question was about.
    static func fastCommand(_ action: FastAction, fasting: WatchJSON, startedAt: Int64?, hours: Int,
                            now: Int64) -> WatchJSON? {
        let running = fasting["hasActiveFast"] as? Bool == true
        if action == .start {
            guard !running else { return nil }
            return ["action": action.rawValue, "targetSeconds": hours * 3600, "completed": false,
                    "startedAtEpochMs": now]
        }
        let began = Int64(WatchProtocol.number(fasting["startedAtEpochMs"]))
        // The phone's copy of a start drops the milliseconds.
        guard running, let startedAt = startedAt, abs(began - startedAt) < 1000 else { return nil }
        var command: WatchJSON = ["action": action.rawValue, "completed": action == .stop, "startedAtEpochMs": began,
                                  "targetSeconds": WatchProtocol.int(fasting["targetSeconds"])]
        if action == .stop { command["endedAtEpochMs"] = now }
        return command
    }

    /// The phone's snapshot with the commands it has not answered yet.
    static func fasting(_ snapshot: WatchJSON, after commands: [WatchJSON]) -> WatchJSON {
        var result = snapshot
        for command in commands {
            switch FastAction(rawValue: command["action"] as? String ?? "") {
            case .start:
                result["hasActiveFast"] = true
                result["startedAtEpochMs"] = command["startedAtEpochMs"]
                result["targetSeconds"] = command["targetSeconds"]
            case .stop:
                result["hasActiveFast"] = false
                result["lastFastDurationSeconds"] = max(0, (WatchProtocol.number(command["endedAtEpochMs"])
                    - WatchProtocol.number(command["startedAtEpochMs"])) / 1000)
                result.removeValue(forKey: "startedAtEpochMs")
            case .discard:
                // Never the last fast: the one before it still is.
                result["hasActiveFast"] = false
                result.removeValue(forKey: "startedAtEpochMs")
            case nil:
                break
            }
        }
        return result
    }

    /// The phone's status speaks of fatigue; the watch shows readiness.
    static func readinessWord(_ status: String) -> String {
        switch status {
        case "FRESH": return "Fresh"
        case "MODERATE": return "Moderate"
        case "HIGH": return "Tired"
        default: return status
        }
    }

    static func week(_ macros: WatchJSON) -> BodyWeek? {
        guard macros["weekly_sets"] != nil else { return nil }
        let rows = WatchProtocol.array(macros["weekly_volume_json"]).compactMap { row -> MuscleSets? in
            guard let muscle = row["muscle"] as? String else { return nil }
            return MuscleSets(muscle: muscle, sets: WatchProtocol.number(row["sets"]),
                              tonnage: WatchProtocol.number(row["tonnage"]))
        }
        return BodyWeek(sets: WatchProtocol.int(macros["weekly_sets"]),
                        tonnage: WatchProtocol.number(macros["weekly_tonnage"]),
                        muscles: rows.sorted { $0.sets == $1.sets ? $0.muscle < $1.muscle : $0.sets > $1.sets })
    }

    /// Grey for untrained, then amber towards red.
    static func heat(_ load: Double) -> [Int] {
        let grey = [0x33, 0x41, 0x5A]
        guard load > 0 else { return grey }
        let t = min(1, load)
        func mix(_ a: [Int], _ b: [Int], _ part: Double) -> [Int] {
            zip(a, b).map { Int((Double($0) + Double($1 - $0) * part).rounded()) }
        }
        return mix(grey, mix([0xFF, 0x9F, 0x0A], [0xFF, 0x45, 0x3A], t), 0.5 + 0.5 * t)
    }

    /// With the next fast scheduled, the note under the ring names that one, so
    /// the last one's length goes inside the ring.
    static func lastInRing(last: Int?, next: Date?) -> String? {
        guard next != nil, let last = last else { return nil }
        return "Last \(last / 3600)h \(last / 60 % 60)m"
    }

    static func fast(_ fasting: WatchJSON, stages: [WatchJSON], now: Date) -> FastState? {
        guard fasting["hasActiveFast"] != nil else { return nil }
        if fasting["hasActiveFast"] as? Bool == true {
            let start = Date(timeIntervalSince1970: WatchProtocol.number(fasting["startedAtEpochMs"]) / 1000)
            let hour = Int(now.timeIntervalSince(start) / 3600)
            let stage = stages.last { WatchProtocol.int($0["hour"]) <= hour }
            return .running(start: start, target: WatchProtocol.int(fasting["targetSeconds"]),
                            stage: stage?["stageName"] as? String, message: stage?["shortMessage"] as? String)
        }
        let last = WatchProtocol.int(fasting["lastFastDurationSeconds"])
        let next = WatchProtocol.number(fasting["nextFastEpochMs"]) / 1000
        return .idle(last: last > 0 ? last : nil,
                     next: next > now.timeIntervalSince1970 ? Date(timeIntervalSince1970: next) : nil)
    }
}
