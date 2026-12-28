// What the set screen shows and how its values move. No SwiftUI, so
// tool/watch_logic_selftest.sh can check it.
import Foundation

/// One input of a set, in the order the logging metric declares them.
enum SetField {
    case weight, reps, duration, distance, calories

    /// The key on the set. Calories live inside the set's `setTypeMetaJson`.
    var key: String {
        switch self {
        case .weight: return "weight"
        case .reps: return "reps"
        case .duration: return "durationSeconds"
        case .distance: return "distanceM"
        case .calories: return "calories"
        }
    }
    var unit: String {
        switch self {
        case .weight: return "kg"
        case .reps: return "reps"
        case .duration: return "time"
        case .distance: return "m"
        case .calories: return "kcal"
        }
    }
}

/// Where the row of set blocks and its two arrows sits on the set screen, in
/// design units. The system's back and options buttons are bigger than the drawn
/// ones (they end 90 to 98 down), so the row starts below them.
enum SetRow {
    static let centre = 122.0
    static let leftX = 42.0
    static let rightX = 326.0
    /// The arrow's circle, and the square that takes the tap.
    static let arrow = 44.0
    static let touch = 56.0
    /// The block of the set on screen, and of the others.
    static let current = 50.0
    static let other = 40.0
    static let cardTop = 150.0
    static let cardBottom = 274.0
}

struct SetPosition: Equatable, Hashable {
    let exercise: Int
    let set: Int
}

extension WorkoutLogic {
    /// "30", "7.5", "32.25".
    static func number(_ value: Double) -> String {
        var text = String(format: "%.2f", value)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    static func value(_ value: Double, of field: SetField) -> String {
        guard field == .duration else { return number(value) }
        let seconds = max(0, Int(value.rounded()))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    /// The inputs of a `loggingMetric` id from the phone.
    static func fields(metric: String?) -> [SetField] {
        switch metric {
        case "reps": return [.reps]
        case "reps_time": return [.reps, .duration]
        case "time": return [.duration]
        case "distance": return [.distance]
        case "time_distance": return [.duration, .distance]
        case "weight_time": return [.weight, .duration]
        case "weight_distance": return [.weight, .distance]
        case "calories": return [.calories]
        case "time_calories": return [.duration, .calories]
        default: return [.weight, .reps]
        }
    }

    static func bump(_ field: SetField, _ value: Double, by steps: Int, fast: Bool, kind: LoadKind) -> Double {
        let step: Double
        switch field {
        case .weight: return bump(value, by: steps, fast: fast, kind: kind)
        case .reps: return min(999, max(0, value + Double(steps)))
        case .duration, .calories: step = fast ? 10 : 1
        case .distance: step = fast ? 50 : 5
        }
        var result = value
        for _ in 0..<abs(steps) {
            result = steps > 0
                ? ((result / step + 1e-6).rounded(.down) + 1) * step
                : ((result / step - 1e-6).rounded(.up) - 1) * step
        }
        return min(99_999, max(0, result))
    }

    /// A set that is not done yet starts from the plan, then the set before it,
    /// then what was lifted last time. A logged set is shown as it was logged.
    static func startingValues(set: WatchJSON, previous: [WatchJSON], template: WatchJSON) -> WatchJSON {
        guard set["completed"] as? Bool != true else { return set }
        var out = set
        // The phone keeps the plan in the template, not on the running sets.
        let plan = plannedRow(for: set, in: template)
        for key in ["targetWeightKg", "targetReps", "targetDistanceM", "targetRpe"] where out[key] == nil {
            out[key] = plan[key]
        }
        let done = previous.filter { $0["completed"] as? Bool == true }
        for (key, target, last) in [("weight", "targetWeightKg", "lastWeight"), ("reps", "targetReps", "lastReps"),
                                    ("distanceM", "targetDistanceM", ""), ("durationSeconds", "", ""),
                                    ("rpe", "targetRpe", "")] {
            guard WatchProtocol.number(out[key]) == 0 else { continue }
            let planned = WatchProtocol.number(out[target])
            // RPE is how a set felt, so only a planned one is carried over.
            let before = key == "rpe" ? 0 : done.reversed().map { WatchProtocol.number($0[key]) }.first { $0 > 0 } ?? 0
            let proposed = [planned, before, WatchProtocol.number(template[last])].first { $0 > 0 }
            if let proposed = proposed { out[key] = proposed }
        }
        return out
    }

    /// The plan's row for a set: the one with its id. Rows of a routine started
    /// on the watch have no ids, so there the set number counts.
    static func plannedRow(for set: WatchJSON, in template: WatchJSON) -> WatchJSON {
        let rows = template["plannedSets"] as? [WatchJSON] ?? []
        if let wire = set["wireId"] as? String, let row = rows.first(where: { $0["wireId"] as? String == wire }) {
            return row
        }
        let number = WatchProtocol.int(set["setIndex"])
        return rows.first { $0["wireId"] == nil && number > 0 && WatchProtocol.int($0["setIndex"]) == number } ?? [:]
    }

    /// "30 × 9" from the last workout with this exercise, or nothing.
    static func lastTime(_ template: WatchJSON, fields: [SetField]) -> String? {
        let weight = WatchProtocol.number(template["lastWeight"])
        let reps = WatchProtocol.number(template["lastReps"])
        guard fields.contains(.reps), reps > 0 else { return nil }
        if fields.contains(.weight) && weight > 0 { return "\(number(weight)) × \(number(reps))" }
        return "\(number(reps)) reps"
    }

    static func changeNote(_ value: Double, last: Double?) -> String {
        guard let last = last, last > 0 else { return "" }
        let difference = ((value - last) * 100).rounded() / 100
        if difference == 0 { return "Same as last" }
        return (difference > 0 ? "+" : "") + number(difference) + " on last"
    }

    /// Above the big weight: the plates for a barbell, else the change.
    static func loadNote(_ kg: Double, kind: LoadKind, last: Double?) -> String {
        if kind == .barbell {
            if kg == barWeight { return "Empty bar" }
            let side = platesPerSide(kg)
            if !side.isEmpty { return side.map(number).joined(separator: " + ") + " a side" }
        }
        return changeNote(kg, last: last)
    }

    /// Where the pin goes on a ten-plate stack, from `size`; 0 for no weight.
    static func stackPin(size: Double) -> Int {
        size > 0 ? max(1, Int((min(1, size) * 10).rounded())) : 0
    }

    /// Turns a finger's travel on the strip (points, negative to the left) into
    /// steps. `used` is how much of the travel those steps consumed. Dragging
    /// left goes up; a flick moves in equipment steps.
    static func drag(travel: Double, speed: Double) -> (steps: Int, used: Double, fast: Bool) {
        let fast = abs(speed) >= 200
        let unit = fast ? 14.0 : 5.5
        let count = Int(abs(travel) / unit)
        guard count > 0 else { return (0, 0, fast) }
        let direction = travel < 0 ? 1 : -1
        return (count * direction, Double(count) * unit * (travel < 0 ? -1 : 1), fast)
    }

    /// The set before or after, crossing into the neighbouring exercise.
    static func neighbour(counts: [Int], exercise: Int, set: Int, by delta: Int) -> SetPosition? {
        let all = counts.enumerated().flatMap { index, count in (0..<count).map { SetPosition(exercise: index, set: $0) } }
        guard let here = all.firstIndex(of: SetPosition(exercise: exercise, set: set)),
              all.indices.contains(here + delta) else { return nil }
        return all[here + delta]
    }

    /// Which set blocks fit, keeping the current one near the middle.
    static func blockWindow(count: Int, current: Int, max limit: Int = 5) -> Range<Int> {
        guard count > limit else { return 0..<Swift.max(0, count) }
        let start = Swift.min(Swift.max(current - limit / 2, 0), count - limit)
        return start..<(start + limit)
    }

    /// Exercise names that fit between the two round buttons. The movement is
    /// the last word of a name, so words go from the front.
    static func shortName(_ name: String) -> String {
        let limit = 15
        guard name.count > limit else { return name }
        let plain = name.replacingOccurrences(of: "\\s*\\([^)]*\\)", with: "", options: .regularExpression)
        guard plain.count > limit else { return plain }
        let equipment: Set<String> = ["barbell", "dumbbell", "cable", "machine", "kettlebell", "smith", "lever"]
        var words = plain.split(separator: " ").map(String.init)
        let bare = words.filter { !equipment.contains($0.lowercased()) }
        if !bare.isEmpty { words = bare }
        while words.count > 1 && words.joined(separator: " ").count > limit { words.removeFirst() }
        let short = words.joined(separator: " ")
        return short.prefix(1).uppercased() + short.dropFirst()
    }
}

// Rest.
extension WorkoutLogic {
    /// Picked on the watch, else what the phone plans, else 90. 0 is "no rest".
    static func restSeconds(_ exercise: WatchJSON) -> Int {
        let template = WatchProtocol.json(exercise["template"])
        for value in [exercise["restSeconds"], template["restSeconds"]] {
            if let seconds = value as? NSNumber { return seconds.intValue }
        }
        return 90
    }

    /// A running rest with its end moved by `seconds`, either way. Nil when
    /// nothing would be left of it, or none is running.
    static func adjustedRest(_ rest: WatchJSON, by seconds: Int, now: Int64) -> WatchJSON? {
        let old = Int64(WatchProtocol.number(rest["endsAtEpochMs"]))
        let end = old + Int64(seconds) * 1000
        guard old > now, end > now else { return nil }
        var out = rest
        out["endsAtEpochMs"] = end
        // What has passed stays passed, so the ring does not jump back.
        out["totalSeconds"] = max(WatchProtocol.int(rest["totalSeconds"]) + seconds, Int((end - now + 999) / 1000))
        return out
    }

    /// Of a rest changed on both devices, the later change wins. A rest the
    /// watch started by itself has no time, so the phone's plan replaces it.
    static func restWins(_ incoming: WatchJSON, over current: WatchJSON) -> Bool {
        let theirs = WatchProtocol.number(incoming["changedAtEpochMs"])
        return theirs == 0 || theirs >= WatchProtocol.number(current["changedAtEpochMs"])
    }

    /// Marks a set done or not; a set that was already done keeps its time.
    static func stamped(_ set: WatchJSON, wasCompleted: Bool, completed: Bool, now: Int64) -> WatchJSON {
        var out = set
        out["completed"] = completed
        if completed && !wasCompleted { out["completedAtEpochMs"] = now }
        return out
    }

    /// The ring as red, green, blue parts: red, orange, yellow, then green
    /// from nine tenths of the rest on.
    static func restColour(elapsed: Double) -> [Int] {
        let stops: [[Double]] = [[255, 69, 58], [255, 159, 10], [255, 214, 10], [48, 209, 88]]
        let at = min(2.999, max(0, elapsed) / 0.9 * 3)
        let index = Int(at), part = at - Double(index)
        return (0..<3).map { Int((stops[index][$0] + (stops[index + 1][$0] - stops[index][$0]) * part).rounded()) }
    }

    /// "30 kg × 10" for the set that comes next.
    static func setLine(_ values: WatchJSON, fields: [SetField]) -> String {
        let parts = fields.compactMap { field -> String? in
            let amount = WatchProtocol.number(values[field.key])
            guard amount > 0 else { return nil }
            switch field {
            case .weight: return number(amount) + " kg"
            case .reps: return fields.contains(.weight) && WatchProtocol.number(values["weight"]) > 0
                ? number(amount) : number(amount) + " reps"
            case .duration: return value(amount, of: .duration)
            case .distance: return number(amount) + " m"
            case .calories: return number(amount) + " kcal"
            }
        }
        return parts.joined(separator: " × ")
    }
}
