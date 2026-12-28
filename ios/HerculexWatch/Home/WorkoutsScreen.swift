// The routines, and the one about to be started.
import SwiftUI
import UserNotifications
import WatchKit

struct WorkoutsScreen: View {
    @EnvironmentObject var store: WatchStore
    @State private var folder = "All"
    let open: (String) -> Void

    private var folders: [String] {
        Array(Set(store.workouts.compactMap { $0["folderName"] as? String })).sorted()
    }

    var body: some View {
        let u = HxScale(size: WKInterfaceDevice.current().screenBounds.size)
        ScrollView {
            VStack(spacing: u(10)) {
                if store.active != nil {
                    wide(u, "Resume workout", "play.fill", HxTheme.green, ink: .black) { open("active") }
                }
                if !folders.isEmpty { chips(u) }
                ForEach(Array(store.workouts.filter { folder == "All" || $0["folderName"] as? String == folder }.enumerated()),
                        id: \.offset) { _, routine in
                    row(u, routine)
                }
                if store.cache["workouts"] == nil {
                    note(u, "Open Herculex on your iPhone")
                } else if store.workouts.isEmpty {
                    note(u, "No routines yet. Make one on your iPhone.")
                }
                wide(u, "Free workout", "plus", HxTheme.classic(0x1C4A7E, or: HxTheme.deepBlue)) { open("start:") }
            }
            .padding(.horizontal, u(12))
        }
        .navigationTitle("Workouts")
    }

    private func note(_ u: HxScale, _ text: String) -> some View {
        Text(text).font(u.text(24, bold: false)).foregroundStyle(HxTheme.secondary)
            .multilineTextAlignment(.center).padding(.vertical, u(16))
    }

    private func chips(_ u: HxScale) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: u(8)) {
                ForEach(["All"] + folders, id: \.self) { name in
                    Button { folder = name } label: {
                        Text(name).font(u.text(22)).lineLimit(1)
                            .padding(.horizontal, u(20)).frame(minHeight: u(52))
                            .background(folder == name ? HxTheme.deepBlue : HxTheme.tile, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(folder == name ? .isSelected : [])
                }
            }
        }
    }

    private func row(_ u: HxScale, _ routine: WatchJSON) -> some View {
        let today = store.isToday(routine), counts = HomeLogic.setCounts(routine)
        let sets = counts.reduce(0, +)
        let sub = [today ? "Today" : routine["folderName"] as? String, "\(sets) sets"].compactMap { $0 }.joined(separator: " · ")
        let shape = RoundedRectangle(cornerRadius: u(36), style: .continuous)
        return Button { open("start:" + (routine["id"] as? String ?? "")) } label: {
            HStack(spacing: u(12)) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(HxWatch.name(routine)).font(u.title(today ? 34 : 28)).lineLimit(2).minimumScaleFactor(u.fit(today ? 34 : 28, 0.8))
                        .multilineTextAlignment(.leading)
                    Text(sub).font(u.text(22, bold: false)).foregroundStyle(today ? Color.white : HxTheme.secondary)
                        .lineLimit(1).minimumScaleFactor(u.fit(22, 0.8))
                }
                Spacer(minLength: 0)
                StackIcon(u: u, counts: counts, height: today ? 84 : 58,
                          fill: today ? .white : HxTheme.classic(0x52688C, or: HxTheme.muted.opacity(0.55)))
            }
            .padding(.horizontal, u(22))
            .frame(maxWidth: .infinity, minHeight: u(today ? 128 : 96))
            .background(today ? HxTheme.deepBlue : HxTheme.tile, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func wide(_ u: HxScale, _ title: String, _ symbol: String, _ fill: Color, ink: Color = .white,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: u(12)) {
                Image(systemName: symbol).font(.system(size: u(26), weight: .bold))
                Text(title).font(u.title(28)).lineLimit(1).minimumScaleFactor(u.fit(28, 0.8))
            }
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity, minHeight: u(88))
            .background(fill, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// A routine as a small stack: one column per exercise, one block per set.
struct StackIcon: View {
    let u: HxScale
    let counts: [Int]
    let height: CGFloat
    let fill: Color

    var body: some View {
        let shown = Array(counts.prefix(7))
        let most = CGFloat(max(5, shown.max() ?? 5))
        let block = (height - 3 * (most - 1)) / most
        HStack(alignment: .bottom, spacing: u(5)) {
            ForEach(Array(shown.enumerated()), id: \.offset) { _, count in
                VStack(spacing: u(3)) {
                    ForEach(0..<max(0, count), id: \.self) { _ in
                        RoundedRectangle(cornerRadius: u(min(block / 3, 5))).fill(fill)
                            .frame(width: u(shown.count > 5 ? 11 : 14), height: u(block))
                    }
                }
            }
        }
        .frame(height: u(height), alignment: .bottom)
        .accessibilityHidden(true)
    }
}

struct StartScreen: View {
    @EnvironmentObject var store: WatchStore
    /// Empty for a free workout.
    let id: String
    let begin: () -> Void
    /// The routine as the screen was opened: a sync may take it off the watch
    /// while it is on show, and Start must not turn into a free workout.
    @State private var opened: WatchJSON?
    @Environment(\.dismiss) private var dismiss

    private var synced: WatchJSON? { store.workouts.first { $0["id"] as? String == id } }
    private var routine: WatchJSON? { synced ?? opened }

    var body: some View {
        let u = HxScale(size: WKInterfaceDevice.current().screenBounds.size)
        let exercises = routine?["exercises"] as? [WatchJSON] ?? []
        let sets = routine.map { HomeLogic.setCounts($0).reduce(0, +) } ?? 0
        ScrollView {
            VStack(spacing: 0) {
                board(u, exercises: exercises, sets: sets)
                VStack(spacing: u(8)) {
                    ForEach(Array(exercises.enumerated()), id: \.offset) { _, exercise in
                        row(u, exercise)
                    }
                }
                .padding(.horizontal, u(12)).padding(.vertical, u(12))
            }
        }
        .ignoresSafeArea()
        .hxSharpTop()
        .onAppear {
            if let synced = synced { opened = synced }
            // Opened for a routine that had already gone.
            if !id.isEmpty && routine == nil { dismiss() }
        }
    }

    private func board(_ u: HxScale, exercises: [WatchJSON], sets: Int) -> some View {
        ZStack(alignment: .topLeading) {
            RadialGradient(colors: [HxTheme.classic(0x1C4A7E, or: HxTheme.deepBlue),
                                    HxTheme.classic(0x0D1B2A, or: HxTheme.tile), .black],
                           center: UnitPoint(x: 0.66, y: 0.4), startRadius: 0, endRadius: u(250))
                .at(u, 0, 0, 368, 360)
            FigureArt(slug: exercises.first?["slug"] as? String).at(u, 134, 68, 206, 206)
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.34))
                .at(u, 0, 190, 368, 258)
            VStack(alignment: .leading, spacing: u(4)) {
                Text(routine.map(HxWatch.name) ?? "Free workout").font(u.title(54))
                    .lineLimit(1).minimumScaleFactor(u.fit(54, 0.5))
                Text(routine == nil ? "Add exercises as you go"
                     : "\(exercises.count) " + (exercises.count == 1 ? "exercise" : "exercises") + " · \(sets) sets")
                    .font(u.text(24, bold: false)).foregroundStyle(HxTheme.secondary)
                    .lineLimit(1).minimumScaleFactor(u.fit(24, 0.8))
            }
            .at(u, 24, 244, 320, 96, alignment: .bottomLeading)
            Button(action: start) {
                HStack(spacing: u(10)) {
                    Image(systemName: "play.fill").font(.system(size: u(26)))
                    Text(store.active == nil ? "Start" : "Open workout").font(u.title(32))
                }
                .lineLimit(1).minimumScaleFactor(u.fit(32, 0.7))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .foregroundStyle(HxTheme.ink)
                .background(HxTheme.blue, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .at(u, 14, 350, 340, 84)
        }
        .frame(width: u(368), height: u(448), alignment: .topLeading)
    }

    private func row(_ u: HxScale, _ exercise: WatchJSON) -> some View {
        HStack(spacing: u(13)) {
            ExerciseDisc(slug: exercise["slug"] as? String, size: u(60))
            VStack(alignment: .leading, spacing: 0) {
                Text(HxWatch.name(exercise)).font(u.title(25)).lineLimit(1)
                Text("\(HomeLogic.plannedSets(exercise)) sets").font(u.text(22, bold: false))
                    .foregroundStyle(HxTheme.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, u(12)).padding(.trailing, u(16))
        .frame(maxWidth: .infinity, minHeight: u(84))
        .background(HxTheme.tile, in: Capsule())
    }

    private func start() {
        if store.active == nil {
            store.start(routine)
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
        if store.active != nil { begin() }
    }
}
