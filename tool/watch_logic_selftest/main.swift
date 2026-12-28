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

// The set screen.
expect(L.number(30) == "30" && L.number(7.5) == "7.5" && L.number(32.25) == "32.25" && L.number(102.25) == "102.25" && L.number(0) == "0")
expect(L.value(90, of: .duration) == "1:30" && L.value(5, of: .duration) == "0:05" && L.value(120, of: .distance) == "120")

expect(L.fields(metric: "weight_reps") == [.weight, .reps])
expect(L.fields(metric: "reps") == [.reps])
expect(L.fields(metric: "time_distance") == [.duration, .distance])
expect(L.fields(metric: "weight_time") == [.weight, .duration])
expect(L.fields(metric: "time_calories") == [.duration, .calories])
expect(L.fields(metric: nil) == [.weight, .reps])
expect(L.fields(metric: "something_new") == [.weight, .reps])

expect(L.bump(.reps, 10, by: 1, fast: true, kind: .stack) == 11, "reps never jump")
expect(L.bump(.reps, 0, by: -1, fast: false, kind: .stack) == 0)
expect(L.bump(.weight, 30, by: 1, fast: false, kind: .dumbbell) == 30.25)
expect(L.bump(.duration, 47, by: 1, fast: false, kind: .plate) == 48)
expect(L.bump(.duration, 47, by: 1, fast: true, kind: .plate) == 50)
expect(L.bump(.distance, 100, by: -1, fast: false, kind: .plate) == 95)
expect(L.bump(.distance, 100, by: 1, fast: true, kind: .plate) == 150)

// A set not done yet starts from the plan, then the set before, then last time.
let history: WatchJSON = ["lastWeight": 27.5, "lastReps": 9]
var start = L.startingValues(set: ["weight": 0, "reps": 0, "targetWeightKg": 30, "targetReps": 10], previous: [], template: history)
expect(WatchProtocol.number(start["weight"]) == 30 && WatchProtocol.number(start["reps"]) == 10)
start = L.startingValues(set: ["weight": 0, "reps": 0], previous: [["completed": true, "weight": 32.5, "reps": 8], ["completed": false, "weight": 50, "reps": 1]], template: history)
expect(WatchProtocol.number(start["weight"]) == 32.5 && WatchProtocol.number(start["reps"]) == 8)
start = L.startingValues(set: ["weight": 0, "reps": 0, "targetWeightKg": NSNull()], previous: [], template: history)
expect(WatchProtocol.number(start["weight"]) == 27.5 && WatchProtocol.number(start["reps"]) == 9)
start = L.startingValues(set: ["weight": 0, "reps": 0], previous: [], template: [:])
expect(WatchProtocol.number(start["weight"]) == 0 && WatchProtocol.number(start["reps"]) == 0, "never done stays empty")
start = L.startingValues(set: ["completed": true, "weight": 0, "reps": 12, "targetWeightKg": 30], previous: [], template: history)
expect(WatchProtocol.number(start["weight"]) == 0, "a logged set is shown as logged")

expect(L.lastTime(history, fields: [.weight, .reps]) == "27.5 × 9")
expect(L.lastTime(["lastReps": 12], fields: [.reps]) == "12 reps")
expect(L.lastTime(["lastWeight": 0, "lastReps": 12], fields: [.weight, .reps]) == "12 reps")
expect(L.lastTime([:], fields: [.weight, .reps]) == nil)
expect(L.lastTime(history, fields: [.duration]) == nil)

// The line above the big number.
expect(L.loadNote(85, kind: .barbell, last: 80) == "25 + 5 + 2.5 a side")
expect(L.loadNote(20, kind: .barbell, last: 80) == "Empty bar")
expect(L.loadNote(85.25, kind: .barbell, last: 80) == "+5.25 on last", "no plates make it")
expect(L.loadNote(32.25, kind: .dumbbell, last: 30) == "+2.25 on last")
expect(L.loadNote(30, kind: .dumbbell, last: 30) == "Same as last")
expect(L.loadNote(27.5, kind: .stack, last: 30) == "-2.5 on last")
expect(L.loadNote(27.5, kind: .stack, last: nil) == "")
expect(L.changeNote(11, last: 9) == "+2 on last" && L.changeNote(9, last: nil) == "")

expect(L.stackPin(size: 0) == 0 && L.stackPin(size: 0.0125) == 1, "any weight shows the first plate")
expect(L.stackPin(size: 0.5) == 5 && L.stackPin(size: 1) == 10)

// Sliding the strip: slowly in fine steps, a flick in equipment steps.
var drag = L.drag(travel: -12, speed: 60)
expect(drag.steps == 2 && !drag.fast && drag.used == -11, "\(drag)")
drag = L.drag(travel: 4, speed: 60)
expect(drag.steps == 0 && drag.used == 0, "small movements wait")
drag = L.drag(travel: -30, speed: 400)
expect(drag.steps == 2 && drag.fast && drag.used == -28, "\(drag)")
drag = L.drag(travel: 6, speed: -60)
expect(drag.steps == -1 && drag.used == 5.5, "dragging right goes down")

// Set blocks: previous and next cross into the neighbouring exercise.
expect(L.neighbour(counts: [3, 2], exercise: 0, set: 1, by: 1)! == SetPosition(exercise: 0, set: 2))
expect(L.neighbour(counts: [3, 2], exercise: 0, set: 2, by: 1)! == SetPosition(exercise: 1, set: 0))
expect(L.neighbour(counts: [3, 2], exercise: 1, set: 0, by: -1)! == SetPosition(exercise: 0, set: 2))
expect(L.neighbour(counts: [3, 0, 2], exercise: 0, set: 2, by: 1)! == SetPosition(exercise: 2, set: 0), "an exercise with no sets is skipped")
expect(L.neighbour(counts: [3, 2], exercise: 0, set: 0, by: -1) == nil)
expect(L.neighbour(counts: [3, 2], exercise: 1, set: 1, by: 1) == nil)
expect(L.blockWindow(count: 4, current: 3) == 0..<4)
expect(L.blockWindow(count: 12, current: 0) == 0..<5)
expect(L.blockWindow(count: 12, current: 6) == 4..<9)
expect(L.blockWindow(count: 12, current: 11) == 7..<12)

// Names fit between the two buttons: at most 15 characters.
expect(L.shortName("Bench press") == "Bench press")
expect(L.shortName("Weighted dips") == "Weighted dips")
expect(L.shortName("Incline dumbbell press") == "Incline press")
expect(L.shortName("Barbell bench press") == "Bench press")
expect(L.shortName("Incline Bench Press (Dumbbell)") == "Bench Press")
expect(L.shortName("Seated cable row") == "Seated row")
expect(L.shortName("Standing cable crunch") == "Standing crunch")
expect(L.shortName("Triceps pushdown") == "Pushdown")
expect(L.shortName("Bulgarian split squat") == "Split squat")

// Rest length: what was picked on the watch, else the phone's, else 90.
expect(L.restSeconds(["restSeconds": 120, "template": ["restSeconds": 60]]) == 120)
expect(L.restSeconds(["template": ["restSeconds": 60]]) == 60)
expect(L.restSeconds(["template": [:]]) == 90)
expect(L.restSeconds(["template": ["restSeconds": 0]]) == 0, "rest switched off stays off")

// Editing a logged set keeps its time; only a new one is stamped.
var stamp = L.stamped(["weight": 30], wasCompleted: false, completed: true, now: 1000)
expect(stamp["completed"] as? Bool == true && WatchProtocol.number(stamp["completedAtEpochMs"]) == 1000)
stamp = L.stamped(["weight": 32, "completedAtEpochMs": 500], wasCompleted: true, completed: true, now: 1000)
expect(WatchProtocol.number(stamp["completedAtEpochMs"]) == 500, "editing keeps the time it was done")
stamp = L.stamped(["weight": 30], wasCompleted: false, completed: false, now: 1000)
expect(stamp["completed"] as? Bool == false && stamp["completedAtEpochMs"] == nil)

// The ring goes red, orange, yellow, green.
expect(L.restColour(elapsed: 0) == [255, 69, 58])
expect(L.restColour(elapsed: 0.3) == [255, 159, 10])
expect(L.restColour(elapsed: 0.6) == [255, 214, 10])
expect(L.restColour(elapsed: 1) == [48, 209, 88])

expect(L.setLine(["weight": 30, "reps": 10], fields: [.weight, .reps]) == "30 kg × 10")
expect(L.setLine(["weight": 0, "reps": 12], fields: [.weight, .reps]) == "12 reps")
expect(L.setLine(["weight": 40, "durationSeconds": 60], fields: [.weight, .duration]) == "40 kg × 1:00")
expect(L.setLine(["distanceM": 200], fields: [.distance]) == "200 m")
expect(L.setLine([:], fields: [.weight, .reps]) == "")

// Continue opens the first set still to do.
let open2: [WatchJSON] = [["completed": true], ["completed": false], ["completed": false]]
expect(L.firstOpenSet(open2) == 1)
expect(L.firstOpenSet([["completed": true], ["completed": true]]) == 1, "all done: the last one")
expect(L.firstOpenSet([]) == 0)
expect(L.currentExercise([["sets": [["completed": true]]], ["sets": open2]]) == 1)
expect(L.currentExercise([["sets": [["completed": true]]], ["sets": [["completed": true]]]]) == 1)
expect(L.currentExercise([]) == 0)

// Set styles: the nine drawn ones first, then the rest of the watch's.
expect(SetStyle.all.count == 20)
expect(SetStyle.all.prefix(9).map(\.title) == ["Warm-up", "Standard", "Drop set", "Rest-pause", "Myo reps", "Partials", "Pause reps", "Negatives", "Forced reps"])
let known = ["standard", "drop", "rest_pause", "partials", "myo_reps", "pyramid", "forced", "cheat", "negatives", "pause", "mechanical_drop", "giant", "pre_exhaustion", "twenty_ones", "volume_20x60", "down_sets", "amrap", "emom", "for_time"]
expect(Set(SetStyle.all.map(\.id)) == Set(known + ["warmup"]), "no style lost")
var styled = SetStyle.all[0].apply(["setType": "drop"])
expect(styled["isWarmup"] as? Bool == true && styled["setType"] as? String == "standard")
styled = SetStyle.all[2].apply(styled)
expect(styled["isWarmup"] as? Bool == false && styled["setType"] as? String == "drop")
expect(SetStyle.of(["isWarmup": true]).title == "Warm-up" && SetStyle.of(["setType": "amrap"]).title == "AMRAP")
expect(SetStyle.of([:]).title == "Standard")

expect(L.nextRest(90) == 120 && L.nextRest(300) == 0 && L.nextRest(0) == 30 && L.nextRest(75) == 90)

expect(L.tools.map(\.id) == ["belt", "knee_sleeves", "wrist_wraps", "straps", "fat_grips", "chains"])
expect(L.toolsLabel([]) == "None" && L.toolsLabel(["straps"]) == "Straps" && L.toolsLabel(["belt", "chains"]) == "2 tools")

expect(L.roundRPE(8.26) == 8.5 && L.roundRPE(3) == 6 && L.roundRPE(11) == 10)
expect(L.repsLeft(8) == "2 reps left" && L.repsLeft(10) == "Nothing left" && L.repsLeft(8.5) == "1–2 reps left")
expect(!L.rpeEnabled(payload: [:], workouts: []), "off unless the phone says so")
expect(L.rpeEnabled(payload: ["rpeEnabled": true], workouts: []))
expect(L.rpeEnabled(payload: ["template": ["rpeEnabled": true]], workouts: []))
expect(L.rpeEnabled(payload: [:], workouts: [["rpeEnabled": true]]))
expect(!L.rpeEnabled(payload: ["rpeEnabled": false], workouts: [["rpeEnabled": true]]), "the running workout wins")

// Offering exercises: same muscle first, nothing already there.
let shelf: [WatchJSON] = [["catalogExerciseId": 1, "name": "Curl", "muscle": "Biceps"],
                          ["catalogExerciseId": 2, "name": "Press", "muscle": "Chest"],
                          ["catalogExerciseId": 3, "name": "Fly", "muscle": "Chest"],
                          ["catalogExerciseId": 4, "name": "Deadlift", "muscle": "Back"]]
expect(L.offer(shelf, muscles: ["Chest"], without: [["catalogExerciseId": 2]], search: "").map { $0["name"] as? String } == ["Fly", "Curl", "Deadlift"])
expect(L.offer(shelf, muscles: [], without: [], search: "  dead ").map { $0["name"] as? String } == ["Deadlift"])
expect(L.offer(shelf, muscles: [], without: [], search: "press fly").isEmpty)
let history2: [WatchJSON] = [["exercises": [["catalogExerciseId": 3, "lastWeight": 15, "lastReps": 12]]]]
expect(WatchProtocol.number(L.pastTemplate(shelf[2], in: history2)?["lastWeight"]) == 15)
expect(L.pastTemplate(shelf[0], in: history2) == nil)

// A swap never throws away sets already done.
var made = 0
let fresh: WatchJSON = ["wireId": "new", "template": ["name": "Press"], "sets": [["wireId": "n1", "weight": 0, "completed": false]]]
func ids() -> String { made += 1; return "id\(made)" }
let untouched: [WatchJSON] = [["template": ["name": "Squat"], "sets": [["completed": false], ["completed": false], ["completed": false]]]]
var after = L.swapping(untouched, at: 0, for: fresh, newId: ids)
expect(after.count == 1 && (after[0]["sets"] as? [WatchJSON])?.count == 3, "same number of sets")
expect(Set((after[0]["sets"] as? [WatchJSON] ?? []).compactMap { $0["wireId"] as? String }).count == 3, "each set its own id")
expect((after[0]["sets"] as? [WatchJSON])?.map { WatchProtocol.int($0["setIndex"]) } == [1, 2, 3])
let started: [WatchJSON] = [["template": ["name": "Squat"], "sets": [["completed": true], ["completed": false], ["completed": false]]]]
after = L.swapping(started, at: 0, for: fresh, newId: ids)
expect(after.count == 2 && (after[0]["sets"] as? [WatchJSON])?.count == 1, "done sets stay")
expect((after[1]["sets"] as? [WatchJSON])?.count == 2, "the rest move to the new one")
let finished: [WatchJSON] = [["template": ["name": "Squat"], "sets": [["completed": true]]]]
after = L.swapping(finished, at: 0, for: fresh, newId: ids)
expect(after.count == 2 && (after[1]["sets"] as? [WatchJSON])?.count == 1)

// The result tiles.
let done: WatchJSON = ["startedAtEpochMs": 1_000_000, "endedAtEpochMs": 1_000_000 + 52 * 60_000 + 20_000,
                       "activeEnergyKcal": 398.6,
                       "exercises": [["template": ["loggingMetric": "weight_reps"], "sets": [
                           ["weight": 30, "reps": 10, "completed": true],
                           ["weight": 20, "reps": 10, "completed": true, "isWarmup": true],
                           ["weight": 30, "reps": 10, "completed": false]]],
                                     ["template": ["loggingMetric": "time"], "sets": [["weight": 10, "reps": 5, "completed": true]]]],
                       "heartRate": ["average": 126, "highest": 153, "samples": [[0, 100], [5, 153]]]]
var result = L.result(WatchProtocol.decode(WatchProtocol.encode(done)))
expect(result.minutes == 52 && result.kcal == 399)
expect(result.setsDone == 3 && result.setsAll == 4)
expect(result.kgLifted == 300, "warm-ups and timed sets lift nothing")
expect(result.heart?.average == 126 && result.heart?.highest == 153 && result.heart?.samples == [[0, 100], [5, 153]])
result = L.result([:])
expect(result.minutes == 0 && result.setsAll == 0 && result.heart == nil, "no heart tiles without heart rate")

// A record needs history: the best the phone knows, never just today.
let past: WatchJSON = ["bestOneRepMaxKg": 40, "lastWeight": 30, "lastReps": 9]
expect(L.record(template: [:], set: ["weight": 100, "reps": 5], previous: []) == nil, "never done, no record")
var record = L.record(template: past, set: ["weight": 36, "reps": 6], previous: [])
expect(record != nil && abs((record?.kg ?? 0) - 42.5) < 0.6 && abs((record?.gain ?? 0) - 2.5) < 0.6)
expect(L.record(template: past, set: ["weight": 30, "reps": 10], previous: []) == nil, "under the best")
expect(L.record(template: past, set: ["weight": 36, "reps": 6, "isWarmup": true], previous: []) == nil)
expect(L.record(template: past, set: ["weight": 36, "reps": 6], previous: [["weight": 36, "reps": 6, "completed": true]]) == nil, "once only")
expect(L.record(template: ["bestOneRepMaxKg": 40, "lastWeight": 45, "lastReps": 3], set: ["weight": 36, "reps": 6], previous: []) == nil,
       "a typed-in best under what was lifted last time")
expect(L.record(template: ["bestOneRepMaxKg": 40, "loggingMetric": "weight_time"], set: ["weight": 60, "reps": 6], previous: []) == nil)

// What "Keep in routine" lists.
let rows = L.changeRows(L.Changes(setsLeft: 0, added: ["Overhead press"], swapped: ["Pec deck"], extraSets: ["Incline press": 2, "Cable fly": 1]))
expect(rows.map(\.badge) == ["+1 set", "+2 sets", "New", "Swap"])
expect(rows.map(\.name) == ["Cable fly", "Incline press", "Overhead press", "Pec deck"])

// What the finished workout carries to the phone.
let savedRoutine: WatchJSON = ["routineId": 7, "edits": ["added": [["name": "Press"]]]]
var closed = L.closing(["exercises": []], now: 5_000, energy: 12, heart: HeartSummary.make([[0, 120]]),
                       routine: savedRoutine, keepInRoutine: true, notes: ["Set 1: Felt heavy"])
expect(closed["endedAtEpochMs"] as? Int64 == 5_000 && WatchProtocol.number(closed["activeEnergyKcal"]) == 12)
expect(closed["keepInRoutine"] as? Bool == true && WatchProtocol.int(closed["routineId"]) == 7)
expect(RoutineEdits.added(WatchProtocol.json(closed["routineEdits"])).count == 1)
expect(closed["notes"] as? [String] == ["Set 1: Felt heavy"])
expect(WatchProtocol.json(closed["heartRate"])["highest"] as? Int == 120)
closed = L.closing(["exercises": []], now: 5_000, energy: 0, heart: nil, routine: savedRoutine, keepInRoutine: false, notes: [])
expect(closed["keepInRoutine"] == nil && closed["routineEdits"] == nil && closed["notes"] == nil && closed["heartRate"] == nil)
closed = L.closing([:], now: 1, energy: 0, heart: nil, routine: [:], keepInRoutine: true, notes: [])
expect(closed["keepInRoutine"] == nil, "a free workout has no routine to keep")

// The heart graph: highest at the top, lowest a little above the bottom.
let beats = [[10, 100], [15, 140], [30, 120]]
expect(HeartSummary.plot(beats).map { $0[0] } == [0, 0.25, 1])
expect(HeartSummary.plot(beats)[1][1] == 0 && abs(HeartSummary.plot(beats)[0][1] - 40.0 / 48) < 0.001)
expect(HeartSummary.plot([[3, 90]]) == [[0.5, 0]])
expect(HeartSummary.plot([]).isEmpty)
expect(abs(HeartSummary.height(120, in: beats) - 20.0 / 48) < 0.001)

if failures == 0 { print("all passed") } else { print("\(failures) failed"); exit(1) }
