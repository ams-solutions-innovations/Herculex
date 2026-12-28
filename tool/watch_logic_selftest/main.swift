// Self-test for the watch rules (ios/WatchShared/WorkoutLogic.swift and HeartSummary.swift).
// Run: tool/watch_logic_selftest.sh
import Foundation

var failures = 0
func expect(_ ok: Bool, _ what: String = "", line: Int = #line) {
    if !ok { failures += 1; print("FAIL (line \(line)) \(what)") }
}
typealias L = WorkoutLogic

// Weight colours against the member's best.
expect(L.colour(kg: 20, best: 100) == .blue)
expect(L.colour(kg: 50, best: 100) == .green)
expect(L.colour(kg: 60, best: 100) == .yellow)
expect(L.colour(kg: 70, best: 100) == .orange)
expect(L.colour(kg: 78, best: 100) == .red)
expect(L.colour(kg: 85, best: 100) == .brown)
expect(L.colour(kg: 92, best: 100) == .purple)
expect(L.colour(kg: 100, best: 100) == .purple)
expect(L.colour(kg: 100.25, best: 100) == .black)
expect(L.colour(kg: 60, best: 0) == .blue, "no best yet is blue")

// The drawing grows with the weight.
expect(L.size(kg: 20, best: 100, kind: .barbell) == 0, "empty bar has no plates")
expect(L.size(kg: 100, best: 100, kind: .barbell) == 1)
expect(L.size(kg: 150, best: 100, kind: .stack) == 1)
expect(L.size(kg: 40, best: 0, kind: .stack) > L.size(kg: 10, best: 0, kind: .stack), "grows without a best")

// Equipment names the phone sends.
expect(LoadKind(equipment: "barbell") == .barbell)
expect(LoadKind(equipment: "Barbell") == .barbell)
expect(LoadKind(equipment: "dumbbell") == .dumbbell)
expect(LoadKind(equipment: "kettlebell") == .dumbbell)
expect(LoadKind(equipment: "cable") == .stack)
expect(LoadKind(equipment: "machine_selectorized") == .stack)
expect(LoadKind(equipment: "machine_plate") == .plate)
expect(LoadKind(equipment: "smith") == .plate)
expect(LoadKind(equipment: "other_bar") == .plate, "special bars have no 20 kg floor")
expect(LoadKind(equipment: nil) == .plate)

// Steps.
expect(L.bump(30, by: 1, fast: false, kind: .dumbbell) == 30.25)
expect(L.bump(30.25, by: 1, fast: true, kind: .dumbbell) == 32)
expect(L.bump(32, by: -1, fast: true, kind: .dumbbell) == 30)
expect(L.bump(30.25, by: -1, fast: true, kind: .stack) == 30)
expect(L.bump(20, by: -1, fast: false, kind: .barbell) == 20, "bar is the floor")
expect(L.bump(0, by: -1, fast: false, kind: .stack) == 0)
expect(L.bump(15, by: -1, fast: false, kind: .barbell) == 14.75, "a lighter logged bar still goes down")
expect(L.bump(10, by: 3, fast: true, kind: .stack) == 17.5)

// Plates per side of a 20 kg bar; nothing when plates cannot make the number.
expect(L.platesPerSide(85) == [25, 5, 2.5])
expect(L.platesPerSide(20) == [])
expect(L.platesPerSide(85.25) == [])

// Rest, tired to ready.
expect(L.rest(remaining: 84, total: 90) == .tired)
expect(L.rest(remaining: 44, total: 90) == .recovering)
expect(L.rest(remaining: 12, total: 90) == .almostReady)
expect(L.rest(remaining: 4.5, total: 90) == .ready)
expect(L.rest(remaining: 2.4, total: 90) == .count(3))
expect(L.rest(remaining: 0, total: 90) == .done)

expect(abs(L.oneRepMax(100, 1) - 100) < 0.001)
expect(L.oneRepMax(100, 5) > 112 && L.oneRepMax(100, 5) < 118)
expect(L.oneRepMax(0, 5) == 0)

// Heart rate summary.
expect(HeartSummary.make([]) == nil)
expect(HeartSummary.make([[0, 0], [5, 0]]) == nil, "no readings, no summary")
expect(HeartSummary.make([[0, 100], [5, 140]])?.average == 120)
var long: [[Int]] = (0..<1000).map { [$0 * 5, 100 + $0 % 30] }
long[731][1] = 191
let short = HeartSummary.make(long)!
expect(short.samples.count <= 120, "\(short.samples.count) points")
expect(short.highest == 191)
expect(short.samples.contains { $0[1] == 191 }, "the peak survives shortening")
expect(zip(short.samples, short.samples.dropFirst()).allSatisfy { $0[0] <= $1[0] }, "time order kept")
expect((short.json["samples"] as? [[Int]])?.count == short.samples.count)

// What the finish screens ask about.
let squat: WatchJSON = ["catalogExerciseId": 1, "slug": "squat", "name": "Squat"]
let press: WatchJSON = ["catalogExerciseId": 2, "slug": "press", "name": "Press"]
let curl: WatchJSON = ["catalogExerciseId": 3, "slug": "curl", "name": "Curl"]
func payload(_ completed: [Bool]) -> WatchJSON {
    ["exercises": [["template": squat, "sets": completed.map { ["completed": $0] }]]]
}

var changes = L.changes(payload: payload([true, false]), edits: [:])
expect(changes.setsLeft == 1 && changes.added.isEmpty && changes.swapped.isEmpty && changes.extraSets.isEmpty)
expect(!changes.touchesRoutine, "a skipped set does not touch the routine")

var edits = RoutineEdits.setAdded([:], squat)
edits = RoutineEdits.added(edits, curl)
changes = L.changes(payload: payload([true]), edits: edits)
expect(changes.extraSets == ["Squat": 1])
expect(changes.added == ["Curl"] && changes.swapped.isEmpty)
expect(changes.touchesRoutine)

// A set added to a new exercise is part of adding it, not an extra set.
expect(L.changes(payload: payload([true]), edits: RoutineEdits.setAdded(edits, curl)).extraSets == ["Squat": 1])
// Deleting the added set, or the added exercise, takes the question back.
var undone = RoutineEdits.setRemoved(edits, squat)
undone = RoutineEdits.removed(undone, curl)
expect(!L.changes(payload: payload([true]), edits: undone).touchesRoutine)

var swapped = RoutineEdits.swapped([:], from: squat, to: press)
changes = L.changes(payload: payload([true]), edits: swapped)
expect(changes.swapped == ["Press"] && changes.added.isEmpty)
// Swapping twice keeps the routine's own exercise as the origin.
swapped = RoutineEdits.swapped(swapped, from: press, to: curl)
expect((swapped["swapped"] as? [WatchJSON])?.count == 1)
expect(WatchProtocol.json((swapped["swapped"] as? [WatchJSON])?.first?["from"])["name"] as? String == "Squat")
expect(!L.changes(payload: payload([true]), edits: RoutineEdits.swapped(swapped, from: curl, to: squat)).touchesRoutine,
       "swapping back is no change")
// Removing a swapped-in exercise never removes anything from the routine.
expect(!L.changes(payload: payload([true]), edits: RoutineEdits.removed(swapped, curl)).touchesRoutine)
// Swapping an added exercise is still just an added one.
let readded = RoutineEdits.swapped(RoutineEdits.added([:], curl), from: curl, to: press)
expect(L.changes(payload: payload([true]), edits: readded).added == ["Press"])
expect(L.changes(payload: payload([true]), edits: readded).swapped.isEmpty)

let clean = L.changes(payload: payload([true]), edits: [:])
let skipped = L.changes(payload: payload([false]), edits: [:])
let grown = L.changes(payload: payload([true]), edits: edits)
expect(L.nextStep(clean, routineId: "4", setsConfirmed: false) == .result)
expect(L.nextStep(skipped, routineId: "4", setsConfirmed: false) == .askSets)
expect(L.nextStep(skipped, routineId: "4", setsConfirmed: true) == .result)
expect(L.nextStep(grown, routineId: "4", setsConfirmed: false) == .askKeep)
expect(L.nextStep(grown, routineId: nil, setsConfirmed: true) == .result, "free workouts are never asked")

// The log kept while the workout runs: one reading per 5 seconds.
var log: [[Int]] = []
for (second, bpm) in [(0, 100), (2, 101), (5, 0), (6, 110), (11, 120), (3, 130), (16, 125)] {
    log = HeartLog.append(log, second: second, bpm: bpm)
}
expect(log == [[0, 100], [6, 110], [11, 120], [16, 125]], "\(log)")
expect(HeartLog.append([], second: -4, bpm: 90) == [], "clock moved backwards")

if failures == 0 { print("all passed") } else { print("\(failures) failed"); exit(1) }
