// The rules behind the food screens. No SwiftUI, so
// tool/watch_logic_selftest.sh can check them.
import Foundation

struct MealChoice: Equatable {
    let key: String
    let label: String
}

enum Nutrient: String, CaseIterable {
    case protein, carbs, fats, calories, water

    /// The name of today's total in the phone's macros message.
    var key: String { self == .water ? "water_ml" : rawValue }
    var goalKey: String {
        switch self {
        case .calories: return "calorie_goal"
        case .fats: return "fat_goal"
        case .water: return "water_goal"
        case .protein, .carbs: return rawValue + "_goal"
        }
    }
    var title: String { self == .fats ? "Fat" : rawValue.capitalized }
    var unit: String {
        switch self {
        case .calories: return "kcal"
        case .water: return "litres"
        default: return "g"
        }
    }
    func amount(_ value: Double) -> String {
        self == .water ? HomeLogic.litres(value) : Int(value.rounded()).formatted()
    }
}

struct FoodRow: Identifiable {
    let id: String
    let food: WatchJSON
}

struct WeekDay: Equatable {
    let name: String
    let amount: String
    var label: String { String(name.prefix(1)) }
    /// Of the tallest bar or the goal, whichever is higher.
    let height: Double
    let today: Bool
}

struct FoodWeek: Equatable {
    let days: [WeekDay]
    let goalHeight: Double?
}

enum FoodLogic {
    /// How much of a bar or ring is filled, 0 to 1. No goal or nothing eaten is empty.
    static func share(_ value: Double, of goal: Double) -> Double {
        goal > 0 ? min(1, max(0, value / goal)) : 0
    }

    private static let builtIn = [MealChoice(key: "breakfast", label: "Breakfast"), MealChoice(key: "lunch", label: "Lunch"),
                                  MealChoice(key: "dinner", label: "Dinner"), MealChoice(key: "snack", label: "Snacks")]

    /// The member's meals as the phone sent them, the built-in four before that.
    static func slots(_ quickadd: WatchJSON) -> [MealChoice] {
        let sent = (quickadd["mealSlots"] as? [WatchJSON] ?? []).compactMap { slot -> MealChoice? in
            guard let key = slot["key"] as? String, !key.isEmpty else { return nil }
            return MealChoice(key: key, label: slot["label"] as? String ?? key.capitalized)
        }
        return sent.isEmpty ? builtIn : sent
    }

    /// The meal this time of day usually is, or the nearest the member still has.
    static func meal(at date: Date, calendar: Calendar = .current, slots: [String]) -> String {
        let time = calendar.dateComponents([.hour, .minute], from: date)
        let usual: String
        switch (time.hour ?? 0) * 60 + (time.minute ?? 0) {
        case 240..<630: usual = "breakfast"
        case 630..<900: usual = "lunch"
        case 1050..<1320: usual = "dinner"
        default: usual = "snack"
        }
        if slots.isEmpty || slots.contains(usual) { return usual }
        let order = ["breakfast", "lunch", "snack", "dinner"]
        let at = order.firstIndex(of: usual) ?? 0
        for key in Array(order[(at + 1)...]) + order[..<at].reversed() where slots.contains(key) { return key }
        return slots[0]
    }

    /// A food goes back to the meal it was last logged to.
    static func meal(for food: WatchJSON, at date: Date, calendar: Calendar = .current, slots: [String]) -> String {
        if let last = food["lastMealKey"] as? String, slots.contains(last) { return last }
        return meal(at: date, calendar: calendar, slots: slots)
    }

    /// What `quickaddCommand` carries. A recipe is counted in servings.
    /// The meal picked by hand, for as long as it exists; otherwise by time.
    static func meal(kept picked: String?, at date: Date, calendar: Calendar = .current, slots: [String]) -> String {
        if let picked = picked, slots.contains(picked) { return picked }
        return meal(at: date, calendar: calendar, slots: slots)
    }

    static func quickAdd(_ food: WatchJSON, portions: Double, meal: String) -> WatchJSON {
        var values: WatchJSON = ["mealKey": meal, "foodId": food["foodId"] ?? 0,
                                 "portionAmount": WatchProtocol.number(food["portionAmount"]) * portions,
                                 "portionUnit": food["portionUnit"] ?? "g"]
        if let recipe = food["recipeId"] {
            values["recipeId"] = recipe
            values["portionAmount"] = portions
        }
        return values
    }

    /// A list of foods, one row each, known by the food and not by its place.
    static func rows(_ items: [WatchJSON]) -> [FoodRow] {
        var seen = Set<String>()
        return items.compactMap { food in
            let id = food["recipeId"].map { "r\(WatchProtocol.int($0))" }
                ?? food["foodId"].map { "f\(WatchProtocol.int($0))" } ?? "n\(food["name"] as? String ?? "")"
            return seen.insert(id).inserted ? FoodRow(id: id, food: food) : nil
        }
    }

    static func line(_ food: WatchJSON) -> String {
        "\(food["portionLabel"] as? String ?? "portion") · \(Int(WatchProtocol.number(food["kcal"]).rounded())) kcal"
    }

    /// The days the phone sent. Today's bar uses the watch's own total, which
    /// also counts what has not reached the phone yet. nil without a history.
    static func week(_ trends: [WatchJSON], _ nutrient: Nutrient, today: String, todayValue: Double, goal: Double) -> FoodWeek? {
        let rows = trends.suffix(7)
        guard !rows.isEmpty else { return nil }
        let values = rows.map { row in
            row["date"] as? String == today ? todayValue : WatchProtocol.number(row[nutrient == .water ? "water" : nutrient.rawValue])
        }
        let scale = max(goal, values.max() ?? 0)
        let days = zip(rows, values).map { row, value in
            WeekDay(name: row["day"] as? String ?? "", amount: nutrient.amount(value), height: share(value, of: scale),
                    today: row["date"] as? String == today)
        }
        return FoodWeek(days: days, goalHeight: goal > 0 ? goal / scale : nil)
    }
}
