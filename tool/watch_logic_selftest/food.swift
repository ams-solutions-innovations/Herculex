// Checks for the food screens and the watch face pieces
// (ios/WatchShared/FoodLogic.swift and FaceLogic.swift).
import Foundation

private let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}()

private func at(_ hour: Int, _ minute: Int = 0) -> Date {
    utc.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: hour, minute: minute))!
}

private let fourMeals = ["breakfast", "lunch", "dinner", "snack"]

func foodChecks() {
    // Bars are empty at 0, and empty without a goal (they used to show full).
    expect(FoodLogic.share(0, of: 200) == 0)
    expect(FoodLogic.share(74, of: 0) == 0, "no goal is an empty bar, not a full one")
    expect(FoodLogic.share(100, of: 200) == 0.5)
    expect(FoodLogic.share(300, of: 200) == 1)
    expect(FoodLogic.share(-5, of: 200) == 0)

    // The meal follows the time of day.
    let byTime: [(Int, Int, String)] = [(3, 59, "snack"), (4, 0, "breakfast"), (10, 29, "breakfast"), (10, 30, "lunch"),
                                        (14, 59, "lunch"), (15, 0, "snack"), (17, 29, "snack"), (17, 30, "dinner"),
                                        (21, 59, "dinner"), (22, 0, "snack")]
    for (hour, minute, key) in byTime {
        expect(FoodLogic.meal(at: at(hour, minute), calendar: utc, slots: fourMeals) == key, "\(hour):\(minute) is \(key)")
    }
    // The member can remove meals; the nearest one left is offered.
    expect(FoodLogic.meal(at: at(16), calendar: utc, slots: ["breakfast", "lunch", "dinner"]) == "dinner")
    expect(FoodLogic.meal(at: at(23), calendar: utc, slots: ["breakfast", "lunch", "dinner"]) == "dinner")
    expect(FoodLogic.meal(at: at(8), calendar: utc, slots: ["lunch", "dinner"]) == "lunch")
    expect(FoodLogic.meal(at: at(8), calendar: utc, slots: ["custom_shake_1"]) == "custom_shake_1")
    expect(FoodLogic.meal(at: at(8), calendar: utc, slots: []) == "breakfast", "nothing from the phone yet")

    // A food goes back to the meal it was last logged to, if that meal still exists.
    expect(FoodLogic.meal(for: ["lastMealKey": "breakfast"], at: at(19), calendar: utc, slots: fourMeals) == "breakfast")
    expect(FoodLogic.meal(for: ["lastMealKey": "gone"], at: at(19), calendar: utc, slots: fourMeals) == "dinner")
    expect(FoodLogic.meal(for: [:], at: at(12), calendar: utc, slots: fourMeals) == "lunch")

    // The meals offered: the phone's own list, the built-in four before it has sent one.
    expect(FoodLogic.slots([:]).map(\.key) == fourMeals)
    expect(FoodLogic.slots(["mealSlots": [["key": "a", "label": "Shake"]]]) == [MealChoice(key: "a", label: "Shake")])

    // What a logged food carries to the phone.
    let yoghurt: WatchJSON = ["foodId": 7, "portionAmount": 200, "portionUnit": "g", "kcal": 146]
    let logged = FoodLogic.quickAdd(yoghurt, portions: 1.5, meal: "lunch")
    expect(logged["mealKey"] as? String == "lunch" && WatchProtocol.int(logged["foodId"]) == 7)
    expect(WatchProtocol.number(logged["portionAmount"]) == 300 && logged["portionUnit"] as? String == "g")
    expect(logged["recipeId"] == nil)
    let recipe = FoodLogic.quickAdd(["recipeId": 3, "portionAmount": 1, "portionUnit": "serving"], portions: 2, meal: "dinner")
    expect(WatchProtocol.int(recipe["recipeId"]) == 3 && WatchProtocol.number(recipe["portionAmount"]) == 2,
           "a recipe is counted in servings")

    expect(FoodLogic.line(["portionLabel": "200 g", "kcal": 146]) == "200 g · 146 kcal")
    expect(FoodLogic.line(["kcal": 90]) == "portion · 90 kcal")

    // A row is known by its food, so a list that reorders after a log keeps the
    // tick and an open portion screen with the food they belong to.
    let rows = FoodLogic.rows([["foodId": 7], ["recipeId": 7], ["foodId": 7, "name": "again"], ["foodId": 8]])
    expect(rows.map(\.id) == ["f7", "r7", "f8"])

    // The week: seven bars against the goal line.
    let trends: [WatchJSON] = [["date": "2026-12-27", "day": "Sun", "protein": 195, "water": 500],
                               ["date": "2026-12-28", "day": "Mon", "protein": 10, "water": 0]]
    let week = FoodLogic.week(trends, .protein, today: "2026-12-28", todayValue: 74, goal: 200)
    expect(week?.days == [WeekDay(name: "Sun", amount: "195", height: 0.975, today: false),
                          WeekDay(name: "Mon", amount: "74", height: 0.37, today: true)],
           "today's bar includes what is still waiting on the watch")
    expect(week?.days.map(\.label) == ["S", "M"])
    expect(week?.goalHeight == 1)
    let over = FoodLogic.week(trends, .protein, today: "2026-12-29", todayValue: 0, goal: 100)
    expect(over?.days.first?.height == 1 && over?.goalHeight == 100.0 / 195, "a day over the goal sets the scale")
    expect(over?.days.contains { $0.today } == false, "an old snapshot marks no day as today")
    expect(FoodLogic.week(trends, .water, today: "2026-12-28", todayValue: 250, goal: 2500)?.days.map(\.height) == [0.2, 0.1])
    expect(FoodLogic.week([], .protein, today: "2026-12-28", todayValue: 0, goal: 200) == nil, "no history is not seven zeros")

    expect(Nutrient.protein.amount(74) == "74" && Nutrient.calories.amount(1044) == 1044.formatted())
    expect(Nutrient.water.amount(1250) == "1.25" && Nutrient.water.unit == "litres")
}

private func running(_ done: [[Bool]], started: Double = 1_000_000) -> WatchJSON {
    ["payload": ["startedAtEpochMs": started,
                 "exercises": done.map { ["sets": $0.map { ["completed": $0] as WatchJSON }] as WatchJSON }] as WatchJSON]
}

func faceChecks() {
    let day = "2026-12-28"
    let routines: [WatchJSON] = [["name": "Pull A", "exercises": [["name": "Row"]]],
                                 ["name": "Push A", "scheduledToday": true, "scheduledDate": day,
                                  "exercises": [["name": "a"], ["name": "b"]]]]

    // "7 of 19 sets" while training.
    let live = FaceLogic.workout(active: running([[true, true, false], [false, false]]), workouts: routines, day: day)
    expect(live == .live(done: 2, total: 5, since: Date(timeIntervalSince1970: 1000),
                         exercises: [FaceColumn(done: 2, total: 3), FaceColumn(done: 0, total: 2)]))
    expect(FaceLogic.workout(active: [:], workouts: routines, day: day) == .today(name: "Push A", exercises: 2))
    expect(FaceLogic.workout(active: [:], workouts: routines, day: "2026-12-29") == .idle, "yesterday's plan is not today's")
    expect(FaceLogic.workout(active: [:], workouts: nil, day: day) == .idle)

    let macros: WatchJSON = ["day": day, "calories": 756, "calorie_goal": 1800, "protein": 74, "protein_goal": 200,
                             "water_ml": 0, "water_goal": 2500, "weekly_sets": 52]
    let cache: WatchJSON = ["macros": macros, "cns": ["readiness_pct": 49, "status": "MODERATE"]]
    let noon = at(12)
    expect(FaceLogic.piece("calories", cache: cache, day: day, now: noon)
           == FacePiece(text: 1044.formatted(), unit: "kcal left", fraction: 1044.0 / 1800))
    expect(FaceLogic.piece("protein", cache: cache, day: day, now: noon) == FacePiece(text: "74", unit: "g", fraction: 0.37))
    expect(FaceLogic.piece("water_ml", cache: cache, day: day, now: noon) == FacePiece(text: "0.0", unit: "litres", fraction: 0))
    expect(FaceLogic.piece("cns", cache: cache, day: day, now: noon) == FacePiece(text: "49", unit: "% ready", fraction: 0.49))
    expect(FaceLogic.piece("weekly_sets", cache: cache, day: day, now: noon) == FacePiece(text: "52", unit: "sets", fraction: 0))

    // Nothing from the phone is a dash on the face, never a zero.
    let blank: WatchJSON = ["macros": ["day": day, "calories": 0, "protein": 0, "water_ml": 0], "cns": [:]]
    for metric in ["calories", "protein", "carbs", "fats", "water_ml", "cns", "weekly_sets", "weekly_tonnage", "fasting"] {
        expect(FaceLogic.piece(metric, cache: blank, day: day, now: noon) == nil, "\(metric) without data")
    }
    expect(FaceLogic.piece("calories", cache: cache, day: "2026-12-29", now: noon) == nil, "yesterday's food")
    expect(FaceLogic.piece("cns", cache: cache, day: "2026-12-29", now: noon) != nil, "readiness is not tied to the food day")

    let fast: WatchJSON = ["hasActiveFast": true, "startedAtEpochMs": noon.timeIntervalSince1970 * 1000 - 8 * 3_600_000,
                           "targetSeconds": 57_600]
    expect(FaceLogic.piece("fasting", cache: ["fasting": fast], day: day, now: noon)
           == FacePiece(text: "8:00", unit: "fasting", fraction: 0.5))
    expect(FaceLogic.piece("fasting", cache: ["fasting": ["hasActiveFast": false]], day: day, now: noon)
           == FacePiece(text: "Off", unit: "fasting", fraction: 0))

    // A goal of 0 still shows what was eaten; it is not a phone that sent nothing.
    let noGoal: WatchJSON = ["macros": ["day": day, "calories": 756, "calorie_goal": 0, "protein": 74, "protein_goal": 0]]
    expect(FaceLogic.piece("protein", cache: noGoal, day: day, now: noon) == FacePiece(text: "74", unit: "g", fraction: 0))
    expect(FaceLogic.piece("calories", cache: noGoal, day: day, now: noon) == FacePiece(text: "756", unit: "kcal", fraction: 0))

    // Four figures over the goal do not fit a round piece.
    func over(_ eaten: Int) -> FacePiece? {
        FaceLogic.piece("calories", cache: ["macros": ["day": day, "calories": eaten, "calorie_goal": 1800]], day: day, now: noon)
    }
    expect(over(3000)?.text == (-1200).formatted() && over(3000)?.round == (-1.2).formatted(.number.precision(.fractionLength(1))) + "k")
    expect(over(2799)?.round == nil, "three figures fit")
    expect(over(756)?.round == nil)

    // A meal picked by hand stays when the words are said again.
    expect(FoodLogic.meal(kept: "dinner", at: at(8), calendar: utc, slots: fourMeals) == "dinner")
    expect(FoodLogic.meal(kept: nil, at: at(8), calendar: utc, slots: fourMeals)
           == FoodLogic.meal(at: at(8), calendar: utc, slots: fourMeals))
    expect(FoodLogic.meal(kept: "brunch", at: at(8), calendar: utc, slots: fourMeals) != "brunch", "a removed meal is not kept")

    // A week's volume in kilos does not fit a round piece.
    expect(FaceLogic.piece("weekly_tonnage", cache: ["macros": ["weekly_tonnage": 9400]], day: day, now: noon)
           == FacePiece(text: 9400.formatted(), unit: "kg", fraction: 0))
    expect(FaceLogic.piece("weekly_tonnage", cache: ["macros": ["weekly_tonnage": 14200]], day: day, now: noon)
           == FacePiece(text: 14.2.formatted(.number.precision(.fractionLength(1))), unit: "tonnes", fraction: 0))

    // Text may shrink to fit, but never under 11 pt.
    expect(TextFit.factor(points: 11, wanted: 0.7) == 1)
    expect(TextFit.factor(points: 22, wanted: 0.6) == 0.6)
    expect(TextFit.factor(points: 13.75, wanted: 0.6) == 0.8)
    expect(TextFit.factor(points: 9, wanted: 0.6) == 1)

    expect(FaceLogic.route("workout", live: false) == "workouts")
    expect(FaceLogic.route("workout", live: true) == "active")
    expect(FaceLogic.route("water_ml", live: false) == "water")
    expect(FaceLogic.route("weekly_sets", live: false) == "volume")
    expect(FaceLogic.route("calories", live: false) == "nutrition")
    for name in ["fasting", "cns", "rambler"] { expect(FaceLogic.route(name, live: false) == name) }
}
