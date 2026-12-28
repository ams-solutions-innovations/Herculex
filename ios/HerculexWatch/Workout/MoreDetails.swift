// What the drawn set screen has no room for: timers, distance, calories, load
// details, mini-sets and the other numbers of the special set types.
import SwiftUI

struct MoreDetailsView: View {
    @EnvironmentObject var store: WatchStore
    @Environment(\.dismiss) private var dismiss
    let exerciseIndex: Int
    let setIndex: Int
    let initial: WatchJSON
    let template: WatchJSON
    @State private var values: WatchJSON
    @State private var accessory: String
    @State private var metadata: WatchJSON
    @State private var showsLoadDetails = false

    init(exerciseIndex: Int, setIndex: Int, initial: WatchJSON, template: WatchJSON) {
        self.exerciseIndex = exerciseIndex; self.setIndex = setIndex; self.initial = initial; self.template = template
        var values = initial
        if initial["completed"] as? Bool != true,
           WatchProtocol.number(values["distanceM"]) == 0, let planned = initial["targetDistanceM"] {
            values["distanceM"] = planned
        }
        _values = State(initialValue: values)
        _accessory = State(initialValue: initial["accessory"] as? String ?? "")
        _metadata = State(initialValue: WatchProtocol.decode(initial["setTypeMetaJson"]))
    }

    private var metric: String { template["loggingMetric"] as? String ?? "weight_reps" }
    private var setType: String { initial["setType"] as? String ?? "standard" }
    private var completed: Bool { initial["completed"] as? Bool ?? false }

    var body: some View {
        List {
            Text(HxWatch.name(template)).font(.caption)
            if metric.contains("time") {
                number("Duration · seconds", key: "durationSeconds")
                if let started = metadata["watchTimerStartedAtEpochMs"] as? NSNumber {
                    Text(Date(timeIntervalSince1970: started.doubleValue / 1000 - WatchProtocol.number(values["durationSeconds"])), style: .timer)
                        .font(.title3.monospacedDigit())
                    Button("Stop exercise timer") { stopTimer(); persist(completed: completed) }
                } else {
                    Button("Start exercise timer") {
                        metadata["watchTimerStartedAtEpochMs"] = WatchProtocol.now
                        persist(completed: completed)
                    }
                }
            }
            if metric.contains("distance") { number("Distance · metres", key: "distanceM", step: 5) }
            if metric.contains("calories") {
                CrownNumber(title: "Calories", value: meta("calories"))
            }
            // watchOS has no DisclosureGroup.
            Button { showsLoadDetails.toggle() } label: {
                Label("Load details", systemImage: showsLoadDetails ? "chevron.down" : "chevron.right")
            }
            if showsLoadDetails {
                number("Bodyweight · kg", key: "bodyweightKg", step: 0.5)
                number("Chains · kg", key: "chainsKg", step: 0.5)
                TextField("Accessory / band", text: $accessory)
            }
            if ["rest_pause", "myo_reps"].contains(setType) {
                repeats("Mini-set", key: "miniSets", add: 3)
            }
            if ["forced", "cheat", "myo_reps"].contains(setType) {
                repeats("Extra reps", key: "extraReps", add: 1)
            }
            ForEach(metaKeys, id: \.self) { key in CrownNumber(title: key, value: meta(key)) }
            Button("Save changes") { persist(completed: completed); dismiss() }.tint(.green)
            if completed { Button("Mark incomplete") { persist(completed: false); dismiss() } }
            Button("Delete set", role: .destructive) {
                store.removeSet(exercise: exerciseIndex, index: setIndex)
            }
        }
        .navigationTitle("Set \(setIndex + 1)")
        .modifier(ClosesWhenMoved(position: SetPosition(exercise: exerciseIndex, set: setIndex)))
    }

    private var metaKeys: [String] {
        switch setType {
        case "drop": return ["dropPercent", "drops"]
        case "rest_pause": return ["restSeconds"]
        case "myo_reps": return ["activationReps"]
        case "pause": return ["pauseSeconds"]
        case "volume_20x60": return ["percent"]
        case "down_sets": return ["startReps", "decrement"]
        case "amrap": return ["capSeconds", "rounds"]
        case "emom": return ["minutes", "repsPerMinute"]
        case "for_time": return ["elapsedSeconds"]
        default: return []
        }
    }

    /// A growing list of small counts, such as the mini-sets of rest-pause.
    @ViewBuilder private func repeats(_ title: String, key: String, add: Int) -> some View {
        let list = metadata[key] as? [Int] ?? []
        Button("Add \(title.lowercased())") { metadata[key] = list + [add] }
        ForEach(Array(list.indices), id: \.self) { index in
            CrownNumber(title: "\(title) \(index + 1)", value: Binding(get: {
                let now = metadata[key] as? [Int] ?? []
                return now.indices.contains(index) ? Double(now[index]) : 0
            }, set: {
                var now = metadata[key] as? [Int] ?? []
                if now.indices.contains(index) { now[index] = Int($0); metadata[key] = now }
            }), maximum: 100)
        }
        if !list.isEmpty { Button("Remove last \(title.lowercased())") { metadata[key] = Array(list.dropLast()) } }
    }

    private func meta(_ key: String) -> Binding<Double> {
        Binding(get: { WatchProtocol.number(metadata[key]) }, set: { metadata[key] = $0 })
    }
    private func number(_ title: String, key: String, step: Double = 1) -> some View {
        CrownNumber(title: title, value: Binding(get: { WatchProtocol.number(values[key]) }, set: { values[key] = $0 }), step: step)
    }
    private func persist(completed: Bool) {
        values["accessory"] = accessory.isEmpty ? nil : accessory
        values["setTypeMetaJson"] = WatchProtocol.encode(metadata)
        store.saveSet(exercise: exerciseIndex, index: setIndex, set: values, completed: completed)
    }
    private func stopTimer() {
        if let started = metadata["watchTimerStartedAtEpochMs"] as? NSNumber {
            values["durationSeconds"] = WatchProtocol.number(values["durationSeconds"])
                + max(0, (Double(WatchProtocol.now) - started.doubleValue) / 1000).rounded()
            metadata.removeValue(forKey: "watchTimerStartedAtEpochMs")
        }
    }
}
