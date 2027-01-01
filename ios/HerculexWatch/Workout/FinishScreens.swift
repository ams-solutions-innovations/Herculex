// The questions at the end of a workout, then its result.
import SwiftUI

struct FinishFlow: View {
    @EnvironmentObject var store: WatchStore
    let keepTraining: () -> Void
    let done: () -> Void
    @State private var setsConfirmed = false
    @State private var result: WatchJSON?

    var body: some View {
        NavigationStack {
            if let result = result {
                ResultScreen(session: result, done: done)
            } else if store.active == nil {
                // Finished or discarded somewhere else while asking.
                Color.black.onAppear(perform: done)
            } else {
                switch WorkoutLogic.nextStep(store.changes, routineId: store.routineId, setsConfirmed: setsConfirmed,
                                             askKeep: store.layout.switches.askKeep,
                                             unasked: store.finishUnasked) {
                case .askSets:
                    AskSetsScreen(keepTraining: keepTraining) { setsConfirmed = true }
                case .confirm:
                    ConfirmFinishScreen(keepTraining: keepTraining) { setsConfirmed = true }
                case .askKeep:
                    AskKeepScreen { finish(keep: $0) }
                case .result:
                    Color.black.onAppear { finish(keep: false) }
                }
            }
        }
    }

    private func finish(keep: Bool) {
        store.finish(discard: false, keepInRoutine: keep, saveTemplate: store.finishSavesTemplate)
        // Still running means it could not be saved; the store says why.
        if store.active == nil { result = store.summary } else { keepTraining() }
    }
}

/// Only when sets are left.
struct AskSetsScreen: View {
    @EnvironmentObject var store: WatchStore
    let keepTraining: () -> Void
    let finish: () -> Void
    @State private var sure = false

    var body: some View {
        let left = store.changes.setsLeft
        HxCanvas { u in
            VStack(alignment: .leading, spacing: u(6)) {
                Text("\(left)").font(u.title(92)).monospacedDigit().lineLimit(1)
                Text(left == 1 ? "set not done" : "sets not done").font(u.text(26)).lineLimit(1)
            }
            .at(u, 24, 92 + u.clockShift, 190, 132, alignment: .leading)
            columns(u).at(u, 204, 96 + u.clockShift, 140, 118, alignment: .bottomTrailing)
            HxWideButton(u: u, title: "Keep training", fill: HxTheme.blue, ink: HxTheme.ink, action: keepTraining)
                .at(u, 14, 246, 340, 76)
            HxWideButton(u: u, title: sure ? "Sure?" : "Discard", fill: HxTheme.heartTile,
                         ink: HxTheme.hex(0xFF8A80), size: 27) {
                if sure { store.finish(discard: true) } else { sure = true }
            }
            .at(u, 14, 331, 165, 76)
            HxWideButton(u: u, title: "Finish", fill: HxTheme.button, size: 27, action: finish)
                .at(u, 189, 331, 165, 76)
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: keepTraining) { Image(systemName: "chevron.left").foregroundStyle(.white) }
                    .tint(HxTheme.button)
                    .accessibilityLabel("Back")
            }
        }
    }

    /// One column per exercise; what is done sits at the bottom.
    private func columns(_ u: HxScale) -> some View {
        let exercises = store.exercises
        let window = WorkoutLogic.blockWindow(count: exercises.count,
                                              current: WorkoutLogic.currentExercise(exercises, rotating: store.training.supersetScroll), max: 6)
        return HStack(alignment: .bottom, spacing: u(5)) {
            ForEach(Array(window), id: \.self) { index in
                let sets = exercises[index]["sets"] as? [WatchJSON] ?? []
                let done = sets.filter { $0["completed"] as? Bool == true }.count
                let height = min(20, (118 - 4 * CGFloat(max(0, sets.count - 1))) / CGFloat(max(1, sets.count)))
                VStack(spacing: u(4)) {
                    ForEach(Array(sets.indices.reversed()), id: \.self) { block in
                        RoundedRectangle(cornerRadius: u(min(5, height / 2)), style: .continuous)
                            .fill(block < done ? HxTheme.classic(0x33456A, or: HxTheme.dim) : HxTheme.amber)
                            .frame(width: u(18), height: u(max(3, height)))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// After the last set: a slip on "Log set" must not end the workout.
struct ConfirmFinishScreen: View {
    let keepTraining: () -> Void
    let finish: () -> Void

    var body: some View {
        HxCanvas { u in
            VStack(alignment: .leading, spacing: u(6)) {
                Text("All sets done").font(u.title(44)).lineLimit(1).minimumScaleFactor(u.fit(44, 0.7))
                Text("End the workout?").font(u.text(26)).lineLimit(1)
            }
            .at(u, 24, 104 + u.clockShift, 320, 110, alignment: .leading)
            HxWideButton(u: u, title: "Finish workout", fill: HxTheme.blue, ink: HxTheme.ink, action: finish)
                .at(u, 14, 246, 340, 76)
            HxWideButton(u: u, title: "Not yet", fill: HxTheme.button, action: keepTraining)
                .at(u, 14, 331, 340, 76)
        }
    }
}

/// Only when exercises or sets were added or swapped. Never saved silently.
struct AskKeepScreen: View {
    @EnvironmentObject var store: WatchStore
    let answer: (Bool) -> Void

    private var routine: String {
        WatchProtocol.json(store.payload["template"])["name"] as? String ?? "routine"
    }

    var body: some View {
        let rows = WorkoutLogic.changeRows(store.changes)
        HxCanvas { u in
            HxTitle(u: u, text: routine)
            Text("Keep in \(routine)?").font(u.title(35)).lineLimit(1).minimumScaleFactor(u.fit(35, 0.6))
                .at(u, 28, 84 + u.clockShift, 316, 40, alignment: .leading)
            VStack(spacing: u(8)) {
                ForEach(Array(rows.prefix(rows.count > 2 ? 1 : 2).enumerated()), id: \.offset) { _, row in
                    chip(u, row.badge, WorkoutLogic.shortName(row.name))
                }
                if rows.count > 2 { chip(u, "+\(rows.count - 1)", "more changes") }
            }
            .at(u, 14, 132 + u.clockShift / 2, 340, 124)
            HxWideButton(u: u, title: "Keep in routine", fill: HxTheme.blue, ink: HxTheme.ink) { answer(true) }
                .at(u, 14, 266, 340, 78)
            HxWideButton(u: u, title: "Just today", fill: HxTheme.button) { answer(false) }
                .at(u, 14, 353, 340, 78)
        }
    }

    private func chip(_ u: HxScale, _ badge: String, _ name: String) -> some View {
        HStack(spacing: u(12)) {
            Text(badge).font(u.title(23)).foregroundStyle(HxTheme.green).lineLimit(1).fixedSize()
                .padding(.horizontal, u(13)).frame(height: u(36))
                .background(HxTheme.hex(0x173A28), in: Capsule())
            Text(name).font(u.title(25)).lineLimit(1).minimumScaleFactor(u.fit(25, 0.8))
            Spacer(minLength: 0)
        }
        .padding(.leading, u(12)).padding(.trailing, u(20))
        .frame(height: u(56))
        .background(HxTheme.tile, in: Capsule())
    }
}
