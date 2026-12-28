// Adding and swapping: the synced catalogue, the same muscles first.
import SwiftUI
import UIKit
import WatchKit

struct ExercisePicker: View {
    @EnvironmentObject var store: WatchStore
    /// The exercise to swap, or nil to add one.
    let replacing: Int?
    /// Closes this and anything it opened.
    let done: () -> Void
    @State private var search = ""
    @State private var equipment: WatchJSON?

    private var offered: [WatchJSON] {
        let catalog = store.catalog
        let there = store.exercises.map { WatchProtocol.json($0["template"]) }
        // A swap is about one movement, an addition about the whole workout.
        let about = replacing.map { there.indices.contains($0) ? [there[$0]] : [] } ?? there
        let muscles = Set(about.compactMap { template in
            catalog.first { RoutineEdits.same($0, template) }?["muscle"] as? String
        })
        return WorkoutLogic.offer(catalog, muscles: muscles, without: there, search: search)
    }

    var body: some View {
        let workouts = store.workouts
        OptionList(title: replacing == nil ? "Add" : "Swap for") { u in
            TextFieldLink(prompt: Text("Exercise name")) {
                Label(search.isEmpty ? "Say its name" : search, systemImage: "mic.fill")
                    .font(u.title(27)).lineLimit(1).foregroundStyle(HxTheme.hex(0x1C1000))
                    .frame(maxWidth: .infinity, minHeight: u(72))
                    .background(HxTheme.amber, in: Capsule())
            } onSubmit: { search = $0 }
            if !search.isEmpty { Button("Show all") { search = "" }.font(u.text(23)) }
            if store.catalog.isEmpty {
                Text("Sync the exercise library from iPhone first.").font(u.text(24))
            }
            ForEach(Array(offered.enumerated()), id: \.offset) { _, item in
                Button { choose(item) } label: { row(u, item, in: workouts) }
            }
        }
        .buttonStyle(.plain)
        .navigationDestination(isPresented: Binding(get: { equipment != nil }, set: { if !$0 { equipment = nil } })) {
            if let item = equipment { EquipmentPicker(template: item) { add($0) } }
        }
    }

    private func row(_ u: HxScale, _ item: WatchJSON, in workouts: [WatchJSON]) -> some View {
        let past = WorkoutLogic.pastTemplate(item, in: workouts)
        let last = past.flatMap { WorkoutLogic.lastTime($0, fields: [.weight, .reps]) }
        return HStack(spacing: u(13)) {
            ExerciseDisc(slug: item["slug"] as? String, size: u(60))
            VStack(alignment: .leading, spacing: 0) {
                Text(item["name"] as? String ?? "Exercise").font(u.title(25))
                    .lineLimit(2).multilineTextAlignment(.leading)
                if let detail = last.map({ "\($0) last time" }) ?? item["muscle"] as? String {
                    Text(detail).font(u.text(22, bold: false)).foregroundStyle(HxTheme.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, u(12)).padding(.trailing, u(16))
        .frame(maxWidth: .infinity, minHeight: u(84))
        .background(HxTheme.tile, in: RoundedRectangle(cornerRadius: u(42), style: .continuous))
        .contentShape(Rectangle())
    }

    private func choose(_ item: WatchJSON) {
        if (item["equipmentOptions"] as? [String] ?? []).isEmpty { add(item) } else { equipment = item }
    }

    private func add(_ item: WatchJSON) {
        if let index = replacing { store.swapExercise(index, with: item) } else { store.addExercise(item) }
        WKInterfaceDevice.current().play(.success)
        done()
    }
}

private struct EquipmentPicker: View {
    let template: WatchJSON
    let add: (WatchJSON) -> Void
    var body: some View {
        OptionList(title: "Equipment") { u in
            Button { add(template) } label: { OptionRow(u: u, title: "Default") }
            ForEach(template["equipmentOptions"] as? [String] ?? [], id: \.self) { choice in
                Button {
                    var item = template
                    item["equipmentVariant"] = choice
                    add(item)
                } label: {
                    OptionRow(u: u, title: choice.replacingOccurrences(of: "_", with: " ").capitalized)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

/// The exercise's picture in a circle; a dumbbell when there is none.
struct ExerciseDisc: View {
    /// Redraws on a colour change: with equal inputs it would keep the old one.
    let palette = HxTheme.palette
    let slug: String?
    let size: CGFloat
    private var picture: UIImage? {
        guard let slug = slug?.lowercased(),
              let url = Bundle.main.url(forResource: slug, withExtension: "jpg", subdirectory: "ExerciseArtwork")
        else { return nil }
        return UIImage(contentsOfFile: url.path)
    }
    var body: some View {
        Group {
            if let picture = picture {
                Image(uiImage: picture).resizable().scaledToFill().background(Color.white)
            } else {
                Image(systemName: "dumbbell.fill").font(.system(size: size * 0.4))
                    .frame(width: size, height: size).background(HxTheme.button)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}
