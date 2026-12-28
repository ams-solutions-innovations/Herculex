// What the member arranged on the phone or on the watch: Home's tiles, the
// colours and the switches. No SwiftUI, so tool/watch_logic_selftest.sh can
// check it.
import Foundation

/// What the watch shows and asks while training.
struct WatchSwitches: Equatable {
    var heart = true
    var weightColours = true
    var autoRest = true
    var askKeep = true
    var rpe = true
}

/// The themed colours as 0xRRGGBB, taken from the phone's tokens.
struct WatchPalette: Equatable {
    let hero, ink, deep, card, button, line, edge, sub, muted, rep, food, ready, fast, water: UInt32

    /// Nil when a colour is missing: half a theme is worse than the built-in one.
    init?(_ json: WatchJSON) {
        func read(_ key: String) -> UInt32? { (json[key] as? NSNumber).map { UInt32($0.uint32Value & 0xFFFFFF) } }
        guard let hero = read("hero"), let ink = read("ink"), let deep = read("deep"), let card = read("card"),
              let button = read("button"), let line = read("line"), let edge = read("edge"), let sub = read("sub"),
              let muted = read("muted"), let rep = read("rep"), let food = read("food"), let ready = read("ready"),
              let fast = read("fast"), let water = read("water") else { return nil }
        self.hero = hero; self.ink = ink; self.deep = deep; self.card = card; self.button = button
        self.line = line; self.edge = edge; self.sub = sub; self.muted = muted; self.rep = rep
        self.food = food; self.ready = ready; self.fast = fast; self.water = water
    }
}

struct WatchLayout: Equatable {
    struct Tile: Equatable {
        let id: String
        var shown: Bool
    }

    /// The colour choice that follows the phone.
    static let phoneColours = "phone"
    static let standard = WatchLayout()

    var updatedAt: Int64 = 0
    var tiles: [Tile] = HomeTile.allCases.map { Tile(id: $0.rawValue, shown: HomeTile.standard.contains($0)) }
    var colours = WatchLayout.phoneColours
    var switches = WatchSwitches()

    init() {}

    /// Whatever arrives, the result is usable: each tile once, the missing ones
    /// at the end and hidden, Workout always shown. An unknown tile is kept.
    init(_ json: WatchJSON) {
        updatedAt = Int64(WatchProtocol.number(json["updatedAtEpochMs"]))
        if let rows = json["tiles"] as? [WatchJSON] {
            var read: [Tile] = []
            for row in rows {
                guard let id = row["id"] as? String, !read.contains(where: { $0.id == id }) else { continue }
                read.append(Tile(id: id, shown: row["shown"] as? Bool == true))
            }
            for tile in HomeTile.allCases where !read.contains(where: { $0.id == tile.rawValue }) {
                read.append(Tile(id: tile.rawValue, shown: false))
            }
            tiles = read.map { $0.id == HomeTile.workout.rawValue ? Tile(id: $0.id, shown: true) : $0 }
        }
        colours = json["colours"] as? String ?? WatchLayout.phoneColours
        let saved = WatchProtocol.json(json["switches"])
        func on(_ key: String) -> Bool { saved[key] as? Bool != false }
        switches = WatchSwitches(heart: on("heart"), weightColours: on("weightColours"), autoRest: on("autoRest"),
                                 askKeep: on("askKeep"), rpe: on("rpe"))
    }

    /// What goes back to the phone and is kept on the watch.
    var json: WatchJSON {
        ["version": 1, "updatedAtEpochMs": updatedAt, "colours": colours,
         "tiles": tiles.map { ["id": $0.id, "shown": $0.shown] as WatchJSON },
         "switches": ["heart": switches.heart, "weightColours": switches.weightColours, "autoRest": switches.autoRest,
                      "askKeep": switches.askKeep, "rpe": switches.rpe] as WatchJSON]
    }

    /// What Home is given: the shown tiles it knows, in order.
    var homeTiles: [HomeTile] { tiles.filter(\.shown).compactMap { HomeTile(rawValue: $0.id) } }
}

enum LayoutLogic {
    /// The phone's message out of the cached snapshot.
    static func message(_ snapshot: WatchJSON) -> WatchJSON {
        WatchProtocol.decode(snapshot["layout_json"] as? String ?? "")
    }

    /// The phone's arrangement and the one made on the watch: the newer wins,
    /// and a tie goes to the phone.
    static func layout(phone: WatchJSON, local: WatchJSON) -> WatchLayout {
        let mine = WatchLayout(local), theirs = WatchLayout(phone)
        return !local.isEmpty && (phone.isEmpty || mine.updatedAt > theirs.updatedAt) ? mine : theirs
    }

    /// Nil means the classic colours the watch is built with.
    static func palette(_ layout: WatchLayout, phone: WatchJSON) -> WatchPalette? {
        let worn = phone["phoneColours"] as? String ?? "classicBlue"
        let all = WatchProtocol.json(phone["palettes"])
        func read(_ name: String) -> WatchPalette? { WatchPalette(WatchProtocol.json(all[name])) }
        let chosen = layout.colours == WatchLayout.phoneColours ? worn : layout.colours
        if chosen == "classicBlue" { return nil }
        if let palette = read(chosen) { return palette }
        return worn == "classicBlue" ? nil : read(worn)
    }
}
