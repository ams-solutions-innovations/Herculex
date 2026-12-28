// Checks for Home and the body screens (ios/WatchShared/HomeLogic.swift and BodyLogic.swift).
import Foundation

private func workout(_ name: String, exercises: Int, today: Bool = false) -> WatchJSON {
    ["name": name, "today": today, "exercises": Array(repeating: ["name": "Row"] as WatchJSON, count: exercises)]
}

private func logged(_ done: [Bool]) -> WatchJSON { ["sets": done.map { ["completed": $0] as WatchJSON }] }

func homeChecks() {
    let isToday: (WatchJSON) -> Bool = { $0["today"] as? Bool == true }
    let routines = [workout("Pull A", exercises: 5), workout("Push A", exercises: 6, today: true)]

    // Home shows one card, never both.
    expect(HomeLogic.card(active: [logged([true, false]), logged([false])], workouts: routines, isToday: isToday)
           == .live(done: 1, total: 3), "a running workout wins over today's routine")
    expect(HomeLogic.card(active: nil, workouts: routines, isToday: isToday) == .today(1))
    expect(HomeLogic.card(active: nil, workouts: [routines[0]], isToday: isToday) == .browse(1), "nothing planned today")
    expect(HomeLogic.card(active: nil, workouts: [], isToday: isToday) == .browse(0), "no routines at all")
    expect(HomeLogic.card(active: nil, workouts: nil, isToday: isToday) == .noData, "nothing from the phone yet")
    expect(HomeLogic.card(active: [], workouts: nil, isToday: isToday) == .live(done: 0, total: 0), "a free workout with nothing in it")

    // A workout with nothing in it has no set to open, only the overview where
    // exercises are added. The set screen would call it finished.
    expect(HomeLogic.startedPath(exercises: 0) == ["active"])
    expect(HomeLogic.startedPath(exercises: 3) == ["active", "set"])

    // Three tiles under the card, in the member's order.
    expect(HomeTile.standard == [.workout, .food, .readiness, .water])
    expect(HomeLogic.shown(HomeTile.standard) == [.food, .readiness, .water])
    expect(HomeLogic.shown([.heart, .food, .workout, .fasting, .water]) == [.heart, .food, .fasting])
    expect(HomeLogic.workoutFirst(HomeTile.standard))
    expect(!HomeLogic.workoutFirst([.food, .workout]))

    // Tile values: nothing from the phone is nil, never a zero.
    expect(HomeLogic.food(eaten: 756, goal: 1800) == TileValue(text: 1044.formatted(), unit: "kcal left", fraction: 1044.0 / 1800))
    expect(HomeLogic.food(eaten: 1900, goal: 1800) == TileValue(text: (-100).formatted(), unit: "kcal left", fraction: 0), "over the goal")
    expect(HomeLogic.food(eaten: 0, goal: 0) == nil, "no goal means no data")
    expect(HomeLogic.readiness(["readiness_pct": 49, "status": "Moderate"]) == TileValue(text: "49%", unit: "Ready", fraction: 0.49))
    expect(HomeLogic.readiness(["readiness_pct": 0, "status": ""]) == nil, "the blank snapshot is not 0 %")
    expect(HomeLogic.readiness([:]) == nil)
    expect(HomeLogic.water(ml: 1250, goal: 2500) == TileValue(text: "1.25", unit: "litres", fraction: 0.5))
    expect(HomeLogic.water(ml: 500, goal: 2500)?.text == "0.5")
    expect(HomeLogic.water(ml: 2000, goal: 2500)?.text == "2.0")
    expect(HomeLogic.water(ml: 3000, goal: 2500)?.fraction == 1)
    expect(HomeLogic.water(ml: 0, goal: 0) == nil)
    let started = Int64(1_000_000_000)
    let running: WatchJSON = ["hasActiveFast": true, "startedAtEpochMs": started, "targetSeconds": 16 * 3600]
    expect(HomeLogic.fasting(running, now: started + 48_240_000)
           == TileValue(text: "13:24", unit: "fasting", fraction: 48_240.0 / 57_600))
    expect(HomeLogic.fasting(["hasActiveFast": false], now: started) == TileValue(text: "Off", unit: "fasting", fraction: 0))
    expect(HomeLogic.fasting([:], now: started) == nil)
    expect(HomeLogic.heart(average: 126) == TileValue(text: "126", unit: "average", fraction: 0.63))
    expect(HomeLogic.heart(average: nil) == nil)

    // Sets a routine plans, the same count a started workout gets.
    expect(HomeLogic.plannedSets(["targetSets": 4]) == 4)
    expect(HomeLogic.plannedSets(["targetSets": 4, "plannedSets": [WatchJSON(), WatchJSON()]]) == 2)
    expect(HomeLogic.plannedSets([:]) == 1)
    expect(HomeLogic.setCounts(["exercises": [["targetSets": 4], ["targetSets": 3]] as [WatchJSON]]) == [4, 3])
    expect(HomeLogic.setCounts([:]) == [])

    // The figure's white background goes; white inside the drawing stays.
    var pixels: [UInt8] = []
    for y in 0..<5 {
        for x in 0..<5 {
            let ring = (1...3).contains(x) && (1...3).contains(y) && !(x == 2 && y == 2)
            let level: UInt8 = ring ? 40 : (x == 0 && y == 0 ? 236 : 255)
            pixels += [level, level, level, 255]
        }
    }
    ArtLogic.clearBackground(&pixels, width: 5, height: 5)
    func alpha(_ x: Int, _ y: Int) -> UInt8 { pixels[(y * 5 + x) * 4 + 3] }
    expect(alpha(0, 0) == 0, "near white at the edge is background")
    expect(alpha(4, 2) == 0)
    expect(pixels[(2 * 5 + 4) * 4] == 0, "a cleared pixel is black too: the buffer is premultiplied")
    expect(alpha(1, 1) == 255, "the drawing stays")
    expect(alpha(2, 2) == 255, "enclosed white is part of the drawing")

    // The stopwatch on the live card.
    expect(HomeLogic.clock(1450) == "24:10")
    expect(HomeLogic.clock(3723) == "1:02:03")
    expect(HomeLogic.clock(-5) == "0:00")
}

func bodyChecks() {
    let rows: [WatchJSON] = [["muscle": "Lats", "sets": 10, "tonnage": 1200], ["muscle": "Chest", "sets": 14, "tonnage": 3000],
                             ["muscle": "Biceps", "sets": 6.5, "tonnage": 400]]
    let macros: WatchJSON = ["weekly_sets": 52, "weekly_tonnage": 5418, "weekly_volume_json": WatchProtocol.encode(rows)]

    guard let week = BodyLogic.week(macros) else { expect(false, "a week with sets"); return }
    expect(week.sets == 52)
    expect(week.tonnage == 5418)
    expect(week.muscles.map(\.muscle) == ["Chest", "Lats", "Biceps"], "most sets first")
    expect(week.line == "52 sets · Chest 14 · Lats 10")
    expect(week.load("Chest") == 1)
    expect(week.load("Lats") == 10.0 / 14)
    expect(week.load("Calves") == 0)
    expect(BodyLogic.week([:]) == nil, "nothing from the phone yet")
    expect(BodyLogic.week(["weekly_sets": 0, "weekly_volume_json": "[]"])?.line == "No sets yet this week")

    // Untrained is grey; more sets are redder.
    expect(BodyLogic.heat(0) == [0x33, 0x41, 0x5A])
    expect(BodyLogic.heat(1) == [0xFF, 0x45, 0x3A])
    let some = BodyLogic.heat(0.5)
    expect(some[0] > 0x33 && some[0] < 0xFF && some[1] > 0x41)

    // The phone's status names how tired the member is.
    expect(BodyLogic.readinessWord("FRESH") == "Fresh")
    expect(BodyLogic.readinessWord("MODERATE") == "Moderate")
    expect(BodyLogic.readinessWord("HIGH") == "Tired", "high fatigue is not high readiness")
    expect(BodyLogic.readinessWord("Recovering") == "Recovering", "an unknown word is shown as sent")

    // Fasting.
    let now = Date(timeIntervalSince1970: 1_000_000)
    let stages: [WatchJSON] = [["hour": 0, "stageName": "Fed", "shortMessage": "Digesting"],
                               ["hour": 12, "stageName": "Fat burning", "shortMessage": "Using stores"]]
    let start = Int64((1_000_000 - 13 * 3600) * 1000)
    expect(BodyLogic.fast(["hasActiveFast": true, "startedAtEpochMs": start, "targetSeconds": 57_600], stages: stages, now: now)
           == .running(start: Date(timeIntervalSince1970: TimeInterval(start / 1000)), target: 57_600,
                       stage: "Fat burning", message: "Using stores"))
    expect(BodyLogic.fast(["hasActiveFast": false, "lastFastDurationSeconds": 58_000, "nextFastEpochMs": 1_003_600_000],
                          stages: stages, now: now)
           == .idle(last: 58_000, next: Date(timeIntervalSince1970: 1_003_600)))
    expect(BodyLogic.fast(["hasActiveFast": false, "nextFastEpochMs": 900_000_000], stages: stages, now: now)
           == .idle(last: nil, next: nil), "a start time already gone is not next")
    expect(BodyLogic.fast([:], stages: stages, now: now) == nil)

    // With a fast scheduled the note says when; the last one moves into the ring.
    expect(BodyLogic.lastInRing(last: 58_000, next: Date()) == "Last 16h 6m")
    expect(BodyLogic.lastInRing(last: 58_000, next: nil) == nil, "the note already says it")
    expect(BodyLogic.lastInRing(last: nil, next: Date()) == nil)

    // What a button may send. The dialog remembers which fast it was opened
    // for: the phone can end it, or begin another, while the question is up.
    let clock: Int64 = 1_000_000_000
    let began: Int64 = 950_000_000
    let running: WatchJSON = ["hasActiveFast": true, "startedAtEpochMs": began, "targetSeconds": 57_600]
    let idle: WatchJSON = ["hasActiveFast": false, "lastFastDurationSeconds": 50_000]
    func send(_ action: FastAction, _ fasting: WatchJSON, _ startedAt: Int64?) -> WatchJSON? {
        BodyLogic.fastCommand(action, fasting: fasting, startedAt: startedAt, hours: 16, now: clock)
    }
    let start16 = send(.start, idle, nil)
    expect(start16?["action"] as? String == "start" && WatchProtocol.int(start16?["targetSeconds"]) == 57_600)
    expect(send(.start, running, nil) == nil, "one is already running")

    let end = send(.stop, running, began)
    expect(end?["action"] as? String == "stop" && end?["completed"] as? Bool == true)
    expect(WatchProtocol.number(end?["startedAtEpochMs"]) == Double(began))
    expect(WatchProtocol.number(end?["endedAtEpochMs"]) == Double(clock))

    let discard = send(.discard, running, began)
    expect(discard?["action"] as? String == "discard" && discard?["completed"] as? Bool == false)
    expect(WatchProtocol.number(discard?["startedAtEpochMs"]) == Double(began))

    expect(send(.stop, idle, began) == nil, "the phone ended it: nothing is started")
    expect(send(.discard, idle, began) == nil)
    expect(send(.stop, running, began - 3_600_000) == nil, "another fast is running now")
    expect(send(.discard, running, nil) == nil)
    // The phone's copy of the start drops the milliseconds.
    expect(send(.stop, running, began + 640) != nil)

    // The screen before the phone has answered.
    let saved = BodyLogic.fasting(running, after: [end!])
    expect(saved["hasActiveFast"] as? Bool == false && WatchProtocol.int(saved["lastFastDurationSeconds"]) == 50_000)
    let dropped = BodyLogic.fasting(running, after: [discard!])
    expect(dropped["hasActiveFast"] as? Bool == false)
    expect(dropped["lastFastDurationSeconds"] == nil, "a discarded fast is not the last fast")
    expect(dropped["startedAtEpochMs"] == nil)
    let keeps = BodyLogic.fasting(idle, after: [start16!, ["action": "discard"]])
    expect(WatchProtocol.int(keeps["lastFastDurationSeconds"]) == 50_000, "the one before it stays the last")
    let again = BodyLogic.fasting(idle, after: [start16!])
    expect(again["hasActiveFast"] as? Bool == true && WatchProtocol.number(again["startedAtEpochMs"]) == Double(clock))
    expect(BodyLogic.fasting(running, after: [["action": "later"]])["hasActiveFast"] as? Bool == true,
           "an action this watch does not know changes nothing")
}
