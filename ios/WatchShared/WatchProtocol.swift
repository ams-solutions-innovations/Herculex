import Foundation
import CryptoKit

typealias WatchJSON = [String: Any]

enum WatchProtocol {
    static let group = "group.com.ams.herculex.watch"
    static func json(_ value: Any?) -> WatchJSON { value as? WatchJSON ?? [:] }
    static func decode(_ value: Any?) -> WatchJSON {
        if let object = value as? WatchJSON { return object }
        guard let string = value as? String, let data = string.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) else { return [:] }
        return json(object)
    }
    static func encode(_ value: Any) -> String {
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]),
              let string = String(data: data, encoding: .utf8) else { return "{}" }
        return string
    }
    static func array(_ value: Any?) -> [WatchJSON] {
        if let array = value as? [WatchJSON] { return array }
        guard let string = value as? String, let data = string.data(using: .utf8) else { return [] }
        return (try? JSONSerialization.jsonObject(with: data)) as? [WatchJSON] ?? []
    }
    static var now: Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
    static func digest(_ value: Any) -> String {
        SHA256.hash(data: Data(encode(value).utf8)).map { String(format: "%02x", $0) }.joined()
    }
    static func number(_ value: Any?) -> Double { (value as? NSNumber)?.doubleValue ?? 0 }
    static func int(_ value: Any?) -> Int { Int(number(value)) }
    static func payload(_ value: WatchJSON) -> WatchJSON { value["payload"] as? WatchJSON ?? value }
    static func day(_ date: Date = Date()) -> String {
        // Asked for many times per redraw; a DateFormatter each time is slow.
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
    static func envelope(entity: String, id: String, revision: Int64, payload: WatchJSON) -> WatchJSON {
        ["schemaVersion": 2, "entity": entity, "entityId": id, "revision": revision,
         "origin": "watch", "updatedAtEpochMs": now, "payload": payload]
    }
    static func newer(_ lhs: WatchJSON, than rhs: WatchJSON) -> Bool {
        let a = number(lhs["revision"]), b = number(rhs["revision"])
        return a == b ? (lhs["origin"] as? String ?? "") > (rhs["origin"] as? String ?? "") : a > b
    }
    // Keep opaque set metadata intact. Merge the three independently editable
    // fields using the same ordering as WearSyncStamp in Dart/Kotlin.
    static func mergeSet(_ incoming: WatchJSON, local: WatchJSON, fallback: WatchJSON) -> WatchJSON {
        var result = incoming
        let remoteVersions = json(incoming["syncVersions"])
        let localVersions = json(local["syncVersions"])
        var versions = remoteVersions
        for (field, keys) in [("weight", ["weight"]), ("reps", ["reps"]),
                              ("completion", ["completed", "completedAtEpochMs"])] {
            let remoteStamp = remoteVersions[field] as? WatchJSON ?? fallback
            let localStamp = localVersions[field] as? WatchJSON ?? [:]
            if newer(localStamp, than: remoteStamp) {
                for key in keys { result[key] = local[key] }
                versions[field] = localStamp
            } else { versions[field] = remoteStamp }
        }
        // Details added here carry their own stamp, or the completion one; never
        // remove theirs.
        func latest(_ completion: WatchJSON, _ details: WatchJSON) -> WatchJSON {
            newer(details, than: completion) ? details : completion
        }
        let remoteDetails = json(remoteVersions["details"]), localDetails = json(localVersions["details"])
        if newer(latest(json(localVersions["completion"]), localDetails),
                 than: latest(remoteVersions["completion"] as? WatchJSON ?? fallback, remoteDetails)),
           let meta = local["setTypeMetaJson"] {
            result["setTypeMetaJson"] = meta
        }
        let details = latest(remoteDetails, localDetails)
        if !details.isEmpty { versions["details"] = details }
        result["syncVersions"] = versions
        return result
    }
}

/// How snapshots go over WatchConnectivity.
enum WatchWire {
    /// How long `json` is once it is a string inside another JSON message.
    static func escapedSize(_ json: String) -> Int {
        json.utf8.reduce(0) { $0 + ($1 == 0x22 || $1 == 0x5C ? 2 : 1) }
    }
    /// The snapshot kinds every installed watch app reads. Anything newer travels
    /// beside "snapshots_json" under its own key: an app that does not know it
    /// looks past it, where an unknown kind inside would sit at the head of its
    /// queue and hold up everything behind it.
    static let firstKinds: Set<String> = ["catalog", "workouts", "macros", "cns", "fasting", "quickadd", "session"]
    private static let beside = "_snapshot_json"

    static func message(_ snapshots: WatchJSON) -> WatchJSON {
        var message: WatchJSON = ["snapshots_json": WatchProtocol.encode(snapshots.filter { firstKinds.contains($0.key) })]
        for (kind, value) in snapshots where !firstKinds.contains(kind) {
            message[kind + beside] = WatchProtocol.encode(value)
        }
        return message
    }
    /// Every snapshot [message] carries, by kind; nil when it is not a snapshot message.
    static func snapshots(_ message: WatchJSON) -> WatchJSON? {
        guard let json = message["snapshots_json"] as? String else { return nil }
        var all = WatchProtocol.decode(json)
        for (key, value) in message where key.hasSuffix(beside) {
            all[String(key.dropLast(beside.count))] = WatchProtocol.decode(value)
        }
        return all
    }
    /// Copies written for a file transfer that nothing is sending any more.
    static func strays(_ files: [String], sending: Set<String>) -> [String] {
        files.filter { $0.hasPrefix("hx-") && $0.hasSuffix(".json") && !sending.contains($0) }
    }
}

// The phone-side outbox. Pure functions so a macOS script can exercise them
// (tool/watch_outbox_selftest.sh); no WatchConnectivity in here.
//
// Nothing acknowledges packets while the watch app is not installed, so an
// unbounded outbox grows forever and every disk write gets slower. Two rules
// keep it small: a snapshot publish replaces the queued packet of the same
// kind (latest wins), and each kind and the whole outbox are capped.
enum WatchOutbox {
    #if os(iOS)
    static let maxPerKind = 40
    static let maxTotal = 200
    #else
    // The watch queues user commands. Silently dropping one loses data.
    static let maxPerKind = Int.max
    static let maxTotal = Int.max
    #endif

    struct Result {
        let outbox: [WatchJSON]
        /// Ids no longer queued, so their in-flight WatchConnectivity transfers can be cancelled.
        let dropped: [String]
    }

    static func kind(_ packet: WatchJSON) -> String { packet["kind"] as? String ?? "" }
    static func id(_ packet: WatchJSON) -> String { packet["id"] as? String ?? "" }

    /// The outbox without an acknowledged packet, and whether that packet was
    /// one the watch adds to the phone's totals itself.
    static func acknowledging(_ ack: String, in outbox: [WatchJSON]) -> (outbox: [WatchJSON], changesTotals: Bool) {
        let counted: Set<String> = ["macroCommand", "quickaddCommand", "fastingCommand"]
        return (outbox.filter { id($0) != ack }, outbox.contains { id($0) == ack && counted.contains(kind($0)) })
    }

    /// `replacing`: the new packet supersedes every queued packet of its kind.
    /// `superseding`: it takes the place of the queued packets of that `series`,
    /// such as the earlier states of the same workout.
    static func appending(_ packet: WatchJSON, to outbox: [WatchJSON], replacing: Bool = false,
                          superseding series: String? = nil,
                          maxPerKind: Int = WatchOutbox.maxPerKind, maxTotal: Int = WatchOutbox.maxTotal) -> Result {
        let newId = id(packet), newKind = kind(packet)
        var next = outbox
        var dropped: [String] = []
        if next.contains(where: { id($0) == newId }) { return Result(outbox: next, dropped: []) }
        if replacing {
            dropped += next.filter { kind($0) == newKind }.map(id)
            next.removeAll { kind($0) == newKind }
        }
        if let series = series {
            dropped += next.filter { $0["series"] as? String == series }.map(id)
            next.removeAll { $0["series"] as? String == series }
        }
        next.append(packet)
        while next.filter({ kind($0) == newKind }).count > maxPerKind,
              let oldest = next.firstIndex(where: { kind($0) == newKind }) {
            dropped.append(id(next.remove(at: oldest)))
        }
        while next.count > maxTotal, next.count > 1 {
            dropped.append(id(next.remove(at: 0)))
        }
        return Result(outbox: next, dropped: dropped)
    }

    /// Shrinks an outbox written by an older build: keeps only the newest packet of each replaceable
    /// kind, then applies the caps. Run once at launch.
    static func compacted(_ outbox: [WatchJSON], replaceableKinds: Set<String>,
                          maxPerKind: Int = WatchOutbox.maxPerKind, maxTotal: Int = WatchOutbox.maxTotal) -> Result {
        var next: [WatchJSON] = []
        var dropped: [String] = []
        var seen = Set<String>()
        for packet in outbox.reversed() {
            let k = kind(packet)
            if replaceableKinds.contains(k) {
                if seen.contains(k) { dropped.append(id(packet)); continue }
                seen.insert(k)
            }
            next.insert(packet, at: 0)
        }
        for k in Set(next.map(kind)) {
            while next.filter({ kind($0) == k }).count > maxPerKind,
                  let oldest = next.firstIndex(where: { kind($0) == k }) {
                dropped.append(id(next.remove(at: oldest)))
            }
        }
        while next.count > maxTotal, next.count > 1 { dropped.append(id(next.remove(at: 0))) }
        return Result(outbox: next, dropped: dropped)
    }
}

// One atomically replaced file per store. NSRecursiveLock also protects callback
// delivery from WCSession's background delegate queue.
//
// `asyncWrites` (the phone): `update` changes the in-memory state at once and a
// serial utility queue writes the file, coalescing bursts into one write of the
// newest state. The main thread never waits for the disk. Call `flush()` when
// the app leaves the foreground. The watch keeps synchronous writes: its
// acknowledgements promise the packet is on disk.
final class WatchDiskStore {
    private let url: URL
    private let lock = NSRecursiveLock()
    private let asyncWrites: Bool
    private let writer = DispatchQueue(label: "com.ams.herculex.watch-disk", qos: .utility)
    private var state: WatchJSON
    private var dirty = false
    init(name: String, shared: Bool = false, asyncWrites: Bool = false, directory: URL? = nil) {
        let manager = FileManager.default
        let base = directory
            ?? (shared ? manager.containerURL(forSecurityApplicationGroupIdentifier: WatchProtocol.group) : nil)
            ?? manager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? manager.createDirectory(at: base, withIntermediateDirectories: true)
        url = base.appendingPathComponent(name + ".json")
        self.asyncWrites = asyncWrites
        state = (try? Data(contentsOf: url)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? WatchJSON } ?? [:]
    }
    func read(_ key: String) -> Any? { lock.lock(); defer { lock.unlock() }; return state[key] }
    @discardableResult func update(_ edit: (inout WatchJSON) -> Void) -> Bool {
        lock.lock(); defer { lock.unlock() }
        var next = state
        edit(&next)
        guard JSONSerialization.isValidJSONObject(next) else { return false }
        if asyncWrites {
            state = next
            dirty = true
            writer.async { [weak self] in self?.writeIfDirty() }
            return true
        }
        do {
            let data = try JSONSerialization.data(withJSONObject: next)
            try data.write(to: url, options: .atomic)
            state = next
            return true
        } catch { return false }
    }
    /// Blocks until every pending write has reached the disk.
    func flush() { writer.sync { self.writeIfDirty() } }
    private func writeIfDirty() {
        lock.lock()
        guard dirty else { lock.unlock(); return }
        let snapshot = state
        dirty = false
        lock.unlock()
        guard let data = try? JSONSerialization.data(withJSONObject: snapshot) else { return }
        do { try data.write(to: url, options: .atomic) } catch {
            lock.lock(); dirty = true; lock.unlock() // retried on the next update or flush
        }
    }
}
