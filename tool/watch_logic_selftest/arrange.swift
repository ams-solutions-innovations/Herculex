// Checks for what the member arranged: tiles, colours and switches.
import Foundation

func arrangeChecks() {
    typealias L = LayoutLogic

    func message(_ at: Int64, colours: String = "phone", phone: String = "classicBlue",
                 tiles: [(String, Bool)]? = nil, switches: WatchJSON? = nil) -> WatchJSON {
        var row: WatchJSON = ["version": 1, "updatedAtEpochMs": at, "colours": colours, "phoneColours": phone]
        if let tiles = tiles { row["tiles"] = tiles.map { ["id": $0.0, "shown": $0.1] as WatchJSON } }
        if let switches = switches { row["switches"] = switches }
        func palette(_ hero: Int) -> WatchJSON {
            ["hero": hero, "ink": 1, "deep": 2, "card": 3, "button": 4, "line": 5, "edge": 6, "sub": 7,
             "muted": 8, "rep": 9, "food": 10, "ready": 11, "fast": 12, "water": 13]
        }
        row["palettes"] = ["classicBlue": palette(100), "sage": palette(200), "pinky": palette(300),
                           "broken": ["hero": 1] as WatchJSON] as WatchJSON
        return row
    }

    // Nothing from the phone yet: the watch looks as it always has.
    let none = L.layout(phone: [:], local: [:])
    expect(none == WatchLayout.standard)
    expect(none.homeTiles == [.workout, .food, .readiness, .water])
    expect(none.switches == WatchSwitches() && none.switches.heart && none.switches.askKeep)
    expect(L.palette(none, phone: [:]) == nil)

    // The cached snapshot holds the message as JSON text.
    let cached: WatchJSON = ["layout_json": WatchProtocol.encode(message(5, colours: "sage")), "snapshotAtEpochMs": 1]
    expect(L.message(cached)["colours"] as? String == "sage")
    expect(L.message([:]).isEmpty)

    let arranged = L.layout(phone: message(5, tiles: [("heart", true), ("sleep", true), ("food", false),
                                                     ("workout", true), ("water", true)]), local: [:])
    expect(arranged.homeTiles == [.heart, .workout, .water], "hidden and unknown tiles are not drawn")
    expect(HomeLogic.shown(arranged.homeTiles) == [.heart, .water])
    expect(!HomeLogic.workoutFirst(arranged.homeTiles))
    expect(arranged.tiles.contains { $0.id == "sleep" }, "but an unknown one is kept")
    expect(arranged.tiles.map(\.id).suffix(2) == ["readiness", "fasting"], "missing ones go to the end")
    expect(arranged.tiles.suffix(2).allSatisfy { !$0.shown })

    let hidden = L.layout(phone: message(5, tiles: [("workout", false)]), local: [:])
    expect(hidden.homeTiles == [.workout], "Workout cannot be hidden")

    let quiet = L.layout(phone: message(5, switches: ["heart": false, "autoRest": false]), local: [:])
    expect(!quiet.switches.heart && !quiet.switches.autoRest && quiet.switches.weightColours && quiet.switches.rpe)

    // The newer edit wins; a tie goes to the phone.
    let phone = message(10, colours: "sage")
    expect(L.layout(phone: phone, local: message(11, colours: "pinky")).colours == "pinky")
    expect(L.layout(phone: phone, local: message(10, colours: "pinky")).colours == "sage")
    expect(L.layout(phone: phone, local: message(9, colours: "pinky")).colours == "sage")
    expect(L.layout(phone: [:], local: message(9, colours: "pinky")).colours == "pinky", "kept without the phone")

    // What is saved on the watch reads back the same.
    var edited = L.layout(phone: phone, local: [:])
    edited.switches.rpe = false
    edited.updatedAt = 12
    expect(WatchLayout(edited.json) == edited)

    // Colours: the phone's own, or the one chosen; classic is the built-in set.
    let follows = message(5, phone: "sage")
    expect(L.palette(L.layout(phone: follows, local: [:]), phone: follows)?.hero == 200)
    let chosen = message(5, colours: "pinky", phone: "sage")
    expect(L.palette(L.layout(phone: chosen, local: [:]), phone: chosen)?.hero == 300)
    let classic = message(5, colours: "classicBlue", phone: "sage")
    expect(L.palette(L.layout(phone: classic, local: [:]), phone: classic) == nil)
    for unknown in ["neon", "broken"] {
        let odd = message(5, colours: unknown, phone: "pinky")
        expect(L.palette(L.layout(phone: odd, local: [:]), phone: odd)?.hero == 300, unknown)
    }
    // A palette chosen on the watch is drawn from what the phone last sent.
    let local = message(20, colours: "pinky")
    expect(L.palette(L.layout(phone: follows, local: local), phone: follows)?.hero == 300)

    // Asking to keep changes can be turned off; nothing is saved to the routine then.
    let grown = WorkoutLogic.Changes(setsLeft: 0, added: ["Curl"], swapped: [], extraSets: [:])
    expect(WorkoutLogic.nextStep(grown, routineId: "4", setsConfirmed: false, askKeep: false) == .result)
    expect(WorkoutLogic.nextStep(grown, routineId: "4", setsConfirmed: false, askKeep: true) == .askKeep)
}
