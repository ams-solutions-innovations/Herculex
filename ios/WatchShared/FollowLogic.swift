// Where the set screen goes: after a set, after a swap, and when the list
// changes under it. No SwiftUI, so tool/watch_logic_selftest.sh can check it.
import Foundation

enum AfterSet: Equatable {
    case go(SetPosition), finish, overview
}

/// Which exercise and set a place in the list stands for.
struct ExerciseMark: Equatable {
    let wireId: String
    /// The catalogue id, else the name: what survives new row ids.
    let movement: String
    let sets: [String]
}

extension WorkoutLogic {
    /// An exercise added by hand has no plan, so it gets the usual three sets.
    static func added(_ template: WatchJSON) -> WatchJSON {
        guard WatchProtocol.int(template["targetSets"]) == 0,
              (template["plannedSets"] as? [WatchJSON] ?? []).isEmpty else { return template }
        var out = template
        out["targetSets"] = 3
        return out
    }

    /// The next open set, else one skipped earlier. `rotating`: inside a
    /// superset that is the partner's. With none left the workout ends by
    /// itself only if it went to plan; otherwise more may still come.
    static func afterLogging(_ exercises: [WatchJSON], at here: SetPosition, toPlan: Bool,
                             rotating: Bool = true) -> AfterSet {
        if rotating, let mate = nextInSuperset(exercises, after: here.exercise), mate != here.exercise {
            return .go(SetPosition(exercise: mate, set: firstOpenSet(exercises[mate]["sets"] as? [WatchJSON] ?? [])))
        }
        let open = exercises.enumerated().flatMap { index, exercise in
            (exercise["sets"] as? [WatchJSON] ?? []).enumerated()
                .filter { $0.element["completed"] as? Bool != true }
                .map { SetPosition(exercise: index, set: $0.offset) }
        }
        let later = open.first { ($0.exercise, $0.set) > (here.exercise, here.set) }
        if let next = later ?? open.first { return .go(next) }
        return toPlan ? .finish : .overview
    }

    static func marks(_ exercises: [WatchJSON]) -> [ExerciseMark] {
        exercises.map { exercise in
            let template = WatchProtocol.json(exercise["template"])
            let catalogue = (template["catalogExerciseId"] as? NSNumber)?.stringValue
                ?? template["catalogExerciseId"] as? String
            return ExerciseMark(wireId: exercise["wireId"] as? String ?? "",
                                movement: catalogue ?? template["name"] as? String ?? "",
                                sets: (exercise["sets"] as? [WatchJSON] ?? []).map { $0["wireId"] as? String ?? "" })
        }
    }

    /// Where `position` of the old list is in the new one; nil when its
    /// exercise is gone.
    static func follow(_ position: SetPosition, from: [ExerciseMark], to: [ExerciseMark]) -> SetPosition? {
        guard from.indices.contains(position.exercise) else { return nil }
        let old = from[position.exercise]
        let same = to.indices.filter { to[$0].movement == old.movement }
        guard let exercise = to.indices.first(where: { !old.wireId.isEmpty && to[$0].wireId == old.wireId })
                ?? same.min(by: { abs($0 - position.exercise) < abs($1 - position.exercise) }) else { return nil }
        let sets = to[exercise].sets
        let id = old.sets.indices.contains(position.set) ? old.sets[position.set] : ""
        let set = (id.isEmpty ? nil : sets.firstIndex(of: id)) ?? min(position.set, max(0, sets.count - 1))
        return SetPosition(exercise: exercise, set: set)
    }

    /// The first set still to do of the exercise a swap put in.
    static func focus(afterSwapping fresh: WatchJSON, in exercises: [WatchJSON]) -> SetPosition? {
        guard let wire = fresh["wireId"] as? String,
              let index = exercises.firstIndex(where: { $0["wireId"] as? String == wire }) else { return nil }
        return SetPosition(exercise: index, set: firstOpenSet(exercises[index]["sets"] as? [WatchJSON] ?? []))
    }

    /// What stands at `position`: the exercise row and the set.
    static func identity(_ position: SetPosition, in exercises: [WatchJSON]) -> String {
        let marks = marks(exercises)
        guard marks.indices.contains(position.exercise) else { return "" }
        let mark = marks[position.exercise]
        let set = mark.sets.indices.contains(position.set) ? mark.sets[position.set] : ""
        return [mark.wireId, mark.movement, set].joined(separator: "|")
    }

    /// Stamps what this edit changed, so the phone takes it over its own copy.
    /// A set's details have their own stamp: editing them must not carry a
    /// done or not done the phone has since changed.
    static func versions(before: WatchJSON, after: WatchJSON, newStamp: WatchJSON) -> WatchJSON {
        var out = WatchProtocol.json(after["syncVersions"])
        for (field, key) in [("weight", "weight"), ("reps", "reps"), ("completion", "completed"),
                             ("details", "setTypeMetaJson")] {
            if WatchProtocol.encode(["v": before[key] ?? NSNull()]) != WatchProtocol.encode(["v": after[key] ?? NSNull()]) {
                out[field] = newStamp
            }
        }
        return out
    }
}
