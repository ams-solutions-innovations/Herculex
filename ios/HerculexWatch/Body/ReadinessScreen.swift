// How ready the nervous system is, as the phone worked it out.
import SwiftUI
import WatchKit

struct ReadinessScreen: View {
    @EnvironmentObject var store: WatchStore
    let open: (String) -> Void

    var body: some View {
        let cns = WatchProtocol.json(store.cache["cns"])
        let value = HomeLogic.readiness(cns)
        HxCanvas { u in
            HxTitle(u: u, text: "Readiness", x: 90, width: 180)
            if let value = value {
                HxRing(u: u, width: 20, fraction: value.fraction, tint: HxTheme.purple, track: HxTheme.hex(0x33204A)) {
                    VStack(spacing: u(2)) {
                        Image(systemName: "bolt.fill").font(.system(size: u(36))).foregroundStyle(HxTheme.purple)
                        Text(value.text).font(u.title(84)).monospacedDigit().lineLimit(1)
                        Text(BodyLogic.readinessWord(cns["status"] as? String ?? "")).font(u.text(26)).lineLimit(1)
                    }
                }
                .accessibilityElement(children: .combine)
                .at(u, 62, 82 + u.clockShift, 244, 244)
            } else {
                PhoneNeeded(u: u).at(u, 30, 130, 308, 160)
            }
            HxWideButton(u: u, title: value == nil ? "Sync" : "See muscles", fill: HxTheme.hex(0x33204A), size: 30) {
                if value == nil { store.requestSync() } else { open("volume") }
            }
            .at(u, 30, 352, 308, 76)
        }
    }
}

/// Said instead of numbers until the phone has sent some.
struct PhoneNeeded: View {
    /// Redraws on a colour change: with equal inputs it would keep the old one.
    let palette = HxTheme.palette
    let u: HxScale

    var body: some View {
        VStack(spacing: u(14)) {
            Image(systemName: "iphone").font(.system(size: u(44))).foregroundStyle(HxTheme.secondary)
            Text("Open Herculex on your iPhone").font(u.title(28))
                .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(u.fit(28, 0.8))
        }
        .accessibilityElement(children: .combine)
    }
}
