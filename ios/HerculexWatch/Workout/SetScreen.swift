// Do a set: the weight and reps, drawn large and changed with one thumb.
import SwiftUI
import WatchKit

struct SetScreen: View {
    @EnvironmentObject var store: WatchStore
    @Environment(\.dismiss) private var dismiss
    @State private var position: SetPosition
    /// Only what was changed here; the rest keeps following the stored set.
    @State private var overrides: [SetField: Double] = [:]
    /// The value the crown changes.
    @State private var ringed: SetField?
    /// The value shown large while it is moving.
    @State private var big: SetField?
    @State private var bumps = 0
    @State private var crown = 0.0
    @State private var crownApplied = 0
    /// The set the running rest leads to; set while the rest screen is open.
    @State private var resting: SetPosition?
    /// Shown over everything until it is tapped away.
    @State private var record: LiftRecord?
    /// The list as this screen last saw it.
    @State private var seen: [ExerciseMark] = []

    init(exercise: Int, set: Int, holdBig: SetField? = nil) {
        _position = State(initialValue: SetPosition(exercise: exercise, set: set))
        _big = State(initialValue: holdBig)
    }

    private var exercise: WatchJSON? {
        store.exercises.indices.contains(position.exercise) ? store.exercises[position.exercise] : nil
    }
    private var sets: [WatchJSON] { exercise?["sets"] as? [WatchJSON] ?? [] }
    private var stored: WatchJSON { sets.indices.contains(position.set) ? sets[position.set] : [:] }
    private var template: WatchJSON { WatchProtocol.json(exercise?["template"]) }
    private var kind: LoadKind { LoadKind(equipment: template["equipment"] as? String) }
    private var fields: [SetField] { WorkoutLogic.fields(metric: template["loggingMetric"] as? String) }
    private var best: Double { WatchProtocol.number(template["bestOneRepMaxKg"]) }
    private var done: Bool { stored["completed"] as? Bool == true }
    private var start: WatchJSON {
        store.startingValues(at: position)
    }
    /// The stored values themselves; a change to them wins over what is typed.
    private var values: [Double] {
        fields.map { WatchProtocol.number(($0 == .calories ? WatchProtocol.decode(stored["setTypeMetaJson"]) : stored)[$0.key]) }
    }
    private func current(_ field: SetField) -> Double {
        if let changed = overrides[field] { return changed }
        let source = field == .calories ? WatchProtocol.decode(start["setTypeMetaJson"]) : start
        return WatchProtocol.number(source[field.key])
    }
    private func lastValue(_ field: SetField) -> Double? {
        let value = WatchProtocol.number(template[field == .weight ? "lastWeight" : field == .reps ? "lastReps" : ""])
        return value > 0 ? value : nil
    }

    var body: some View {
        HxCanvas { u in
            if exercise == nil {
                Text("Workout finished").font(u.title(28)).at(u, 0, 190, 368, 60)
            } else {
                header(u)
                blocks(u)
                hero(u, fields[0])
                if fields.count > 1 { second(u, fields[1]) }
                bottom(u)
                if let field = big { bigValue(u, field) }
                if let record = record {
                    RecordScreen(record: record, slug: template["slug"] as? String, button: nextTitle) {
                        self.record = nil
                        proceed()
                    }
                }
            }
        }
        .focusable()
        .digitalCrownRotation($crown, from: -100_000, through: 100_000, by: 1, sensitivity: .low,
                              isContinuous: false, isHapticFeedbackEnabled: false)
        .onChange(of: crown) { _, value in
            let steps = Int(value.rounded()) - crownApplied
            guard steps != 0 else { return }
            crownApplied += steps
            guard record == nil else { return }
            bump(ringed ?? fields[0], by: steps, fast: false)
        }
        .task(id: bumps) {
            guard bumps > 0 else { return }
            try? await Task.sleep(for: .milliseconds(900))
            if !Task.isCancelled { big = nil }
        }
        .onChange(of: values) { _, _ in overrides = [:] }
        .onAppear { sync() }
        .onChange(of: WorkoutLogic.marks(store.exercises)) { _, _ in sync() }
        .navigationDestination(item: $resting) { RestScreen(next: $0) }
        // The big value takes over the top, where the two buttons are.
        .toolbar(big == nil && record == nil ? .visible : .hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { OptionsScreen(position: position) } label: {
                    Image(systemName: "slider.horizontal.3").foregroundStyle(.white)
                        .overlay(alignment: .topTrailing) {
                            if SetStyle.of(stored) != .standard || !(stored["tools"] as? [String] ?? []).isEmpty {
                                Circle().fill(HxTheme.amber).frame(width: 8, height: 8).offset(x: 5, y: -4)
                            }
                        }
                }
                .tint(HxTheme.button)
                .accessibilityLabel("Options")
            }
        }
    }

    // MARK: top

    /// The exercise, or the running rest as a way back to it.
    private func header(_ u: HxScale) -> some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            if let end = store.restEnd, end > context.date {
                let left = end.timeIntervalSince(context.date)
                Button { resting = position } label: {
                    Text(WorkoutLogic.value(left.rounded(.up), of: .duration))
                        .font(u.title(24)).monospacedDigit().foregroundStyle(.black)
                        .frame(width: u(112), height: u(34))
                        .background(HxTheme.rest(elapsed: 1 - left / max(store.restTotal, left)), in: Capsule())
                }
                .buttonStyle(.plain).accessibilityLabel("Back to rest timer")
            } else {
                Text(WorkoutLogic.shortName(template["name"] as? String ?? "Exercise"))
                    .font(u.title(24)).lineLimit(1).minimumScaleFactor(u.fit(24, 0.92))
            }
        }
        .at(u, 92, 46 + u.clockShift, 184, 36)
    }

    @ViewBuilder private func blocks(_ u: HxScale) -> some View {
        let counts = store.exercises.map { ($0["sets"] as? [WatchJSON] ?? []).count }
        let top = SetRow.centre - SetRow.touch / 2
        Rectangle().fill(HxTheme.dim).at(u, 64, SetRow.centre - 3, 240, 6)
        turn(u, "chevron.left", "Previous set", counts: counts, by: -1)
            .at(u, SetRow.leftX - SetRow.touch / 2, top, SetRow.touch, SetRow.touch)
        HStack(spacing: u(7)) {
            ForEach(Array(WorkoutLogic.blockWindow(count: sets.count, current: position.set)), id: \.self) { index in
                let here = index == position.set, logged = sets[index]["completed"] as? Bool == true
                Button { go(SetPosition(exercise: position.exercise, set: index)) } label: {
                    Text("\(index + 1)").font(u.title(26))
                        .foregroundStyle(here ? Color.black : .white)
                        .frame(maxWidth: u(48)).frame(height: u(here ? SetRow.current : SetRow.other))
                        .background(here ? Color.white : logged ? HxTheme.deepBlue : HxTheme.dim,
                                    in: RoundedRectangle(cornerRadius: u(13), style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Set \(index + 1)" + (logged ? ", done" : ""))
            }
        }
        .at(u, 78, top, 212, SetRow.touch)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 20).onEnded { move(by: $0.translation.width < 0 ? 1 : -1) })
        turn(u, "chevron.right", "Next set", counts: counts, by: 1)
            .at(u, SetRow.rightX - SetRow.touch / 2, top, SetRow.touch, SetRow.touch)
    }

    private func turn(_ u: HxScale, _ symbol: String, _ label: String, counts: [Int], by delta: Int) -> some View {
        let there = WorkoutLogic.neighbour(counts: counts, exercise: position.exercise, set: position.set, by: delta)
        return Button { move(by: delta) } label: {
            Image(systemName: symbol).font(.system(size: u(22), weight: .bold))
                .frame(width: u(SetRow.arrow), height: u(SetRow.arrow)).background(HxTheme.button, in: Circle())
                .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain).opacity(there == nil ? 0.35 : 1).disabled(there == nil)
        .accessibilityLabel(label)
    }

    // MARK: values

    /// The first value: number and drawing over a strip with an arrow at each end.
    @ViewBuilder private func hero(_ u: HxScale, _ field: SetField) -> some View {
        let value = current(field), text = WorkoutLogic.value(value, of: field)
        HxCard(u: u, radius: 34, ringed: big == nil && (ringed ?? fields[0]) == field)
            .at(u, 14, SetRow.cardTop, 340, SetRow.cardBottom - SetRow.cardTop)
            .onTapGesture { ringed = field }
        // A long number takes room from the drawing.
        let long = text.count >= 6
        Group {
            if field == .weight {
                WeightShape(kind: kind, colour: loadColour(value),
                            size: WorkoutLogic.size(kg: value, best: best, kind: kind))
                    .at(u, 32, 156, long ? 92 : 116, 52)
            } else if field == .reps {
                RepsShape(reps: Int(value), last: Int(lastValue(.reps) ?? 0)).at(u, 34, 162, 130, 40)
            }
        }
        .allowsHitTesting(false)
        Text(text)
            .font(u.title(long ? 44 : text.count == 5 ? 48 : 56)).monospacedDigit().lineLimit(1)
            .minimumScaleFactor(u.fit(long ? 44 : text.count == 5 ? 48 : 56, 0.8))
            .at(u, long ? 126 : 148, 156, long ? 158 : 136, 56, alignment: .trailing)
            .allowsHitTesting(false)
        VStack(alignment: .leading, spacing: 0) {
            Text(delta(field)).font(u.text(22)).foregroundStyle(HxTheme.green).lineLimit(1).minimumScaleFactor(u.fit(22, 0.8))
            Text(field == .duration ? "" : field.unit).font(u.text(23))
        }
        .at(u, 288, 158, 62, 52, alignment: .leading)
        .allowsHitTesting(false)
        strip(u, field).at(u, 14, 216, 340, 56)
        HxArrow(u: u, symbol: "chevron.left", label: "Less \(field.unit)") { bump(field, by: -1, fast: false) }
            .at(u, 14, 216, 58, 54)
        HxArrow(u: u, symbol: "chevron.right", label: "More \(field.unit)") { bump(field, by: 1, fast: false) }
            .at(u, 296, 216, 58, 54)
    }

    private func strip(_ u: HxScale, _ field: SetField) -> ValueStrip {
        let tick: Double, every: Int
        switch field {
        case .weight: (tick, every) = (WorkoutLogic.fineStep, 8)
        case .distance: (tick, every) = (5, 10)
        case .reps: (tick, every) = (1, 5)
        case .duration, .calories: (tick, every) = (1, 10)
        }
        return ValueStrip(u: u, value: current(field), tick: tick, every: every,
                          label: { WorkoutLogic.value($0, of: field) },
                          onBump: { bump(field, by: $0, fast: $1) })
    }

    private func delta(_ field: SetField) -> String {
        if field == .weight && template["loadIsAssistance"] as? Bool == true { return "help" }
        guard let last = lastValue(field), current(field) > last else { return "" }
        return "+" + WorkoutLogic.number(((current(field) - last) * 100).rounded() / 100)
    }

    /// The second value: the number you did, its neighbours and two arrows.
    @ViewBuilder private func second(_ u: HxScale, _ field: SetField) -> some View {
        let value = current(field)
        HxCard(u: u, radius: 32, ringed: big == nil && ringed == field)
            .at(u, 14, 282, 340, 66)
            .onTapGesture { ringed = field }
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            ForEach([-1, 0, 1], id: \.self) { offset in cell(u, field, value: value, offset: offset) }
        }
        .at(u, 70, 282, 228, 52)
        if field == .reps {
            RepsShape(reps: Int(value), last: Int(lastValue(.reps) ?? 0))
                .at(u, 100, 334, 168, 9).allowsHitTesting(false)
        }
        HxArrow(u: u, symbol: "chevron.left", label: "Less \(field.unit)") { bump(field, by: -1, fast: false) }
            .at(u, 14, 288, 58, 54)
        HxArrow(u: u, symbol: "chevron.right", label: "More \(field.unit)") { bump(field, by: 1, fast: false) }
            .at(u, 296, 288, 58, 54)
    }

    @ViewBuilder private func cell(_ u: HxScale, _ field: SetField, value: Double, offset: Int) -> some View {
        let neighbour = offset == 0 ? value : WorkoutLogic.bump(field, value, by: offset, fast: false, kind: kind)
        let shown = offset == 0 || neighbour != value
        let text = shown ? WorkoutLogic.value(neighbour, of: field) : ""
        if offset == 0 {
            HStack(alignment: .firstTextBaseline, spacing: u(6)) {
                Text(text).font(u.title(44)).monospacedDigit()
                Text(field == .duration ? "" : field.unit).font(u.title(23))
            }
            .lineLimit(1).minimumScaleFactor(u.fit(23, 0.7))
            .frame(width: u(136), height: u(52))
            .onTapGesture { ringed = field }
        } else {
            Button { pick(field, neighbour) } label: {
                Text(text).font(u.title(30)).monospacedDigit().foregroundStyle(HxTheme.secondary)
                    .lineLimit(1).minimumScaleFactor(u.fit(30, 0.7))
                    .frame(width: u(46), height: u(52)).contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(!shown)
        }
    }

    /// Nil with weight colours off.
    private func loadColour(_ kg: Double) -> LoadColour? {
        store.layout.switches.weightColours ? WorkoutLogic.colour(kg: kg, best: best) : nil
    }

    // MARK: bottom and the big value

    @ViewBuilder private func bottom(_ u: HxScale) -> some View {
        let heart = store.layout.switches.heart
        if heart { HeartTile(u: u).at(u, 14, 356, 78, 78) }
        Button(action: log) {
            VStack(spacing: u(1)) {
                Text(done ? "Save set" : "Log set").font(u.title(30))
                if let last = WorkoutLogic.lastTime(template, fields: fields) {
                    Text("Last time \(last)").font(u.text(22)).lineLimit(1).minimumScaleFactor(u.fit(22, 0.8))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(HxTheme.ink)
            .background(HxTheme.action, in: Capsule())
        }
        .buttonStyle(.plain)
        .at(u, heart ? 100 : 14, 356, heart ? 254 : 340, 78)
    }

    @ViewBuilder private func bigValue(_ u: HxScale, _ field: SetField) -> some View {
        let value = current(field), text = WorkoutLogic.value(value, of: field)
        let weight = field == .weight
        let height: CGFloat = field == fields[0] ? 214 : 282
        let note = weight ? WorkoutLogic.loadNote(value, kind: kind, last: lastValue(.weight))
            : WorkoutLogic.changeNote(value, last: lastValue(field))
        Color.black.at(u, 0, 0, 368, height)
        UnevenRoundedRectangle(topLeadingRadius: u(40), bottomLeadingRadius: u(height == 214 ? 0 : 40),
                               bottomTrailingRadius: u(height == 214 ? 0 : 40), topTrailingRadius: u(40), style: .continuous)
            .fill(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: HxTheme.glow, location: 0.4),
                                         .init(color: HxTheme.tile, location: 1)], startPoint: .top, endPoint: .bottom))
            .at(u, 14, 0, 340, height)
        // The system clock stays in the middle, so the note sits under it.
        Text(note).font(u.text(24))
            .foregroundStyle(note.hasPrefix("+") ? HxTheme.green : HxTheme.secondary)
            .lineLimit(1).minimumScaleFactor(u.fit(24, 0.7))
            .at(u, 24, 46 + u.clockShift, 320, 30)
        HStack(alignment: .firstTextBaseline, spacing: u(8)) {
            Text(text).font(u.title(text.count >= 6 ? 72 : text.count == 5 ? 80 : 86)).monospacedDigit()
            if field != .duration { Text(field.unit).font(u.title(29)).foregroundStyle(HxTheme.secondary) }
        }
        .lineLimit(1)
        .at(u, 14, 72 + u.clockShift, 340, 76)
        if weight {
            WeightShape(kind: kind, colour: loadColour(value),
                        size: WorkoutLogic.size(kg: value, best: best, kind: kind))
                .at(u, 34, 148 + u.clockShift, 300, 62 - u.clockShift)
        } else if field == .reps {
            RepsShape(reps: Int(value), last: Int(lastValue(.reps) ?? 0))
                .at(u, 44, 152 + u.clockShift, 280, height == 214 ? 56 - u.clockShift : 108)
        }
    }

    // MARK: actions

    private func bump(_ field: SetField, by steps: Int, fast: Bool) {
        let value = current(field)
        let next = WorkoutLogic.bump(field, value, by: steps, fast: fast, kind: kind)
        ringed = field
        guard next != value else { return }
        pick(field, next)
    }

    private func pick(_ field: SetField, _ value: Double) {
        ringed = field
        overrides[field] = value
        big = field
        bumps += 1
        WKInterfaceDevice.current().play(.click)
    }

    private func go(_ next: SetPosition) {
        position = next
        overrides = [:]; ringed = nil; big = nil
    }

    /// Stays on its own exercise when the list changes: a swap here, or a change
    /// on the phone. Closes when that exercise is gone.
    private func sync() {
        let now = WorkoutLogic.marks(store.exercises), before = seen
        seen = now
        if let focus = store.focus {
            store.focus = nil
            return go(focus)
        }
        guard !before.isEmpty, before != now else { return }
        guard let next = WorkoutLogic.follow(position, from: before, to: now) else { return dismiss() }
        let was = before[position.exercise].sets, sets = now[next.exercise].sets
        if was.indices.contains(position.set), sets.indices.contains(next.set), was[position.set] == sets[next.set] {
            position = next
        } else {
            go(next)
        }
    }

    private func move(by delta: Int) {
        let counts = store.exercises.map { ($0["sets"] as? [WatchJSON] ?? []).count }
        if let next = WorkoutLogic.neighbour(counts: counts, exercise: position.exercise, set: position.set, by: delta) {
            go(next)
        }
    }

    /// The stored set with what was changed here.
    private func merged() -> WatchJSON {
        var set = start
        var meta = WatchProtocol.decode(set["setTypeMetaJson"])
        let hadMeta = !meta.isEmpty
        for (field, value) in overrides {
            switch field {
            case .calories: meta["calories"] = value
            case .reps: set[field.key] = Int(value)
            case .weight, .duration, .distance: set[field.key] = value
            }
        }
        if hadMeta || overrides[.calories] != nil { set["setTypeMetaJson"] = WatchProtocol.encode(meta) }
        return set
    }

    private func log() {
        var set = merged()
        // A running exercise timer stops with the set.
        var meta = WatchProtocol.decode(set["setTypeMetaJson"])
        if let started = meta["watchTimerStartedAtEpochMs"] as? NSNumber {
            let elapsed = max(0, (Double(WatchProtocol.now) - started.doubleValue) / 1000).rounded()
            set["durationSeconds"] = WatchProtocol.number(set["durationSeconds"]) + elapsed
            meta.removeValue(forKey: "watchTimerStartedAtEpochMs")
            set["setTypeMetaJson"] = WatchProtocol.encode(meta)
        }
        let wasDone = done
        let made = store.saveSet(exercise: position.exercise, index: position.set, set: set, completed: true)
        overrides = [:]; big = nil
        guard !wasDone else { return }
        if let made = made { record = made } else { proceed() }
    }

    private var after: AfterSet {
        WorkoutLogic.afterLogging(store.exercises, at: position,
                                  toPlan: store.routineId != nil && !store.changes.touchesRoutine,
                                  rotating: store.training.supersetScroll)
    }
    private var restRunning: Bool { store.restEnd.map { $0 > Date() } ?? false }
    private var nextTitle: String {
        switch after {
        case .finish: return "Finish"
        case .overview: return "Done"
        case .go: return restRunning ? "Rest" : "Next"
        }
    }

    /// After a set: the next open one. With none left, a workout that went to
    /// plan asks to finish; any other goes back to the overview.
    private func proceed() {
        switch after {
        case .finish:
            store.cancelRest()
            store.askToFinish(unasked: true)
        case .overview:
            dismiss()
        case .go(let next):
            go(next)
            if restRunning { resting = position }
        }
    }
}

/// Live heart rate; a dash when no reading is fresh.
struct HeartTile: View {
    let u: HxScale
    @ObservedObject private var health = WorkoutHealth.shared
    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { _ in
            VStack(spacing: u(4)) {
                Image(systemName: "heart.fill").font(.system(size: u(24))).foregroundStyle(HxTheme.red)
                Text(health.isLive && health.heartRate > 0 ? "\(Int(health.heartRate))" : "—")
                    .font(u.title(27)).monospacedDigit().lineLimit(1).minimumScaleFactor(u.fit(27, 0.8))
            }
            .frame(width: u(78), height: u(78))
            .background(HxTheme.heartTile, in: Circle())
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Heart rate")
    }
}
