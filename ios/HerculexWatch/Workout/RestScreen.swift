// Rest, from tired to ready. Everything is worked out from the end time, so it
// is right again the moment the wrist comes up.
import SwiftUI

/// Four times a second, and ten in the last seconds, where a circle closes each
/// second. Once a second with the wrist down. Ticks land on whole seconds.
private struct RestTicks: TimelineSchedule {
    let end: Date?
    func entries(from start: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
        let end = end ?? start
        var last: Date?
        return AnyIterator {
            guard let previous = last else { last = start; return start }
            let left = end.timeIntervalSince(previous)
            let step = mode == .lowFrequency ? 1 : left > 6 ? 0.25 : 0.1
            let steps = (left / step - 0.001).rounded(.up) - 1
            last = max(end.addingTimeInterval(-steps * step), previous.addingTimeInterval(0.01))
            return last
        }
    }
}

struct RestScreen: View {
    @EnvironmentObject var store: WatchStore
    @Environment(\.dismiss) private var dismiss
    /// The set that opens when the rest is over.
    let next: SetPosition
    /// Seconds left, held still for the demo pictures.
    var frozen: (left: Double, total: Double)?

    var body: some View {
        let line = line
        TimelineView(RestTicks(end: store.restEnd)) { context in
            let left = frozen?.left ?? max(0, store.restEnd?.timeIntervalSince(context.date) ?? 0)
            let total = frozen?.total ?? max(store.restTotal, left, 1)
            face(left: left, total: total, line: line)
        }
        .task(id: store.restEnd) {
            guard frozen == nil else { return }
            let wait = store.restEnd?.timeIntervalSinceNow ?? 0
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            if !Task.isCancelled { dismiss() }
        }
    }

    @ViewBuilder private func face(left: Double, total: Double, line: String) -> some View {
        let phase = WorkoutLogic.rest(remaining: left, total: total)
        switch phase {
        case .ready: counting("Ready?", left: left, line: line)
        case .count(let number): counting("\(number)", left: left, line: line)
        case .tired, .recovering, .almostReady, .done: ring(phase, left: left, total: total, line: line)
        }
    }

    private func ring(_ phase: WorkoutLogic.RestPhase, left: Double, total: Double, line: String) -> some View {
        let elapsed = min(1, max(0, 1 - left / total))
        let colour = HxTheme.rest(elapsed: elapsed)
        let word = phase == .tired ? "Tired" : phase == .recovering ? "Recovering" : "Almost ready"
        return HxCanvas { u in
            RadialGradient(colors: [colour.opacity(0.34), .clear], center: UnitPoint(x: 0.5, y: 0.42),
                           startRadius: 0, endRadius: u(229))
                .at(u, 0, 0, 368, 448).allowsHitTesting(false)
            Circle().stroke(colour.opacity(0.22), lineWidth: u(24)).at(u, 65, 71, 238, 238)
            Circle().trim(from: 0, to: elapsed)
                .stroke(colour, style: StrokeStyle(lineWidth: u(24), lineCap: .round))
                .rotationEffect(.degrees(-90))
                .at(u, 65, 71, 238, 238)
            VStack(spacing: u(2)) {
                Text(WorkoutLogic.value(left.rounded(.up), of: .duration)).font(u.title(84)).monospacedDigit()
                Text(word).font(u.text(25))
                HeartLine(u: u)
            }
            .lineLimit(1)
            .at(u, 70, 90, 228, 200)
            Text(line).font(u.text(24)).lineLimit(1).minimumScaleFactor(u.fit(24, 0.7)).at(u, 14, 326, 340, 32)
            nudge(u, "−15", by: -15, "15 seconds less").at(u, 14, 364, 84, 70)
            Button(action: skip) {
                Text("I’m ready").font(u.title(30)).foregroundStyle(.black)
                    .lineLimit(1).minimumScaleFactor(u.fit(30, 0.8))
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(colour, in: Capsule())
            }
            .buttonStyle(.plain)
            .at(u, 106, 364, 156, 70)
            nudge(u, "+15", by: 15, "15 seconds more").at(u, 270, 364, 84, 70)
        }
    }

    private func nudge(_ u: HxScale, _ title: String, by seconds: Int, _ label: String) -> some View {
        Button { store.adjustRest(seconds) } label: {
            Text(title).font(u.title(28)).monospacedDigit().lineLimit(1)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(HxTheme.button, in: Capsule())
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }

    /// The last five seconds: a full circle each second. Tap to start now.
    private func counting(_ text: String, left: Double, line: String) -> some View {
        let sweep = 1 - (left - (left.rounded(.up) - 1))
        let number = text.count == 1
        return HxCanvas { u in
            RadialGradient(colors: [HxTheme.hex(0x0F4A22), .black], center: .center, startRadius: 0, endRadius: u(214))
                .at(u, 0, 0, 368, 448)
            Circle().stroke(HxTheme.hex(0x173A28), lineWidth: u(28)).at(u, 34, 74, 300, 300)
            Circle().trim(from: 0, to: min(1, max(0, sweep)))
                .stroke(HxTheme.green, style: StrokeStyle(lineWidth: u(28), lineCap: .round))
                .rotationEffect(.degrees(-90))
                .at(u, 34, 74, 300, 300)
            Text(text).font(u.title(number ? 180 : 58)).monospacedDigit().lineLimit(1).at(u, 34, 124, 300, 200)
            Text(line).font(u.text(25)).lineLimit(1).minimumScaleFactor(u.fit(25, 0.7)).at(u, 70, 298, 228, 34)
            Button(action: skip) { Color.clear.contentShape(Rectangle()) }
                .buttonStyle(.plain).accessibilityLabel("Start the set now")
                .at(u, 0, 0, 368, 448)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    /// "Set 3: 30 kg × 10", or the name when another exercise is next.
    private var line: String {
        guard store.exercises.indices.contains(next.exercise) else { return "" }
        let exercise = store.exercises[next.exercise]
        let sets = exercise["sets"] as? [WatchJSON] ?? []
        guard sets.indices.contains(next.set), sets[next.set]["completed"] as? Bool != true else { return "" }
        let template = WatchProtocol.json(exercise["template"])
        let values = store.startingValues(at: next)
        let amounts = WorkoutLogic.setLine(values, fields: WorkoutLogic.fields(metric: template["loggingMetric"] as? String))
        let isOther = next.set == 0 || WorkoutLogic.partners(store.exercises, of: next.exercise).count > 1
        let title = isOther ? WorkoutLogic.shortName(template["name"] as? String ?? "Exercise") : "Set \(next.set + 1)"
        return amounts.isEmpty ? title : "\(title): \(amounts)"
    }

    private func skip() {
        store.skipRest()
        dismiss()
    }
}

/// The heart and its number in one line.
struct HeartLine: View {
    let u: HxScale
    @EnvironmentObject var store: WatchStore
    @ObservedObject private var health = WorkoutHealth.shared
    var body: some View {
        if store.layout.switches.heart && health.isLive && health.heartRate > 0 {
            HStack(spacing: u(6)) {
                Image(systemName: "heart.fill").font(.system(size: u(21))).foregroundStyle(HxTheme.red)
                Text("\(Int(health.heartRate))").font(u.text(24)).foregroundStyle(HxTheme.secondary)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
