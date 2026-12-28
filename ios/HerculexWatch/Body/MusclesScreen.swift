// This week's sets on the body, then muscle by muscle.
import SwiftUI
import WatchKit

/// The phone's body map as points (body_map.json, written by
/// test/watch_body_map_asset_test.dart).
struct BodyMap {
    struct Region { let muscle: String; let points: [CGPoint] }
    var width: CGFloat = 100
    var height: CGFloat = 220
    var silhouette: [[CGPoint]] = []
    var front: [Region] = []
    var back: [Region] = []

    static let shared = load()

    private static func load() -> BodyMap {
        var map = BodyMap()
        guard let url = Bundle.main.url(forResource: "body_map", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? WatchJSON else { return map }
        func points(_ value: Any?) -> [CGPoint] {
            (value as? [[NSNumber]] ?? []).compactMap {
                $0.count == 2 ? CGPoint(x: $0[0].doubleValue, y: $0[1].doubleValue) : nil
            }
        }
        func regions(_ value: Any?) -> [Region] {
            (value as? [WatchJSON] ?? []).map { Region(muscle: $0["muscle"] as? String ?? "", points: points($0["points"])) }
        }
        map.width = WatchProtocol.number(json["width"])
        map.height = WatchProtocol.number(json["height"])
        map.silhouette = (json["silhouette"] as? [Any] ?? []).map(points)
        map.front = regions(json["front"])
        map.back = regions(json["back"])
        return map
    }
}

struct BodyFigure: View {
    /// Redraws on a colour change: with equal inputs it would keep the old one.
    let palette = HxTheme.palette
    let regions: [BodyMap.Region]
    let week: BodyWeek

    var body: some View {
        let map = BodyMap.shared
        Canvas { context, size in
            let scale = min(size.width / map.width, size.height / map.height)
            func path(_ points: [CGPoint]) -> Path {
                var path = Path()
                path.addLines(points.map { CGPoint(x: $0.x * scale, y: $0.y * scale) })
                path.closeSubpath()
                return path
            }
            for part in map.silhouette { context.fill(path(part), with: .color(HxTheme.classic(0x1E2A3F, or: HxTheme.tile))) }
            for region in regions {
                let heat = BodyLogic.heat(week.load(region.muscle))
                context.fill(path(region.points), with: .color(Color(
                    red: Double(heat[0]) / 255, green: Double(heat[1]) / 255, blue: Double(heat[2]) / 255)))
            }
        }
        .aspectRatio(map.width / map.height, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

struct MusclesScreen: View {
    @EnvironmentObject var store: WatchStore

    var body: some View {
        let u = HxScale(size: WKInterfaceDevice.current().screenBounds.size)
        ScrollView {
            VStack(spacing: u(8)) {
                if let week = BodyLogic.week(store.macros) {
                    HStack(spacing: u(20)) {
                        BodyFigure(regions: BodyMap.shared.front, week: week)
                        BodyFigure(regions: BodyMap.shared.back, week: week)
                    }
                    .frame(height: u(290))
                    Text(week.line).font(u.text(22, bold: false)).foregroundStyle(HxTheme.secondary)
                        .multilineTextAlignment(.center)
                    rows(u, week).padding(.top, u(20))
                } else {
                    PhoneNeeded(u: u).padding(.top, u(40))
                    Button("Sync") { store.requestSync() }.padding(.top, u(20))
                }
            }
            .padding(.horizontal, u(14))
        }
        .navigationTitle("This week")
    }

    private func rows(_ u: HxScale, _ week: BodyWeek) -> some View {
        VStack(spacing: u(8)) {
            row(u, "All muscles", "\(week.sets) sets · \(WorkoutLogic.number(week.tonnage.rounded())) kg")
            ForEach(week.muscles, id: \.muscle) {
                row(u, $0.muscle, "\(WorkoutLogic.number($0.sets)) sets · \(WorkoutLogic.number($0.tonnage.rounded())) kg")
            }
        }
    }

    private func row(_ u: HxScale, _ name: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).font(u.title(26)).lineLimit(1)
            Text(detail).font(u.text(22, bold: false)).foregroundStyle(HxTheme.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, u(22)).padding(.vertical, u(12))
        .background(HxTheme.tile, in: RoundedRectangle(cornerRadius: u(30), style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
