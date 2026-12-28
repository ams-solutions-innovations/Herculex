// Options for the set being done, and the small screens behind them.
import SwiftUI
import WatchKit

/// The set an options screen changes.
protocol SetOptions {
    var store: WatchStore { get }
    var position: SetPosition { get }
}

extension SetOptions {
    var exercise: WatchJSON {
        store.exercises.indices.contains(position.exercise) ? store.exercises[position.exercise] : [:]
    }
    var sets: [WatchJSON] { exercise["sets"] as? [WatchJSON] ?? [] }
    var row: WatchJSON { sets.indices.contains(position.set) ? sets[position.set] : [:] }
    var tools: [String] { row["tools"] as? [String] ?? [] }
    var noteLabel: String {
        let name = WatchProtocol.json(exercise["template"])["name"] as? String ?? "Exercise"
        return "\(name), set \(position.set + 1)"
    }
    func change(_ edit: (inout WatchJSON) -> Void) {
        store.editSet(exercise: position.exercise, index: position.set, edit)
        WKInterfaceDevice.current().play(.click)
    }
}

/// A screen about one set closes once something else is at its place, so it
/// never changes or removes the wrong exercise.
struct ClosesWhenMoved: ViewModifier {
    @EnvironmentObject var store: WatchStore
    @Environment(\.dismiss) private var dismiss
    let position: SetPosition
    @State private var opened: String?

    private var here: String { WorkoutLogic.identity(position, in: store.exercises) }

    func body(content: Content) -> some View {
        content
            .onAppear {
                if opened == nil { opened = here } else if opened != here { dismiss() }
            }
            .onChange(of: here) { _, now in
                if opened != now { dismiss() }
            }
    }
}

/// One row of an options list.
struct OptionRow: View {
    /// Redraws on a colour change: with equal inputs it would keep the old one.
    let palette = HxTheme.palette
    let u: HxScale
    var symbol: String?
    let title: String
    var value = ""
    var chosen: Bool?

    var body: some View {
        HStack(spacing: u(12)) {
            if let symbol = symbol {
                Image(systemName: symbol).font(.system(size: u(24))).foregroundStyle(HxTheme.secondary)
                    .frame(width: u(30))
            }
            Text(title).font(u.title(26)).lineLimit(2).minimumScaleFactor(u.fit(26, 0.8))
            Spacer(minLength: 0)
            if !value.isEmpty {
                Text(value).font(u.text(23, bold: false)).foregroundStyle(HxTheme.secondary).lineLimit(1)
            }
            if chosen == true { Image(systemName: "checkmark").font(.system(size: u(24), weight: .bold)) }
        }
        .padding(.horizontal, u(20))
        .frame(maxWidth: .infinity, minHeight: u(76))
        .background(chosen == true ? HxTheme.deepBlue : HxTheme.tile,
                    in: RoundedRectangle(cornerRadius: u(34), style: .continuous))
        .contentShape(Rectangle())
    }
}

/// A scrolling list of rows under the system's title.
struct OptionList<Content: View>: View {
    let title: String
    @ViewBuilder let content: (HxScale) -> Content
    var body: some View {
        let u = HxScale(size: WKInterfaceDevice.current().screenBounds.size)
        ScrollView {
            LazyVStack(spacing: u(8)) { content(u) }.padding(.horizontal, u(12))
        }
        .navigationTitle(title)
    }
}

struct OptionsScreen: View, SetOptions {
    @EnvironmentObject var store: WatchStore
    let position: SetPosition
    @State private var swapping = false
    @State private var removing = false

    /// On only while the phone records RPE and the watch switch is on.
    private var rpeShown: Bool {
        store.layout.switches.rpe && WorkoutLogic.rpeEnabled(payload: store.payload, workouts: store.workouts)
    }

    var body: some View {
        OptionList(title: "Options") { u in
            NavigationLink { StylePicker(position: position) } label: {
                OptionRow(u: u, symbol: "list.bullet", title: "Set style", value: SetStyle.of(row).title)
            }
            NavigationLink { ToolsPicker(position: position) } label: {
                OptionRow(u: u, symbol: "dumbbell.fill", title: "Tools", value: WorkoutLogic.toolsLabel(tools))
            }
            Button {
                store.appendSet(position.exercise)
                WKInterfaceDevice.current().play(.click)
            } label: { OptionRow(u: u, symbol: "plus", title: "Add a set", value: "now \(sets.count)") }
            Button { swapping = true } label: {
                OptionRow(u: u, symbol: "arrow.left.arrow.right", title: "Swap exercise")
            }
            Button {
                store.setRest(exercise: position.exercise,
                              seconds: WorkoutLogic.nextRest(WorkoutLogic.restSeconds(exercise)))
                WKInterfaceDevice.current().play(.click)
            } label: {
                let seconds = WorkoutLogic.restSeconds(exercise)
                OptionRow(u: u, symbol: "timer", title: "Rest time",
                          value: seconds == 0 ? "Off" : WorkoutLogic.value(Double(seconds), of: .duration))
            }
            NavigationLink { NotePicker(position: position) } label: {
                OptionRow(u: u, symbol: "pencil", title: "Note", value: store.note(noteLabel) ?? "")
            }
            if rpeShown {
                NavigationLink { RPEScreen(position: position) } label: {
                    let rpe = WatchProtocol.number(row["rpe"])
                    OptionRow(u: u, symbol: "flame.fill", title: "RPE", value: rpe > 0 ? WorkoutLogic.number(rpe) : "")
                }
            }
            NavigationLink {
                MoreDetailsView(exerciseIndex: position.exercise, setIndex: position.set, initial: row,
                                template: WatchProtocol.json(exercise["template"]))
            } label: { OptionRow(u: u, symbol: "ellipsis", title: "More details") }
            Button { removing = true } label: {
                OptionRow(u: u, symbol: "trash", title: "Remove exercise").foregroundStyle(HxTheme.red)
            }
        }
        .buttonStyle(.plain)
        .navigationDestination(isPresented: $swapping) {
            ExercisePicker(replacing: position.exercise) { swapping = false }
        }
        .confirmationDialog("Remove exercise?", isPresented: $removing) {
            Button("Remove", role: .destructive) {
                store.removeExercise(position.exercise)
            }
        }
        .modifier(ClosesWhenMoved(position: position))
    }
}

struct StylePicker: View, SetOptions {
    @EnvironmentObject var store: WatchStore
    @Environment(\.dismiss) private var dismiss
    let position: SetPosition
    var body: some View {
        OptionList(title: "Set style") { u in
            ForEach(SetStyle.all, id: \.id) { style in
                Button {
                    change { $0 = style.apply($0) }
                    dismiss()
                } label: { OptionRow(u: u, title: style.title, chosen: SetStyle.of(row) == style) }
            }
        }
        .buttonStyle(.plain)
        .modifier(ClosesWhenMoved(position: position))
    }
}

struct ToolsPicker: View, SetOptions {
    @EnvironmentObject var store: WatchStore
    let position: SetPosition
    var body: some View {
        let u = HxScale(size: WKInterfaceDevice.current().screenBounds.size)
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: u(9)), GridItem(.flexible())], spacing: u(9)) {
                ForEach(WorkoutLogic.tools, id: \.id) { tool in
                    let on = tools.contains(tool.id)
                    Button {
                        change { $0["tools"] = on ? tools.filter { $0 != tool.id } : tools + [tool.id] }
                    } label: {
                        VStack(alignment: .leading) {
                            HStack {
                                Spacer()
                                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: u(30)))
                                    .foregroundStyle(on ? .white : HxTheme.classic(0x7C8DA8, or: HxTheme.muted))
                            }
                            Spacer(minLength: 0)
                            Text(tool.title).font(u.title(24)).lineLimit(2).multilineTextAlignment(.leading)
                        }
                        .padding(u(14))
                        .frame(maxWidth: .infinity, minHeight: u(104), alignment: .leading)
                        .background(on ? HxTheme.deepBlue : HxTheme.tile,
                                    in: RoundedRectangle(cornerRadius: u(30), style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.horizontal, u(12))
        }
        .navigationTitle("Tools")
        .modifier(ClosesWhenMoved(position: position))
    }
}

struct NotePicker: View, SetOptions {
    @EnvironmentObject var store: WatchStore
    @Environment(\.dismiss) private var dismiss
    let position: SetPosition
    var body: some View {
        OptionList(title: "Note") { u in
            ForEach(["Felt easy", "Felt heavy", "Something hurt", "Machine was taken"], id: \.self) { text in
                let chosen = store.note(noteLabel) == text
                Button {
                    store.setNote(noteLabel, chosen ? nil : text)
                    WKInterfaceDevice.current().play(.click)
                    dismiss()
                } label: { OptionRow(u: u, title: text, chosen: chosen) }
            }
        }
        .buttonStyle(.plain)
        .modifier(ClosesWhenMoved(position: position))
    }
}

struct RPEScreen: View, SetOptions {
    @EnvironmentObject var store: WatchStore
    @Environment(\.dismiss) private var dismiss
    let position: SetPosition
    @State private var crown = 16.0

    private var rpe: Double {
        let stored = WatchProtocol.number(row["rpe"])
        return stored > 0 ? WorkoutLogic.roundRPE(stored) : 8
    }
    /// The crown keeps its own position, so it has to follow every other way of picking.
    private func pick(_ value: Double) {
        let rounded = WorkoutLogic.roundRPE(value)
        change { $0["rpe"] = rounded }
        if crown.rounded() != rounded * 2 { crown = rounded * 2 }
    }

    var body: some View {
        let colours: [UInt32] = [0x30D158, 0x7AD33C, 0xB9D51F, 0xFFD60A, 0xFFBB0A, 0xFF9F0A, 0xFF8220, 0xFF642D, 0xFF453A]
        HxCanvas { u in
            ForEach(0..<9, id: \.self) { index in
                Circle().trim(from: 0.5 + Double(index) / 18 + 0.005, to: 0.5 + Double(index + 1) / 18 - 0.005)
                    .stroke(6 + Double(index) * 0.5 <= rpe ? HxTheme.hex(colours[index]) : HxTheme.button,
                            lineWidth: u(26))
                    .at(u, 62, 96, 244, 244)
            }
            Text(WorkoutLogic.number(rpe)).font(u.title(84)).monospacedDigit().at(u, 84, 140, 200, 90)
            step(u, "minus", "Easier") { pick(rpe - 0.5) }.at(u, 14, 246, 78, 78)
            Text(WorkoutLogic.repsLeft(rpe)).font(u.text(25)).multilineTextAlignment(.center)
                .lineLimit(2).minimumScaleFactor(u.fit(25, 0.7)).at(u, 96, 254, 176, 62)
            step(u, "plus", "Harder") { pick(rpe + 0.5) }.at(u, 276, 246, 78, 78)
            Button {
                pick(rpe)
                dismiss()
            } label: {
                Text("Done").font(u.title(32)).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .foregroundStyle(HxTheme.ink)
                    .background(HxTheme.action, in: Capsule())
            }
            .buttonStyle(.plain)
            .at(u, 14, 354, 340, 78)
        }
        .navigationTitle("RPE")
        .modifier(ClosesWhenMoved(position: position))
        .focusable()
        .digitalCrownRotation($crown, from: 12, through: 20, by: 1, sensitivity: .low,
                              isContinuous: false, isHapticFeedbackEnabled: true)
        .onAppear { crown = rpe * 2 }
        .onChange(of: crown) { _, value in
            if value.rounded() != rpe * 2 { pick(value.rounded() / 2) }
        }
    }

    private func step(_ u: HxScale, _ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: u(28), weight: .bold))
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(HxTheme.button, in: Circle())
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }
}
