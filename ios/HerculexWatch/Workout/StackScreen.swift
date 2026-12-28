// How much is done: one column per exercise, one block per set.
import SwiftUI
import WatchKit

struct StackScreen: View {
    @EnvironmentObject var store: WatchStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var health = WorkoutHealth.shared
    @State private var selected: Int?
    @State private var opened: SetPosition?
    @State private var adding = false
    @State private var discarding = false

    private var exercises: [WatchJSON] { store.exercises }
    private var chosen: Int {
        min(selected ?? WorkoutLogic.currentExercise(exercises), max(0, exercises.count - 1))
    }
    private func sets(_ index: Int) -> [WatchJSON] {
        exercises.indices.contains(index) ? exercises[index]["sets"] as? [WatchJSON] ?? [] : []
    }
    private var title: String {
        WatchProtocol.json(store.payload["template"])["name"] as? String ?? "Workout"
    }

    var body: some View {
        let u = HxScale(size: WKInterfaceDevice.current().screenBounds.size)
        ScrollView {
            if store.active == nil {
                VStack(spacing: u(16)) {
                    Text("Workout finished").font(u.title(28))
                    if let summary = store.summary {
                        NavigationLink("Summary") { ResultScreen(session: summary) { dismiss() } }
                    }
                }
            } else {
                VStack(spacing: u(8)) {
                    totals(u)
                    columns(u)
                    selection(u)
                    buttons(u)
                    extras(u).padding(.top, u(28))
                }
                .padding(.horizontal, u(12))
            }
        }
        // A long name is cut short; the system title would scroll it off both sides.
        .navigationTitle { Text(title).lineLimit(1).truncationMode(.tail) }
        .navigationDestination(item: $opened) { SetScreen(exercise: $0.exercise, set: $0.set) }
        .navigationDestination(isPresented: $adding) { ExercisePicker(replacing: nil) { adding = false } }
        .confirmationDialog("Discard this workout?", isPresented: $discarding) {
            Button("Discard", role: .destructive) { store.finish(discard: true) }
        }
    }

    private func totals(_ u: HxScale) -> some View {
        let all = exercises.indices.flatMap { sets($0) }
        let done = all.filter { $0["completed"] as? Bool == true }.count
        let started = Date(timeIntervalSince1970: WatchProtocol.number(store.payload["startedAtEpochMs"]) / 1000)
        return HStack(alignment: .center) {
            HStack(alignment: .firstTextBaseline, spacing: u(8)) {
                Text("\(done)").font(u.title(58)).monospacedDigit()
                Text(HomeLogic.setsCaption(total: all.count)).font(u.text(24)).foregroundStyle(HxTheme.secondary)
            }
            .lineLimit(1).minimumScaleFactor(u.fit(24, 0.8))
            Spacer(minLength: u(6))
            VStack(alignment: .trailing, spacing: 0) {
                Text(started, style: .timer).font(u.text(24)).monospacedDigit().multilineTextAlignment(.trailing)
                HeartLine(u: u)
            }
            .frame(width: u(120), alignment: .trailing)
        }
        .padding(.horizontal, u(10))
    }

    private func columns(_ u: HxScale) -> some View {
        HStack(spacing: u(6)) {
            if exercises.isEmpty {
                Spacer()
            } else {
                GeometryReader { room in row(u, width: room.size.width) }
            }
            Button { adding = true } label: {
                Image(systemName: "plus").font(.system(size: u(24), weight: .bold))
                    .frame(width: u(42), height: u(128))
                    .overlay {
                        RoundedRectangle(cornerRadius: u(15), style: .continuous)
                            .strokeBorder(HxTheme.classic(0x52617A, or: HxTheme.dim), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel("Add an exercise")
        }
        .frame(height: u(128))
    }

    /// Whole columns only. With more than fit, the row scrolls and stops on one.
    private func row(_ u: HxScale, width: CGFloat) -> some View {
        let fit = WorkoutLogic.columnFit(count: exercises.count, width: width, minimum: u(40), gap: u(6))
        let first = WorkoutLogic.firstColumn(count: exercises.count, shown: fit.shown, chosen: chosen)
        return ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: u(6)) {
                    ForEach(exercises.indices, id: \.self) { column(u, $0).frame(width: fit.width).id($0) }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
            .scrollDisabled(fit.shown == exercises.count)
            .onAppear { proxy.scrollTo(first, anchor: .leading) }
        }
    }

    private func column(_ u: HxScale, _ index: Int) -> some View {
        let list = sets(index)
        let next = index == WorkoutLogic.currentExercise(exercises) ? WorkoutLogic.firstOpenSet(list) : -1
        let gap: CGFloat = list.count > 8 ? 2 : 5
        let block = min(26, (114 - gap * CGFloat(max(0, list.count - 1))) / CGFloat(max(1, list.count)))
        let done = list.filter { $0["completed"] as? Bool == true }.count
        return Button { selected = index } label: {
            VStack(spacing: u(gap)) {
                Spacer(minLength: 0)
                // The first set is the bottom block, as a stack fills up.
                ForEach(Array(list.indices.reversed()), id: \.self) { set in
                    RoundedRectangle(cornerRadius: u(min(8, block / 2)), style: .continuous)
                        .fill(list[set]["completed"] as? Bool == true ? HxTheme.blue
                              : set == next ? .white : HxTheme.classic(0x4A5D7E, or: HxTheme.muted.opacity(0.55)))
                        .frame(height: u(max(3, block)))
                }
            }
            .padding(u(6))
            .frame(height: u(128))
            .background(index == chosen ? HxTheme.classic(0x26354F, or: HxTheme.button) : .clear,
                        in: RoundedRectangle(cornerRadius: u(15), style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name(index)), \(done) of \(list.count) sets")
    }

    private func name(_ index: Int) -> String {
        guard exercises.indices.contains(index) else { return "Add an exercise" }
        return WorkoutLogic.shortName(WatchProtocol.json(exercises[index]["template"])["name"] as? String ?? "Exercise")
    }

    private func selection(_ u: HxScale) -> some View {
        let list = sets(chosen)
        return HStack(alignment: .firstTextBaseline) {
            Text(name(chosen)).font(u.title(27)).lineLimit(1).minimumScaleFactor(u.fit(27, 0.8))
            Spacer(minLength: u(6))
            if !list.isEmpty {
                Text("\(list.filter { $0["completed"] as? Bool == true }.count) of \(list.count)")
                    .font(u.text(24)).foregroundStyle(HxTheme.secondary)
            }
        }
        .padding(.horizontal, u(10))
    }

    private func buttons(_ u: HxScale) -> some View {
        HStack(spacing: u(10)) {
            wide(u, "Finish", HxTheme.button) { store.askToFinish() }
            if !exercises.isEmpty {
                wide(u, chosen == WorkoutLogic.currentExercise(exercises) ? "Continue" : "Go to it", HxTheme.deepBlue) {
                    opened = SetPosition(exercise: chosen, set: WorkoutLogic.firstOpenSet(sets(chosen)))
                }
            }
        }
    }

    private func wide(_ u: HxScale, _ title: String, _ colour: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(u.title(28)).lineLimit(1).minimumScaleFactor(u.fit(28, 0.8))
                .frame(maxWidth: .infinity).frame(height: u(74))
                .background(colour, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    /// Everything else the watch does during a workout, one scroll down.
    @ViewBuilder private func extras(_ u: HxScale) -> some View {
        NavigationLink("Rest timer") { WatchRestView() }
        NavigationLink("Music") { NowPlayingView().ignoresSafeArea() }
        Button("Finish & save as routine") { store.askToFinish(saveTemplate: true) }
        Button("Discard workout", role: .destructive) { discarding = true }
    }
}
