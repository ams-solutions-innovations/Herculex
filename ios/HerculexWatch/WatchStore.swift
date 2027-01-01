import Combine
import Foundation
import WatchKit
import WidgetKit
import UserNotifications

final class WatchStore: ObservableObject {
    static let shared = WatchStore()
    @Published var active: WatchJSON? { didSet { unpackActive() } }
    @Published var notice: String?
    @Published var status = "Waiting for iPhone"
    @Published var cache: WatchJSON = [:] { didSet { forgetDecoded(since: oldValue) } }
    @Published var summary: WatchJSON?
    /// The finish questions are on screen.
    @Published var finishing = false
    private(set) var finishSavesTemplate = false
    /// The last set opened the questions, not a Finish button.
    private(set) var finishUnasked = false
    /// Where the set screen goes next, after a swap.
    var focus: SetPosition?
    /// Goes up when a workout is discarded here, so Home can say so.
    @Published private(set) var discards = 0
    let transport = WatchTransport.shared
    private let widgets = WatchDiskStore(name: "watch-widgets", shared: true)
    private static let cacheKinds = ["macros", "cns", "fasting", "quickadd", "catalog", "workouts", "layout"]
    /// What the phone sent, one file per kind. The transport's file is written
    /// with every logged set, so the big lists must not be in it.
    private let cacheDisks = Dictionary(uniqueKeysWithValues: WatchStore.cacheKinds.map {
        ($0, WatchDiskStore(name: "watch-cache-" + $0))
    })
    private var retryTimer: Timer?
    var revision: Int64 {
        let previous = Int64(WatchProtocol.number(transport.disk.read("revision")))
        return max(previous + 1, WatchProtocol.now)
    }
    // The screens read these many times per redraw, so they are unpacked once
    // per change.
    private(set) var payload: WatchJSON = [:]
    private(set) var exercises: [WatchJSON] = []
    private var starts: [SetPosition: WatchJSON] = [:]
    private var decoded: [String: Any] = [:]
    private func unpackActive() {
        payload = active.map(WatchProtocol.payload) ?? [:]
        exercises = payload["exercises"] as? [WatchJSON] ?? []
        starts = [:]
    }
    private func forgetDecoded(since old: WatchJSON) {
        for kind in Array(decoded.keys)
        where !WatchProtocol.json(old[kind]).isSame(as: WatchProtocol.json(cache[kind])) {
            decoded[kind] = nil
        }
    }
    private func decodedOnce<T>(_ kind: String, _ read: (WatchJSON) -> T) -> T {
        if let known = decoded[kind] as? T { return known }
        let fresh = read(WatchProtocol.json(cache[kind]))
        decoded[kind] = fresh
        return fresh
    }
    /// What the set at `position` opens with.
    func startingValues(at position: SetPosition) -> WatchJSON {
        if let known = starts[position] { return known }
        let exercise = exercises.indices.contains(position.exercise) ? exercises[position.exercise] : [:]
        let sets = exercise["sets"] as? [WatchJSON] ?? []
        let values = WorkoutLogic.startingValues(set: sets.indices.contains(position.set) ? sets[position.set] : [:],
                                                 previous: Array(sets.prefix(position.set)),
                                                 template: WatchProtocol.json(exercise["template"]))
        starts[position] = values
        return values
    }
    /// The routine the active workout was started from, and what the watch
    /// changed in it. Empty for free workouts and for ones started on the phone.
    var routine: WatchJSON {
        let saved = WatchProtocol.json(transport.disk.read("routine"))
        guard let id = active?["entityId"] as? String, saved["sessionId"] as? String == id else { return [:] }
        return saved
    }
    var routineId: String? { (routine["routineId"] as? NSNumber)?.stringValue ?? routine["routineId"] as? String }
    /// What differs from the routine by now, whichever device changed it.
    private var routineEdits: WatchJSON {
        let saved = routine
        return RoutineEdits.since(saved["baseline"] as? [WatchJSON] ?? [], now: exercises,
                                  swaps: (saved["swaps"] as? [WatchJSON] ?? []) + (saved["phoneSwaps"] as? [WatchJSON] ?? []))
    }
    var changes: WorkoutLogic.Changes { WorkoutLogic.changes(payload: payload, edits: routineEdits) }
    var macros: WatchJSON { WatchProtocol.json(cache["macros"]) }
    func macroValue(_ key: String) -> Double {
        var total = macros["day"] as? String == WatchProtocol.day() ? WatchProtocol.number(macros[key]) : 0
        for packet in transport.disk.read("outbox") as? [WatchJSON] ?? [] {
            let command = WatchProtocol.json(packet["payload"])
            guard command["localDate"] as? String == WatchProtocol.day() else { continue }
            if packet["kind"] as? String == "macroCommand" {
                total += WatchProtocol.number(command[key == "water_ml" ? "waterMl" : key])
            }
            if packet["kind"] as? String == "quickaddCommand" {
                let items = (quickadd["suggested"] as? [WatchJSON] ?? []) + (quickadd["recent"] as? [WatchJSON] ?? []) + (quickadd["recipes"] as? [WatchJSON] ?? [])
                if let food = items.first(where: { item in
                    if let recipeId = command["recipeId"] as? NSNumber { return item["recipeId"] as? NSNumber == recipeId }
                    return item["foodId"] as? NSNumber == command["foodId"] as? NSNumber
                }) {
                    let factor = command["recipeId"] != nil ? WatchProtocol.number(command["portionAmount"]) :
                        WatchProtocol.number(command["portionAmount"]) / max(0.01, WatchProtocol.number(food["portionAmount"]))
                    let foodKey = key == "calories" ? "kcal" : key == "fats" ? "fat" : key
                    total += WatchProtocol.number(food[foodKey]) * factor
                }
            }
        }
        return total
    }
    var fasting: WatchJSON {
        let waiting = (transport.disk.read("outbox") as? [WatchJSON] ?? [])
            .filter { $0["kind"] as? String == "fastingCommand" }
            .map { WatchProtocol.json($0["payload"]) }
        return BodyLogic.fasting(WatchProtocol.payload(WatchProtocol.json(cache["fasting"])), after: waiting)
    }
    var workouts: [WatchJSON] {
        let all = decodedOnce("workouts") { WatchProtocol.array($0["workouts_json"]) }
        return all.filter(isToday) + all.filter { !isToday($0) }
    }
    var catalog: [WatchJSON] { decodedOnce("catalog") { WatchProtocol.array($0["catalog_json"]) } }
    var quickadd: WatchJSON { decodedOnce("quickadd") { WatchProtocol.decode($0["quickadd_json"]) } }
    /// What the member arranged on the phone or here.
    @Published private(set) var layout = WatchLayout.standard
    /// The phone's rest and superset options.
    @Published private(set) var training = WatchTraining()
    /// Reads the arrangement again and puts its colours on.
    func applyLayout() {
        let phone = LayoutLogic.message(WatchProtocol.json(cache["layout"]))
        let next = LayoutLogic.layout(phone: phone, local: WatchProtocol.json(transport.disk.read("layoutLocal")))
        // Before the publish, so what redraws finds the new colours.
        HxTheme.palette = LayoutLogic.palette(next, phone: phone)
        layout = next
        training = WatchTraining(phone: phone)
    }
    /// The colours the phone offers; none before the first message.
    var colourChoices: [ColourChoice] {
        LayoutLogic.choices(phone: LayoutLogic.message(WatchProtocol.json(cache["layout"])))
    }
    /// A change made here: kept, drawn at once and sent to the phone.
    func arrange(_ change: (inout WatchLayout) -> Void) {
        var next = layout
        change(&next)
        guard next != layout else { return }
        next.stamp(now: WatchProtocol.now)
        guard transport.disk.update({ $0["layoutLocal"] = next.json }) else {
            notice = "Could not save. Please try again."
            return
        }
        applyLayout()
        tellPhoneLayout()
    }
    /// The phone's copy is behind: after a change here, or one it never got.
    private func tellPhoneLayout() {
        guard let mine = LayoutLogic.unheard(phone: LayoutLogic.message(WatchProtocol.json(cache["layout"])),
                                             local: WatchProtocol.json(transport.disk.read("layoutLocal"))) else { return }
        command("layoutCommand", values: ["layout_json": WatchProtocol.encode(mine.json)], quiet: true, replacing: true)
    }
    func isToday(_ item: WatchJSON) -> Bool {
        item["scheduledToday"] as? Bool == true && item["scheduledDate"] as? String == WatchProtocol.day()
    }
    init() {
        active = transport.disk.read("active") as? WatchJSON
        summary = transport.disk.read("summary") as? WatchJSON
        cache = loadCache()
        unpackActive()
        applyLayout()
        transport.onPacket = { [weak self] packet, done in
            guard let self = self else { done(false); return }
            if packet["kind"] as? String == "rest" {
                let args = WatchProtocol.json(packet["payload"])
                _ = self.receiveRest(WatchProtocol.decode(args["rest_json"]), completion: done)
                return
            }
            done(self.receive(packet))
        }
        transport.onStatus = { [weak self] in self?.refreshStatus() }
        // The phone's totals may already hold it; the face must not count both.
        transport.onTotalsChanged = { [weak self] in self?.projectWidgets() }
        transport.activate()
        retryTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.transport.flush() }
        WorkoutHealth.shared.recover()
        refreshStatus()
    }
    /// Reads the files. An older build kept it all in the transport's.
    private func loadCache() -> WatchJSON {
        if let old = transport.disk.read("cache") as? WatchJSON {
            let moved = cacheDisks.allSatisfy { kind, disk in
                guard let value = old[kind], disk.read("value") == nil else { return true }
                return disk.update { $0["value"] = value }
            }
            if moved { _ = transport.disk.update { $0.removeValue(forKey: "cache") } }
        }
        return cacheDisks.compactMapValues { $0.read("value") }
    }
    func refreshStatus() {
        let next = statusLine
        if next != status { status = next }
    }
    private var statusLine: String {
        let pending = transport.pending
        if pending > 0 { return "\(pending) pending · " + (transport.reachable ? "syncing" : "offline") }
        else if let confirmed = transport.disk.read("lastConfirmedAt") as? NSNumber {
            let date = Date(timeIntervalSince1970: confirmed.doubleValue / 1000)
            return "Synced " + date.formatted(date: .omitted, time: .shortened)
        }
        return transport.reachable ? "iPhone connected" : "Offline · saved on watch"
    }
    func requestSync() {
        _ = transport.enqueue(kind: "requestSync", payload: [:], replacing: true)
        transport.flush()
    }
    private func receive(_ packet: WatchJSON) -> Bool {
        let kind = packet["kind"] as? String ?? ""
        let args = WatchProtocol.json(packet["payload"])
        if kind == "session" { return receiveSession(WatchProtocol.decode(args["session_json"])) }
        if kind == "end" {
            let id = args["entity_id"] as? String ?? ""
            guard !id.isEmpty else { return false }
            // A workout discarded on the phone must not come back as finished.
            if active?["entityId"] as? String == id {
                finish(discard: WorkoutLogic.discards(endOutcome: args["outcome"]))
            } else if WorkoutLogic.removes(endOutcome: args["outcome"]) {
                guard forgetFinished(id) else { return false }
            }
            return rememberTerminal(id)
        }
        if kind == "healthOwnership" {
            let id = args["entityId"] as? String ?? ""
            let ownership = WatchProtocol.json(args["ownership"])
            guard transport.disk.update({ state in
                var owners = state["healthOwners"] as? WatchJSON ?? [:]
                owners[id] = ownership; state["healthOwners"] = owners
            }) else { return false }
            WorkoutHealth.shared.resolveOwnership(id: id, ownership: ownership)
            return true
        }
        if kind == "rest" { return receiveRest(WatchProtocol.decode(args["rest_json"])) }
        if kind == "achievement" {
            let item = WatchProtocol.decode(args["achievement_json"])
            notice = [item["label"] as? String, item["value"] as? String].compactMap { $0 }.joined(separator: " · ")
            WKInterfaceDevice.current().play(.success)
            return true
        }
        guard ["macros", "cns", "fasting", "quickadd", "catalog", "workouts", "layout"].contains(kind) else { return false }
        if kind != "fasting",
           WatchProtocol.number(WatchProtocol.json(cache[kind])["snapshotAtEpochMs"]) > WatchProtocol.number(args["snapshotAtEpochMs"]) { return true }
        var next = cache
        if kind == "fasting" {
            let remote = WatchProtocol.decode(args["fasting_json"])
            let local = WatchProtocol.json(cache["fasting"])
            if !local.isEmpty && !WatchProtocol.newer(remote, than: local) { return true }
            next[kind] = remote
        } else { next[kind] = args }
        guard let value = next[kind], cacheDisks[kind]?.update({ $0["value"] = value }) == true else { return false }
        cache = next
        if kind == "layout" { applyLayout(); tellPhoneLayout() }
        projectWidgets()
        return true
    }
    private func receiveSession(_ incoming: WatchJSON) -> Bool {
        guard let id = incoming["entityId"] as? String,
              WatchProtocol.int(incoming["schemaVersion"]) == 2 else { return false }
        if (transport.disk.read("terminal") as? [String] ?? []).contains(id) { return true }
        if let currentId = active?["entityId"] as? String, currentId != id {
            notice = "Another workout is active on iPhone. This workout stays on your watch."
            return true
        }
        var merged = incoming
        var body = WatchProtocol.payload(incoming)
        if let local = active {
            // Structural changes follow the envelope revision; live values
            // follow their independent stamps even when envelopes cross.
            let localBody = WatchProtocol.payload(local)
            let incomingWins = WatchProtocol.newer(incoming, than: local)
            let remoteExercises = body["exercises"] as? [WatchJSON] ?? []
            let localExercises = localBody["exercises"] as? [WatchJSON] ?? []
            var chosen = incomingWins ? remoteExercises : localExercises
            let other = incomingWins ? localExercises : remoteExercises
            for i in chosen.indices {
                guard let id = chosen[i]["wireId"] as? String,
                      let peer = other.first(where: { $0["wireId"] as? String == id }) else { continue }
                var sets = chosen[i]["sets"] as? [WatchJSON] ?? []
                let peerSets = peer["sets"] as? [WatchJSON] ?? []
                for j in sets.indices {
                    if let id = sets[j]["wireId"] as? String,
                       let peerSet = peerSets.first(where: { $0["wireId"] as? String == id }) {
                        sets[j] = WatchProtocol.mergeSet(sets[j], local: peerSet, fallback: incomingWins ? incoming : local)
                    }
                }
                chosen[i]["sets"] = sets
            }
            if !incomingWins { merged = local; body = localBody }
            body["exercises"] = chosen
        }
        merged["payload"] = body
        guard transport.disk.update({ state in
            state["active"] = merged
            state["revision"] = max(WatchProtocol.number(state["revision"]), WatchProtocol.number(incoming["revision"]))
        }) else { return false }
        rememberPhoneSwaps(id: id, WatchProtocol.payload(incoming)["swaps"] as? [WatchJSON])
        let isNew = active == nil
        active = merged
        if isNew {
            WorkoutHealth.shared.start(id: id, start: Date(timeIntervalSince1970: WatchProtocol.number(body["startedAtEpochMs"]) / 1000))
            claimHealth()
        }
        projectWidgets()
        return true
    }
    private func claimHealth() {
        guard active != nil else { return }
        var body = payload
        body["healthExport"] = ["owner": "watch", "status": "pending"]
        commit(body, action: "healthClaim")
    }
    func start(_ template: WatchJSON?) {
        guard active == nil else { notice = "Finish the active workout first."; return }
        let template = template ?? ["id": "empty", "name": "Free workout", "exercises": []]
        let id = UUID().uuidString
        let body: WatchJSON = ["template": template, "startedAtEpochMs": WatchProtocol.now,
                              "currentExerciseIndex": 0, "currentSetIndex": 0,
                              "healthExport": ["owner": "watch", "status": "pending"],
                              "exercises": (template["exercises"] as? [WatchJSON] ?? []).map(makeExercise)]
        let envelope = WatchProtocol.envelope(entity: "active_workout", id: id, revision: revision, payload: body)
        guard send(envelope, action: "updated") else { return }
        active = envelope
        if let routineId = template["routineId"] {
            let baseline = RoutineEdits.baseline(body["exercises"] as? [WatchJSON] ?? [])
            _ = transport.disk.update { $0["routine"] = ["sessionId": id, "routineId": routineId,
                                                          "name": template["name"] ?? "", "baseline": baseline] }
        }
        WorkoutHealth.shared.start(id: id, start: Date())
        projectWidgets()
    }
    func makeExercise(_ template: WatchJSON) -> WatchJSON {
        let planned = template["plannedSets"] as? [WatchJSON] ?? []
        let count = max(1, WatchProtocol.int(template["targetSets"]))
        let sets = planned.isEmpty ? (0..<count).map { i in
            ["wireId": "watch_set_" + UUID().uuidString, "setIndex": i + 1,
             "weight": 0, "reps": 0, "completed": false, "setType": "standard"] as WatchJSON
        } : planned.enumerated().map { i, row -> WatchJSON in
            var set = row
            set["wireId"] = "watch_set_" + UUID().uuidString
            set["setIndex"] = i + 1
            set["weight"] = 0; set["reps"] = 0; set["completed"] = false
            return set
        }
        return ["wireId": "watch_exercise_" + UUID().uuidString, "template": template, "sets": sets,
                "supersetGroup": template["supersetGroup"] ?? NSNull()]
    }
    @discardableResult private func send(_ envelope: WatchJSON, action: String, saveTemplate: Bool = false, terminal: Bool = false) -> Bool {
        let id = UUID().uuidString
        let event: WatchJSON = ["eventId": id, "action": action, "session_json": WatchProtocol.encode(envelope), "saveAsTemplate": saveTemplate]
        // Every event carries the whole workout, so the newest state or the end
        // replaces the states still waiting for the phone.
        let entity = envelope["entityId"] as? String
        let isState = action == "updated"
        let saved = transport.enqueue(kind: "workout", payload: event, id: id, series: isState ? entity : nil,
                                      superseding: isState || terminal ? entity : nil) { state in
            state["revision"] = envelope["revision"]
            if terminal {
                state.removeValue(forKey: "active")
                state["summary"] = envelope
                var snapshots = state["healthWorkoutSnapshots"] as? WatchJSON ?? [:]
                snapshots[envelope["entityId"] as! String] = envelope
                state["healthWorkoutSnapshots"] = snapshots
                var ended = state["terminal"] as? [String] ?? []
                ended.append(envelope["entityId"] as! String)
                state["terminal"] = ended
            } else { state["active"] = envelope }
        }
        if !saved { notice = "Could not save. Please try again." }
        return saved
    }
    func commit(_ body: WatchJSON, action: String = "updated") {
        guard let id = active?["entityId"] as? String else { return }
        let envelope = WatchProtocol.envelope(entity: "active_workout", id: id, revision: revision, payload: body)
        if send(envelope, action: action) { active = envelope; projectWidgets() }
    }
    func mutateExercises(_ change: (inout [WatchJSON]) -> Void) {
        var body = payload; var list = exercises
        change(&list); body["exercises"] = list; commit(body)
    }
    /// The phone lists all its swaps each time, so the newest list replaces the last.
    private func rememberPhoneSwaps(id: String, _ swaps: [WatchJSON]?) {
        var saved = WatchProtocol.json(transport.disk.read("routine"))
        guard let swaps = swaps, saved["sessionId"] as? String == id else { return }
        saved["phoneSwaps"] = swaps
        _ = transport.disk.update { $0["routine"] = saved }
    }
    private func rememberSwap(from: WatchJSON, to: WatchJSON) {
        var saved = routine
        guard !saved.isEmpty else { return }
        saved["swaps"] = (saved["swaps"] as? [WatchJSON] ?? []) + [RoutineEdits.swap(from: from, to: to)]
        _ = transport.disk.update { $0["routine"] = saved }
    }
    private func template(of index: Int) -> WatchJSON { WatchProtocol.json(exercises[index]["template"]) }
    func addExercise(_ exercise: WatchJSON) {
        let template = WorkoutLogic.added(exercise)
        mutateExercises { $0.append(makeExercise(template)) }
    }
    func swapExercise(_ index: Int, with template: WatchJSON) {
        guard exercises.indices.contains(index) else { return }
        let old = self.template(of: index)
        rememberSwap(from: old, to: template)
        let fresh = makeExercise(template)
        mutateExercises {
            $0 = WorkoutLogic.swapping($0, at: index, for: fresh) { "watch_set_" + UUID().uuidString }
        }
        focus = WorkoutLogic.focus(afterSwapping: fresh, in: exercises)
    }
    /// Changes a set's style, tools or effort: no new weight, no rest, no record.
    func editSet(exercise: Int, index: Int, _ edit: (inout WatchJSON) -> Void) {
        guard exercises.indices.contains(exercise) else { return }
        mutateExercises { list in
            var sets = list[exercise]["sets"] as? [WatchJSON] ?? []
            guard sets.indices.contains(index) else { return }
            edit(&sets[index]); list[exercise]["sets"] = sets
        }
    }
    func setRest(exercise: Int, seconds: Int) {
        guard exercises.indices.contains(exercise) else { return }
        mutateExercises { $0[exercise]["restSeconds"] = seconds }
    }
    /// One-tap notes, kept beside the workout until it is finished.
    private var notes: WatchJSON {
        let saved = WatchProtocol.json(transport.disk.read("notes"))
        guard let id = active?["entityId"] as? String, saved["sessionId"] as? String == id else { return [:] }
        return WatchProtocol.json(saved["rows"])
    }
    var noteLines: [String] { notes.keys.sorted().map { "\($0): \(notes[$0] as? String ?? "")" } }
    func note(_ label: String) -> String? { notes[label] as? String }
    func setNote(_ label: String, _ text: String?) {
        guard let id = active?["entityId"] as? String else { return }
        var rows = notes
        rows[label] = text
        _ = transport.disk.update { $0["notes"] = ["sessionId": id, "rows": rows] }
        objectWillChange.send()
    }
    /// Returns the record this set just made, if it made one.
    @discardableResult func saveSet(exercise: Int, index: Int, set: WatchJSON, completed: Bool) -> LiftRecord? {
        guard exercises.indices.contains(exercise) else { return nil }
        let before = exercises[exercise]["sets"] as? [WatchJSON] ?? []
        guard before.indices.contains(index) else { return nil }
        let wasCompleted = before[index]["completed"] as? Bool == true
        var edited = WorkoutLogic.stamped(set, wasCompleted: wasCompleted, completed: completed, now: WatchProtocol.now)
        edited["syncVersions"] = WorkoutLogic.versions(before: before[index], after: edited,
                                                       newStamp: ["revision": revision, "origin": "watch"])
        mutateExercises { list in var sets = before; sets[index] = edited; list[exercise]["sets"] = sets }
        guard completed else { return nil }
        WKInterfaceDevice.current().play(.success)
        // Editing an old set is not a new effort, so it starts no rest.
        if !wasCompleted && layout.switches.autoRest {
            let seconds = WorkoutLogic.rest(after: exercise, in: exercises, training: training)
            if seconds > 0 { startRest(seconds: seconds) }
            // On to the partner: the rest before this set is over.
            else if let end = restEnd, end > Date() { cancelRest() }
        }
        return WorkoutLogic.record(template: template(of: exercise), set: edited, previous: before)
    }
    func removeExercise(_ index: Int) {
        guard exercises.indices.contains(index) else { return }
        mutateExercises { $0.remove(at: index) }
    }
    func removeSet(exercise: Int, index: Int) {
        guard exercises.indices.contains(exercise) else { return }
        mutateExercises { list in
            var sets = list[exercise]["sets"] as? [WatchJSON] ?? []
            guard sets.indices.contains(index) else { return }
            sets.remove(at: index); list[exercise]["sets"] = sets
        }
    }
    func appendSet(_ index: Int) {
        guard exercises.indices.contains(index) else { return }
        mutateExercises { list in
            guard list.indices.contains(index) else { return }
            var sets = list[index]["sets"] as? [WatchJSON] ?? []
            sets.append(["wireId": "watch_set_" + UUID().uuidString, "setIndex": sets.count + 1,
                         "weight": 0, "reps": 0, "completed": false, "setType": "standard"])
            list[index]["sets"] = sets
        }
    }
    func askToFinish(saveTemplate: Bool = false, unasked: Bool = false) {
        finishSavesTemplate = saveTemplate
        finishUnasked = unasked
        finishing = true
    }
    func finish(discard: Bool, keepInRoutine: Bool = false, saveTemplate: Bool = false) {
        guard let session = active, let id = session["entityId"] as? String else { return }
        let body = WorkoutLogic.closing(
            payload, now: WatchProtocol.now, energy: WorkoutHealth.shared.energy,
            heart: discard ? nil : WorkoutHealth.shared.summary(id: id),
            routine: discard ? [:] : routine.merging(["edits": routineEdits]) { _, new in new }, keepInRoutine: keepInRoutine, notes: discard ? [] : noteLines)
        let final = WatchProtocol.envelope(entity: "active_workout", id: id, revision: revision, payload: body)
        guard send(final, action: discard ? "discarded" : "finished", saveTemplate: saveTemplate, terminal: true) else { return }
        summary = discard ? nil : final
        active = nil
        if discard { discards += 1 }
        cancelRest()
        WorkoutHealth.shared.finish(id: id, discard: discard)
        projectWidgets()
    }
    /// Takes a finished workout out of "Last workout" and Apple Health.
    private func forgetFinished(_ id: String) -> Bool {
        if summary?["entityId"] as? String == id {
            guard transport.disk.update({ $0.removeValue(forKey: "summary") }) else { return false }
            summary = nil
        }
        WorkoutHealth.shared.remove(id: id)
        return true
    }
    @discardableResult private func rememberTerminal(_ id: String) -> Bool {
        transport.disk.update { state in
            var ended = state["terminal"] as? [String] ?? []
            if !ended.contains(id) { ended.append(id) }; state["terminal"] = ended
        }
    }
    @discardableResult func healthSaved(id: String, uuid: String) -> Bool {
        let archived = WatchProtocol.json(transport.disk.read("healthWorkoutSnapshots"))[id] as? WatchJSON
        let raw = active?["entityId"] as? String == id ? active : archived ?? transport.disk.read("summary") as? WatchJSON
        guard let source = raw, source["entityId"] as? String == id else { return false }
        var body = WatchProtocol.payload(source)
        body["healthExport"] = ["owner": "watch", "status": "saved", "healthKitUuid": uuid]
        let envelope = WatchProtocol.envelope(entity: "active_workout", id: id, revision: revision, payload: body)
        let eventId = UUID().uuidString
        return transport.enqueue(kind: "workout", payload: ["eventId": eventId, "action": "healthSaved", "session_json": WatchProtocol.encode(envelope)], id: eventId) { state in
            var snapshots = state["healthWorkoutSnapshots"] as? WatchJSON ?? [:]
            snapshots.removeValue(forKey: id); state["healthWorkoutSnapshots"] = snapshots
        }
    }
    /// Queues a change for the phone. `quiet` leaves the popup out where the
    /// screen already shows that it worked.
    /// `replacing`: only the latest of this kind is worth delivering.
    @discardableResult func command(_ kind: String, values: WatchJSON, quiet: Bool = false,
                                    replacing: Bool = false) -> Bool {
        var command = values
        command["commandId"] = UUID().uuidString
        command["createdAtEpochMs"] = WatchProtocol.now
        command["localDate"] = WatchProtocol.day()
        if transport.enqueue(kind: kind, payload: command, id: command["commandId"] as! String, replacing: replacing) {
            WKInterfaceDevice.current().play(.success)
            if !quiet { notice = transport.reachable ? "Saved · syncing with iPhone" : "Saved on watch · waiting for iPhone" }
            objectWillChange.send()
            projectWidgets()
            return true
        }
        notice = "Could not save. Please try again."
        return false
    }
    /// `startedAt`: the fast the question was about; starting one needs none.
    func fast(_ action: FastAction, startedAt: Int64? = nil, hours: Int = 16) {
        guard let values = BodyLogic.fastCommand(action, fasting: fasting, startedAt: startedAt, hours: hours,
                                                 now: WatchProtocol.now) else {
            if action != .start { notice = "This fast has already ended" }
            return
        }
        if command("fastingCommand", values: values, quiet: action == .discard), action == .discard {
            notice = "Fast discarded"
        }
    }
    /// `byHand`: asked for, not the rest that follows a logged set.
    func startRest(seconds: Int, byHand: Bool = false) {
        guard seconds > 0 else { cancelRest(); return }
        var rest: WatchJSON = ["endsAtEpochMs": WatchProtocol.now + Int64(seconds * 1000), "totalSeconds": seconds, "alert": true]
        if byHand { rest["changedAtEpochMs"] = WatchProtocol.now }
        if scheduleRest(rest) && byHand { tellPhoneRest(rest) }
    }
    /// The member is done resting. Remembered, so the phone cannot bring it back.
    func skipRest() {
        cancelRest()
        let skipped: WatchJSON = ["endsAtEpochMs": 0, "totalSeconds": 0, "changedAtEpochMs": WatchProtocol.now]
        _ = transport.disk.update { $0["rest"] = skipped }
        tellPhoneRest(skipped)
    }
    private func tellPhoneRest(_ rest: WatchJSON) {
        guard active != nil else { return }
        var body = payload
        body["rest"] = rest.filter { ["endsAtEpochMs", "totalSeconds", "changedAtEpochMs"].contains($0.key) }
        commit(body)
    }
    /// A rest from the phone, unless the watch changed it since. Handled either
    /// way, so the phone does not ring in the watch's place.
    private func receiveRest(_ rest: WatchJSON, completion: ((Bool) -> Void)? = nil) -> Bool {
        guard WorkoutLogic.restWins(rest, over: WatchProtocol.json(transport.disk.read("rest"))) else {
            completion?(true)
            return true
        }
        return scheduleRest(rest, completion: completion)
    }
    var restTotal: Double { WatchProtocol.number(WatchProtocol.json(transport.disk.read("rest"))["totalSeconds"]) }
    /// The rest screen's -15 and +15. Taking more than is left ends the rest.
    func adjustRest(_ seconds: Int) {
        guard let end = restEnd, end > Date() else { return }
        let rest = WatchProtocol.json(transport.disk.read("rest"))
        guard var moved = WorkoutLogic.adjustedRest(rest, by: seconds, now: WatchProtocol.now) else {
            skipRest()
            return
        }
        moved["changedAtEpochMs"] = WatchProtocol.now
        if scheduleRest(moved) { tellPhoneRest(moved) }
    }
    /// Taps on 3, 2, 1 and a stronger one at 0. The workout session keeps the
    /// app running, so these land with the wrist down too.
    private var restTaps: [DispatchWorkItem] = []
    private func scheduleRestTaps(until end: TimeInterval, alert: Bool) {
        restTaps.forEach { $0.cancel() }
        restTaps = []
        guard alert else { return }
        let remaining = end - Date().timeIntervalSince1970
        for before in [3.0, 2, 1, 0] where remaining > before {
            let tap = DispatchWorkItem { WKInterfaceDevice.current().play(before == 0 ? .notification : .click) }
            restTaps.append(tap)
            DispatchQueue.main.asyncAfter(deadline: .now() + remaining - before, execute: tap)
        }
    }
    func cancelRest() {
        scheduleRestTaps(until: 0, alert: false)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["herculex-rest"])
        _ = transport.disk.update { $0.removeValue(forKey: "rest") }; objectWillChange.send()
    }
    var restEnd: Date? {
        let ms = WatchProtocol.number(WatchProtocol.json(transport.disk.read("rest"))["endsAtEpochMs"])
        return ms > 0 ? Date(timeIntervalSince1970: ms / 1000) : nil
    }
    private func scheduleRest(_ rest: WatchJSON, completion: ((Bool) -> Void)? = nil) -> Bool {
        guard active != nil else { completion?(false); return false }
        if let id = rest["entityId"] as? String, id != active?["entityId"] as? String { completion?(false); return false }
        let endsAt = WatchProtocol.number(rest["endsAtEpochMs"]) / 1000
        guard transport.disk.update({ $0["rest"] = rest }) else { completion?(false); return false }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["herculex-rest"])
        let remaining = endsAt - Date().timeIntervalSince1970
        scheduleRestTaps(until: endsAt, alert: rest["alert"] as? Bool == true)
        if rest["alert"] as? Bool == true && remaining > 0 {
            let content = UNMutableNotificationContent()
            content.title = "It's go time"
            content.body = rest["label"] as? String ?? "Time for your next set"
            content.sound = .default
            let request = UNNotificationRequest(identifier: "herculex-rest", content: content,
                                                trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, remaining), repeats: false))
            center.getNotificationSettings { settings in
                guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
                    completion?(false); return
                }
                DispatchQueue.main.async {
                    // Authorization and scheduling callbacks can return after
                    // a newer timer/cancel. Never reinstall the old alert.
                    guard WatchProtocol.number(WatchProtocol.json(self.transport.disk.read("rest"))["endsAtEpochMs"]) == WatchProtocol.number(rest["endsAtEpochMs"]) else {
                        completion?(false); return
                    }
                    center.add(request) { error in
                        DispatchQueue.main.async {
                            let current = WatchProtocol.number(WatchProtocol.json(self.transport.disk.read("rest"))["endsAtEpochMs"])
                            completion?(error == nil && current == WatchProtocol.number(rest["endsAtEpochMs"]))
                        }
                    }
                }
            }
        } else { completion?(true) }
        objectWillChange.send()
        return true
    }
    private var widgetWrite: DispatchWorkItem?
    /// The face follows a moment later while the app is in use: writing its
    /// file and redrawing every piece of it held up each tap.
    private func projectWidgets() {
        widgetWrite?.cancel()
        let write = DispatchWorkItem { [weak self] in self?.flushWidgets() }
        widgetWrite = write
        guard WKApplication.shared().applicationState == .active else { return flushWidgets() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: write)
    }
    /// Writes what the face shows, if something is waiting.
    func flushWidgets() {
        guard let waiting = widgetWrite else { return }
        waiting.cancel()
        widgetWrite = nil
        var projected: WatchJSON = [:]
        projected["cns"] = cache["cns"]
        // Only what the face can show: today's workouts.
        if cache["workouts"] != nil {
            projected["workouts"] = ["workouts_json": WatchProtocol.encode(workouts.filter { $0["scheduledToday"] as? Bool == true })]
        }
        projected["fasting"] = fasting
        var projectedMacros = macros
        for key in ["calories", "protein", "carbs", "fats", "water_ml"] { projectedMacros[key] = macroValue(key) }
        projectedMacros["day"] = WatchProtocol.day()
        projected["macros"] = projectedMacros
        _ = widgets.update { $0["cache"] = projected; $0["active"] = active ?? [:]; $0["updatedAt"] = WatchProtocol.now }
        WidgetCenter.shared.reloadAllTimelines()
    }
}

private extension Dictionary where Key == String, Value == Any {
    func isSame(as other: WatchJSON) -> Bool { NSDictionary(dictionary: self).isEqual(to: other) }
}
