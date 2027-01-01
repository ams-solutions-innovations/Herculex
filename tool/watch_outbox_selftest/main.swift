// Self-test for the phone-side watch outbox (ios/WatchShared/WatchProtocol.swift).
// Run: tool/watch_outbox_selftest.sh
import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String, line: Int = #line) {
    if !ok { failures += 1; print("FAIL (line \(line)): \(what)") }
}
func packet(_ kind: String, _ id: String) -> WatchJSON { ["id": id, "kind": kind, "payload": [:], "file": false] }
func ids(_ outbox: [WatchJSON]) -> [String] { outbox.map(WatchOutbox.id) }

// 1. A replacing publish keeps only the newest packet of its kind.
var outbox: [WatchJSON] = []
var dropped: [String] = []
for n in 1...5 {
    let r = WatchOutbox.appending(packet("catalog", "c\(n)"), to: outbox, replacing: true)
    outbox = r.outbox; dropped += r.dropped
}
check(ids(outbox) == ["c5"], "catalog replaced: \(ids(outbox))")
check(dropped == ["c1", "c2", "c3", "c4"], "dropped ids reported: \(dropped)")

// 2. Replacing one kind leaves other kinds and their order alone.
outbox = [packet("end", "e1"), packet("catalog", "c1"), packet("achievement", "a1")]
var r = WatchOutbox.appending(packet("catalog", "c2"), to: outbox, replacing: true)
check(ids(r.outbox) == ["e1", "a1", "c2"], "other kinds untouched: \(ids(r.outbox))")

// 3. Non-replacing packets append in order, and the same id twice is a no-op.
outbox = []
for n in 1...3 { outbox = WatchOutbox.appending(packet("end", "e\(n)"), to: outbox).outbox }
r = WatchOutbox.appending(packet("end", "e2"), to: outbox)
check(ids(r.outbox) == ["e1", "e2", "e3"] && r.dropped.isEmpty, "duplicate id ignored: \(ids(r.outbox))")

// 4. The per-kind cap drops the oldest packet of that kind only.
outbox = [packet("end", "keep")]
for n in 1...6 { outbox = WatchOutbox.appending(packet("achievement", "a\(n)"), to: outbox, maxPerKind: 4).outbox }
check(ids(outbox) == ["keep", "a3", "a4", "a5", "a6"], "per-kind cap: \(ids(outbox))")

// 5. The total cap drops the oldest overall but never the packet just added.
outbox = []
for n in 1...6 { outbox = WatchOutbox.appending(packet("k\(n)", "p\(n)"), to: outbox, maxTotal: 3).outbox }
check(ids(outbox) == ["p4", "p5", "p6"], "total cap: \(ids(outbox))")
check(WatchOutbox.appending(packet("x", "only"), to: [], maxTotal: 0).outbox.count == 1, "newest packet survives a zero cap")

// 6. compacted() shrinks a bloated outbox from an older build.
var bloated: [WatchJSON] = []
for n in 1...300 { bloated.append(packet(n % 2 == 0 ? "catalog" : "workouts", "s\(n)")) }
bloated.insert(packet("end", "e1"), at: 10)
bloated.insert(packet("healthOwnership", "h1"), at: 20)
let c = WatchOutbox.compacted(bloated, replaceableKinds: ["catalog", "workouts"])
check(ids(c.outbox) == ["e1", "h1", "s299", "s300"].sorted { a, b in
    ids(bloated).firstIndex(of: a)! < ids(bloated).firstIndex(of: b)! }, "compacted keeps newest snapshots: \(ids(c.outbox))")
check(c.dropped.count == 298, "compacted drop count: \(c.dropped.count)")
check(WatchOutbox.compacted(bloated, replaceableKinds: [], maxPerKind: 10, maxTotal: 1000).outbox.filter { WatchOutbox.kind($0) == "catalog" }.count == 10, "compacted per-kind cap")

// 7. Async disk store: visible at once, on disk after flush, reloadable.
let dir = FileManager.default.temporaryDirectory.appendingPathComponent("hx-outbox-selftest-\(UUID().uuidString)")
let store = WatchDiskStore(name: "t", asyncWrites: true, directory: dir)
let started = Date()
for n in 1...300 { store.update { $0["n"] = n; $0["blob"] = String(repeating: "x", count: 50_000) } }
let elapsed = Date().timeIntervalSince(started)
check(elapsed < 1.0, "300 async updates of a 50 kB state took \(elapsed)s on the calling thread")
check(store.read("n") as? Int == 300, "read sees the newest in-memory state")
store.flush()
let reloaded = WatchDiskStore(name: "t", directory: dir)
check(reloaded.read("n") as? Int == 300, "flushed state is on disk")
check(!store.update { $0["bad"] = Date() }, "invalid JSON is rejected")
check(store.read("bad") == nil, "rejected update leaves state unchanged")

// 8. Synchronous store (the watch) writes before returning.
let syncStore = WatchDiskStore(name: "s", directory: dir)
syncStore.update { $0["v"] = 1 }
check(WatchDiskStore(name: "s", directory: dir).read("v") as? Int == 1, "sync store is durable at once")
try? FileManager.default.removeItem(at: dir)

// 9. An acknowledgement that takes food, water or a fast out of the outbox
// changes what the watch face adds up; anything else does not.
let waiting = [packet("macroCommand", "m"), packet("workout", "w"), packet("quickaddCommand", "q"),
               packet("fastingCommand", "f")]
for id in ["m", "q", "f"] {
    let acked = WatchOutbox.acknowledging(id, in: waiting)
    check(!ids(acked.outbox).contains(id) && acked.outbox.count == 3, "\(id) left the outbox")
    check(acked.changesTotals, "\(id) changes the totals")
}
check(!WatchOutbox.acknowledging("w", in: waiting).changesTotals, "a workout message is not food")
check(!WatchOutbox.acknowledging("gone", in: waiting).changesTotals, "an unknown ack changes nothing")

// 10. A kind the first watch app does not know travels beside the others. Inside
// "snapshots_json" it would sit at the head of that app's queue and hold up
// everything behind it.
let wire = WatchWire.message(["macros": ["kcal": 1], "layout": ["layout_json": "{}"]])
check(Array(WatchProtocol.decode(wire["snapshots_json"]).keys) == ["macros"], "an old watch sees only kinds it knows")
let read = WatchWire.snapshots(wire) ?? [:]
check(read.keys.sorted() == ["layout", "macros"], "a new watch reads both: \(read.keys.sorted())")
check(WatchProtocol.json(read["layout"])["layout_json"] as? String == "{}", "the newer kind arrives whole")
check(WatchProtocol.int(WatchProtocol.json(read["macros"])["kcal"]) == 1, "and so does a known one")
check(WatchProtocol.decode(WatchWire.message(["layout": [:]])["snapshots_json"]).isEmpty, "a newer kind alone leaves nothing inside")
check(WatchWire.snapshots(["ack": "x"]) == nil, "an acknowledgement carries no snapshots")

// 11. Copies written for a file transfer are removed once nothing is sending them.
let tmp = ["hx-a.json", "hx-b.json", "other.json", "hx-c.txt"]
check(WatchWire.strays(tmp, sending: ["hx-b.json"]) == ["hx-a.json"], "only our own unsent copies: \(WatchWire.strays(tmp, sending: ["hx-b.json"]))")

// 12. Without the phone, only the newest state of a workout waits; its other
// events and other workouts stay.
func state(_ id: String, of workout: String) -> WatchJSON {
    var p = packet("workout", id); p["series"] = workout; return p
}
var queue: [WatchJSON] = []
for (n, p) in [state("a1", of: "a"), packet("workout", "claim"), state("b1", of: "b"), state("a2", of: "a")].enumerated() {
    let series = p["series"] as? String
    let step = WatchOutbox.appending(p, to: queue, superseding: series)
    queue = step.outbox
    check(step.dropped == (n == 3 ? ["a1"] : []), "dropped at step \(n): \(step.dropped)")
}
check(ids(queue) == ["claim", "b1", "a2"], "one state per workout: \(ids(queue))")
queue = WatchOutbox.appending(packet("workout", "end"), to: queue, superseding: "a").outbox
check(ids(queue) == ["claim", "b1", "end"], "the end replaces the last state: \(ids(queue))")

// 13. The size check counts what escaping adds, without encoding twice.
let sample = WatchProtocol.encode(["name": "Curl \"heavy\" \\ ž"])
let whole = WatchProtocol.encode(["p": sample]).utf8.count - WatchProtocol.encode(["p": ""]).utf8.count
check(WatchWire.escapedSize(sample) == whole, "escaped size \(WatchWire.escapedSize(sample)) is \(whole)")

// 14. The day is the local calendar day.
let noon = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2027, month: 1, day: 3, hour: 12))!
check(WatchProtocol.day(noon) == "2027-01-03", "day: \(WatchProtocol.day(noon))")

if failures == 0 { print("watch outbox self-test: all passed") } else { print("\(failures) failure(s)"); exit(1) }
