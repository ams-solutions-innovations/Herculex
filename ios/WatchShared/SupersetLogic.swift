// Supersets and the rest a set earns. The phone's rules are in rest_rule.dart
// and next_exercise.dart; both sides say the same. No SwiftUI, so
// tool/watch_logic_selftest.sh can check it.
import Foundation

/// The workout options only the phone changes.
struct WatchTraining: Equatable {
    var restBetweenSets = true
    var restBetweenExercises = true
    /// Go to the superset partner after a set.
    var supersetScroll = true

    init() {}

    /// A phone that says nothing about them has them all on.
    init(phone: WatchJSON) {
        let saved = WatchProtocol.json(phone["training"])
        func on(_ key: String) -> Bool { saved[key] as? Bool != false }
        restBetweenSets = on("restBetweenSets")
        restBetweenExercises = on("restBetweenExercises")
        supersetScroll = on("supersetScroll")
    }
}

extension WorkoutLogic {
    private static func group(_ exercise: WatchJSON) -> String? {
        (exercise["supersetGroup"] as? NSNumber)?.stringValue ?? exercise["supersetGroup"] as? String
    }

    private static func progress(_ exercise: WatchJSON) -> (done: Int, open: Int) {
        let sets = exercise["sets"] as? [WatchJSON] ?? []
        let done = sets.filter { $0["completed"] as? Bool == true }.count
        return (done, sets.count - done)
    }

    /// The exercises done in one round with `index`, itself included.
    static func partners(_ exercises: [WatchJSON], of index: Int) -> [Int] {
        guard exercises.indices.contains(index), let mine = group(exercises[index]) else { return [index] }
        return exercises.indices.filter { group(exercises[$0]) == mine }
    }

    /// The partner that is up after a set of `index`: the next one in the round
    /// with open sets, itself when only it has some left. Nil outside a
    /// superset, or when the superset is done.
    static func nextInSuperset(_ exercises: [WatchJSON], after index: Int) -> Int? {
        let mates = partners(exercises, of: index)
        guard mates.count > 1, let here = mates.firstIndex(of: index) else { return nil }
        return (1...mates.count).lazy.map { mates[(here + $0) % mates.count] }
            .first { progress(exercises[$0]).open > 0 }
    }

    /// Seconds of rest after a finished set of `index`; 0 is none. Inside a
    /// superset the rest comes when the round is over. The rest after the last
    /// open set of the exercise, or of its superset, is the one between exercises.
    static func rest(after index: Int, in exercises: [WatchJSON], training: WatchTraining) -> Int {
        guard exercises.indices.contains(index) else { return 0 }
        let mates = partners(exercises, of: index).map { ($0, progress(exercises[$0])) }
        let done = progress(exercises[index]).done
        if mates.contains(where: { $0.0 != index && $0.1.open > 0 && $0.1.done < done }) { return 0 }
        let more = mates.contains { $0.1.open > 0 }
        guard more ? training.restBetweenSets : training.restBetweenExercises else { return 0 }
        return max(0, restSeconds(exercises[index]))
    }
}
