// Checks for where things sit on the watch, so nothing is cut or covered.
import Foundation

func layoutChecks() {
    typealias L = WorkoutLogic

    // The overview's columns are whole: what is shown fills the room exactly.
    for count in 1...14 {
        let fit = L.columnFit(count: count, width: 296, minimum: 40, gap: 6)
        expect(fit.shown == min(count, 6), "\(count) exercises, \(fit.shown) shown")
        let columns: Double = Double(fit.shown) * fit.width
        let gaps: Double = Double(fit.shown - 1) * 6
        expect(abs(columns + gaps - 296) < 0.001, "\(count) fill the row")
        expect(fit.width >= 40, "a column can still be tapped")
    }
    expect(L.columnFit(count: 0, width: 296, minimum: 40, gap: 6).shown == 0)
    expect(L.columnFit(count: 9, width: 0, minimum: 40, gap: 6).width == 0, "before the row has a width")

    // The row opens on whole columns, with the chosen exercise among them.
    expect(L.firstColumn(count: 10, shown: 6, chosen: 0) == 0)
    expect(L.firstColumn(count: 10, shown: 6, chosen: 5) == 2)
    expect(L.firstColumn(count: 10, shown: 6, chosen: 9) == 4, "no empty room past the last one")
    expect(L.firstColumn(count: 4, shown: 4, chosen: 3) == 0)

    // The set screen's arrows stay clear of the system's back and options
    // buttons, measured on the 40, 44 and 49 mm watches in design units.
    let buttons: [(size: String, back: (x: Double, y: Double, r: Double), options: (x: Double, y: Double, r: Double))] = [
        ("40 mm", (55.1, 56.3, 34.1), (311, 56.3, 35.2)),
        ("44 mm", (54.5, 58.5, 34), (312.5, 58.5, 34)),
        ("49 mm", (59.7, 65.8, 32.3), (306.5, 65.8, 32.3)),
    ]
    for button in buttons {
        for (corner, x) in [(button.back, SetRow.leftX), (button.options, SetRow.rightX)] {
            let gap = hypot(corner.x - x, corner.y - SetRow.centre) - corner.r - SetRow.arrow / 2
            expect(gap >= 4, "\(button.size): the arrow at \(x) is \(gap) from the button")
        }
    }
    expect(SetRow.centre + SetRow.current / 2 <= SetRow.cardTop, "the row stays above the weight card")
}
