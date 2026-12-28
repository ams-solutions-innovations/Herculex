// A set that beat the best estimated 1RM.
import SwiftUI

struct RecordScreen: View {
    let record: LiftRecord
    let slug: String?
    /// What comes next: rest, the finish, or just the next set.
    let button: String
    let action: () -> Void

    private func kilos(_ value: Double) -> String { WorkoutLogic.number((value * 10).rounded() / 10) }

    var body: some View {
        HxCanvas { u in
            HxTheme.blue.at(u, 0, 0, 368, 448)
            ExerciseDisc(slug: slug, size: u(148)).at(u, 196, 72 + u.clockShift, 148, 148)
            VStack(alignment: .leading, spacing: -u(10)) {
                Text("New")
                Text("record")
            }
            .font(u.title(40)).lineLimit(1)
            .at(u, 24, 70 + u.clockShift, 170, 120, alignment: .topLeading)
            Text(kilos(record.kg)).font(u.title(84)).monospacedDigit().lineLimit(1).minimumScaleFactor(u.fit(84, 0.6))
                .at(u, 24, 178 + u.clockShift, 320, 108, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                Text("kg est. 1RM")
                Text("+\(kilos(record.gain)) kg")
            }
            .font(u.text(24)).lineLimit(1)
            .at(u, 24, 286 + u.clockShift, 320, 64, alignment: .topLeading)
            HxWideButton(u: u, title: button, fill: HxTheme.ink, ink: HxTheme.playGlyph, action: action)
                .at(u, 14, 356, 340, 78)
        }
        .foregroundStyle(HxTheme.ink)
        // Covers the whole board, under it the set screen.
        .accessibilityAddTraits(.isModal)
    }
}
