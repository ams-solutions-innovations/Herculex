// The finished workout in six tiles.
import SwiftUI

struct ResultScreen: View {
    let session: WatchJSON
    let done: () -> Void

    var body: some View {
        let body = WatchProtocol.payload(session)
        let result = WorkoutLogic.result(body)
        let id = session["entityId"] as? String ?? ""
        HxCanvas { u in
            HxTitle(u: u, text: WatchProtocol.json(body["template"])["name"] as? String ?? "Workout")
            VStack(spacing: u(8)) {
                HStack(spacing: u(8)) {
                    tile(u, "stopwatch", HxTheme.blue, "\(result.minutes)", "minutes")
                    tile(u, "list.bullet", HxTheme.repBlue, "\(result.setsDone)", HomeLogic.setsCaption(total: result.setsAll))
                }
                HStack(spacing: u(8)) {
                    tile(u, "dumbbell.fill", HxTheme.blue, result.kgLifted.formatted(), "kg lifted")
                    tile(u, "flame.fill", HxTheme.amber, result.kcalText, "kcal")
                }
                if let heart = result.heart {
                    HStack(spacing: u(8)) {
                        link(u, heart, id) { tile(u, "heart.fill", HxTheme.red, "\(heart.average)", "average", HxTheme.heartTile) }
                        link(u, heart, id) { tile(u, "heart.fill", HxTheme.red, "\(heart.highest)", "highest", HxTheme.heartTile) }
                    }
                }
            }
            .at(u, 14, 82 + u.clockShift, 340, 244, alignment: .top)
            HealthLine(u: u, id: id).at(u, 14, result.heart == nil ? 270 : 330 + u.clockShift, 340, 36)
            HxWideButton(u: u, title: "Done", fill: HxTheme.blue, ink: HxTheme.ink, action: done)
                .at(u, 48, 370, 272, 66)
        }
    }

    private func link(_ u: HxScale, _ heart: HeartSummary, _ id: String, @ViewBuilder _ label: () -> some View) -> some View {
        NavigationLink { HeartScreen(heart: heart, id: id) } label: { label() }.buttonStyle(.plain)
    }

    private func tile(_ u: HxScale, _ symbol: String, _ tint: Color, _ value: String, _ label: String,
                      _ fill: Color = HxTheme.tile) -> some View {
        HStack(spacing: u(10)) {
            Image(systemName: symbol).font(.system(size: u(26), weight: .semibold)).foregroundStyle(tint)
                .frame(width: u(30))
            VStack(alignment: .leading, spacing: 0) {
                Text(value).font(u.title(31)).monospacedDigit().lineLimit(1).minimumScaleFactor(u.fit(31, 0.7))
                Text(label).font(u.text(22, bold: false)).foregroundStyle(HxTheme.secondary)
                    .lineLimit(1).minimumScaleFactor(u.fit(22, 0.8))
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, u(14)).padding(.trailing, u(8))
        .frame(width: u(166), height: u(76))
        .background(fill, in: RoundedRectangle(cornerRadius: u(28), style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// What Apple Health has done with the workout, in its own words.
struct HealthLine: View {
    let u: HxScale
    let id: String
    @ObservedObject private var health = WorkoutHealth.shared
    var body: some View {
        let disk = WatchTransport.shared.disk
        let line = WorkoutLogic.healthLine(
            id: id, saved: WatchProtocol.json(disk.read("healthSaved")),
            pending: WatchProtocol.json(disk.read("healthFinishes")),
            statusId: health.statusId, status: health.availability)
        HStack(spacing: u(7)) {
            if line == "Saved in Apple Health" {
                Image(systemName: "checkmark").font(.system(size: u(20), weight: .bold)).foregroundStyle(HxTheme.green)
            }
            Text(line ?? "").font(u.text(22)).foregroundStyle(HxTheme.secondary)
                .lineLimit(2).minimumScaleFactor(u.fit(22, 0.7)).multilineTextAlignment(.center)
        }
    }
}
