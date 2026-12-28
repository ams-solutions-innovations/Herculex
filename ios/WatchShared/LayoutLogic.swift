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

    /// The tiles this build can draw, in the member's order.
    var knownTiles: [Tile] { tiles.filter { HomeTile(rawValue: $0.id) != nil } }

    /// Shown, but past the three small places Home has.
    func noRoom(_ id: String) -> Bool {
        guard let tile = HomeTile(rawValue: id), tile != .workout, homeTiles.contains(tile) else { return false }
        return !HomeLogic.shown(homeTiles).contains(tile)
    }

    /// One place up (-1) or down (+1). Tiles this build does not know stay at the end.
    mutating func move(_ id: String, by step: Int) {
        var known = knownTiles
        guard let from = known.firstIndex(where: { $0.id == id }), known.indices.contains(from + step) else { return }
        known.swapAt(from, from + step)
        tiles = known + tiles.filter { HomeTile(rawValue: $0.id) == nil }
    }

    /// Hide or show. Workout stays.
    mutating func toggle(_ id: String) {
        guard id != HomeTile.workout.rawValue, let index = tiles.firstIndex(where: { $0.id == id }) else { return }
        tiles[index].shown.toggle()
    }

    /// Later than the edit it was made on, even if the other clock runs ahead.
    mutating func stamp(now: Int64) { updatedAt = max(now, updatedAt + 1) }
}

/// One entry of the watch's colour list.
struct ColourChoice: Equatable, Identifiable {
    let id: String
    let name: String
    let swatch: UInt32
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

    /// The arrangement made here that the phone should still hear about. Only
    /// once the phone has sent a layout of its own: an older iPhone app cannot
    /// read the message, and it would hold up every message behind it.
    static func unheard(phone: WatchJSON, local: WatchJSON) -> WatchLayout? {
        guard !phone.isEmpty, !local.isEmpty else { return nil }
        let mine = WatchLayout(local)
        return mine.updatedAt > WatchLayout(phone).updatedAt ? mine : nil
    }

    /// The screens reached from a Home tile that Home does not show now: the
    /// second page offers them instead, so nothing becomes unreachable.
    static func offHome(_ layout: WatchLayout) -> [HomeTile] {
        let drawn = HomeLogic.shown(layout.homeTiles)
        return [.food, .readiness, .water].filter { !drawn.contains($0) }
    }

    /// The phone's list of colours. One it sent no palette for is left out.
    static func choices(phone: WatchJSON) -> [ColourChoice] {
        let worn = phone["phoneColours"] as? String ?? "classicBlue"
        let palettes = WatchProtocol.json(phone["palettes"])
        return (phone["choices"] as? [WatchJSON] ?? []).compactMap { row in
            guard let id = row["id"] as? String, let name = row["name"] as? String else { return nil }
            let palette = WatchProtocol.json(palettes[id == WatchLayout.phoneColours ? worn : id])
            guard let hero = WatchPalette(palette)?.hero else { return nil }
            return ColourChoice(id: id, name: name, swatch: hero)
        }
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
