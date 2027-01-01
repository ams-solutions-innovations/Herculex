// Supersets and optional rests (ios/WatchShared/SupersetLogic.swift). The same
// cases as set_numbering_and_rest_rule_test.dart on the phone.
import Foundation

func supersetChecks() {
    func lift(_ group: Any, _ sets: String, rest: Int = 90) -> WatchJSON {
        ["supersetGroup": group, "restSeconds": rest,
         "sets": sets.map { ["completed": $0 == "x"] as WatchJSON }]
    }
    func at(_ exercise: Int, _ set: Int) -> SetPosition { SetPosition(exercise: exercise, set: set) }
    let none = NSNull()
    let all = WatchTraining()

    // A round: the partner's turn first, then the rest.
    var list = [lift(7, "x--"), lift(7, "---"), lift(none, "---")]
    expect(WorkoutLogic.afterLogging(list, at: at(0, 0), toPlan: true) == .go(at(1, 0)), "on to the partner")
    expect(WorkoutLogic.rest(after: 0, in: list, training: all) == 0, "no rest inside a round")
    expect(WorkoutLogic.currentExercise(list) == 1, "the overview says so too")
    list = [lift(7, "x--"), lift(7, "x--"), lift(none, "---")]
    expect(WorkoutLogic.afterLogging(list, at: at(1, 0), toPlan: true) == .go(at(0, 1)), "back for round two")
    expect(WorkoutLogic.rest(after: 1, in: list, training: all) == 90, "rest when the round is over")
    expect(WorkoutLogic.currentExercise(list) == 0)

    // Three in a round, and partners with fewer sets.
    list = [lift(7, "x-"), lift(7, "x-"), lift(7, "--")]
    expect(WorkoutLogic.afterLogging(list, at: at(1, 0), toPlan: true) == .go(at(2, 0)))
    list = [lift(7, "xx-"), lift(7, "x")]
    expect(WorkoutLogic.afterLogging(list, at: at(0, 1), toPlan: true) == .go(at(0, 2)), "only its own sets are left")
    expect(WorkoutLogic.rest(after: 0, in: list, training: all) == 90, "the sets left over rest")
    list = [lift(7, "xx"), lift(7, "xx"), lift(none, "--")]
    expect(WorkoutLogic.afterLogging(list, at: at(1, 1), toPlan: true) == .go(at(2, 0)), "the superset is done")

    // One by one when the phone's option is off.
    list = [lift(7, "x--"), lift(7, "---")]
    expect(WorkoutLogic.afterLogging(list, at: at(0, 0), toPlan: true, rotating: false) == .go(at(0, 1)))
    expect(WorkoutLogic.currentExercise(list, rotating: false) == 0)

    // Outside a superset nothing changes.
    list = [lift(none, "x-"), lift(none, "--")]
    expect(WorkoutLogic.afterLogging(list, at: at(0, 0), toPlan: true) == .go(at(0, 1)))
    expect(WorkoutLogic.partners(list, of: 0) == [0], "no group is not a group")
    expect(WorkoutLogic.rest(after: 9, in: list, training: all) == 0)

    // Rest between sets and between exercises switch off apart.
    let onlyExercises = WatchTraining(phone: ["training": ["restBetweenSets": false]])
    let onlySets = WatchTraining(phone: ["training": ["restBetweenExercises": false]])
    let mid = [lift(none, "x--")], last = [lift(none, "xxx")]
    expect(WorkoutLogic.rest(after: 0, in: mid, training: onlyExercises) == 0)
    expect(WorkoutLogic.rest(after: 0, in: last, training: onlyExercises) == 90)
    expect(WorkoutLogic.rest(after: 0, in: mid, training: onlySets) == 90)
    expect(WorkoutLogic.rest(after: 0, in: last, training: onlySets) == 0)
    expect(WorkoutLogic.rest(after: 0, in: [lift(none, "x-", rest: 0)], training: all) == 0, "a rest of zero is none")
    expect(WatchTraining(phone: [:]) == all, "an older phone app: as before")
}
