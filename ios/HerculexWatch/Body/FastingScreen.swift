// The running fast as a ring, or the goal for the next one.
import SwiftUI
import WatchKit

struct FastingScreen: View {
    @EnvironmentObject var store: WatchStore
    @State private var hours = 16.0
    /// The fast the question is about, by its start.
    @State private var ending: Int64?
    /// The demo pictures open with the question up.
    var asking = false

    private static let stages: [WatchJSON] = {
        guard let url = Bundle.main.url(forResource: "fasting_stages", withExtension: "json"),
              let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else { return [] }
        return WatchProtocol.array(text)
    }()

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            switch BodyLogic.fast(store.fasting, stages: Self.stages, now: context.date) {
            case .running(let start, let target, let stage, let message):
                running(start: start, target: target, stage: stage, message: message, now: context.date)
            case .idle(let last, let next): idle(known: true, last: last, next: next)
            case nil: idle(known: false, last: nil, next: nil)
            }
        }
        // Kept up even if the phone ends the fast meanwhile: a dialog that left
        // on its own would put "Start fast" under the finger.
        .confirmationDialog("End this fast?",
                            isPresented: Binding(get: { ending != nil }, set: { if !$0 { ending = nil } }),
                            presenting: ending) { began in
            Button("End fast") { store.fast(.stop, startedAt: began) }
            Button("Discard", role: .destructive) { store.fast(.discard, startedAt: began) }
        }
        .onAppear { if asking { ending = began } }
    }

    private var began: Int64? {
        guard store.fasting["hasActiveFast"] as? Bool == true else { return nil }
        return Int64(WatchProtocol.number(store.fasting["startedAtEpochMs"]))
    }

    private func running(start: Date, target: Int, stage: String?, message: String?, now: Date) -> some View {
        let u = HxScale(size: WKInterfaceDevice.current().screenBounds.size)
        let elapsed = max(0, now.timeIntervalSince(start))
        return ScrollView {
            VStack(spacing: 0) {
                ZStack(alignment: .topLeading) {
                    HxTitle(u: u, text: "Fasting", x: 100)
                    HxRing(u: u, width: 18, fraction: target > 0 ? min(1, elapsed / Double(target)) : 0,
                           tint: HxTheme.fast, track: HxTheme.track(HxTheme.fast, classic: 0x14313D)) {
                        VStack(spacing: u(2)) {
                            Text(HomeLogic.hours(Int(elapsed))).font(u.title(68)).monospacedDigit().lineLimit(1)
                            Text("of \(target / 3600) hours").font(u.text(24, bold: false))
                                .foregroundStyle(HxTheme.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .at(u, 60, 82 + u.clockShift, 248, 248)
                    HxWideButton(u: u, title: "End fast", fill: HxTheme.track(HxTheme.fast, classic: 0x14313D), ink: HxTheme.fast, size: 30) { ending = began }
                        .at(u, 14, 352, 340, 76)
                }
                .frame(width: u(368), height: u(448), alignment: .topLeading)
                if let stage = stage {
                    VStack(spacing: u(4)) {
                        Text(stage).font(u.title(28))
                        if let message = message {
                            Text(message).font(u.text(22, bold: false)).foregroundStyle(HxTheme.secondary)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, u(20)).padding(.bottom, u(20))
                }
            }
        }
        .ignoresSafeArea()
        .hxSharpTop()
    }

    private func idle(known: Bool, last: Int?, next: Date?) -> some View {
        HxCanvas { u in
            HxTitle(u: u, text: "Fasting", x: 100)
            if known {
                HxRing(u: u, width: 18, fraction: 0, tint: HxTheme.fast, track: HxTheme.track(HxTheme.fast, classic: 0x14313D)) {
                    goal(u, last: BodyLogic.lastInRing(last: last, next: next))
                }
                .at(u, 68, 76 + u.clockShift, 232, 232)
                Text(note(last: last, next: next)).font(u.text(22, bold: false)).foregroundStyle(HxTheme.secondary)
                    .lineLimit(1).minimumScaleFactor(u.fit(22, 0.8))
                    .at(u, 14, 314, 340, 32)
            } else {
                PhoneNeeded(u: u).at(u, 76, 86, 216, 180)
                goal(u).scaleEffect(0.7).at(u, 68, 262, 232, 86)
            }
            step(u, "minus", "One hour less", by: -1).at(u, 6, 164, 58, 58)
            step(u, "plus", "One hour more", by: 1).at(u, 304, 164, 58, 58)
            HxWideButton(u: u, title: "Start fast", fill: HxTheme.fast, ink: HxTheme.hex(0x04141A), size: 30) {
                store.fast(.start, hours: Int(hours))
            }
            .at(u, 30, 352, 308, 76)
        }
        .focusable()
        .digitalCrownRotation($hours, from: 1, through: 72, by: 1, sensitivity: .low,
                              isContinuous: false, isHapticFeedbackEnabled: true)
    }

    private func goal(_ u: HxScale, last: String? = nil) -> some View {
        VStack(spacing: 0) {
            Text("\(Int(hours))").font(u.title(last == nil ? 92 : 76)).monospacedDigit().lineLimit(1)
            Text("hour goal").font(u.text(24, bold: false)).foregroundStyle(HxTheme.secondary).lineLimit(1)
            if let last = last {
                Text(last).font(u.text(22, bold: false)).foregroundStyle(HxTheme.muted).lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func step(_ u: HxScale, _ symbol: String, _ label: String, by delta: Double) -> some View {
        Button { hours = min(72, max(1, hours.rounded() + delta)) } label: {
            Image(systemName: symbol).font(.system(size: u(26), weight: .bold))
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(HxTheme.button, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func note(last: Int?, next: Date?) -> String {
        if let next = next { return "Next: " + next.formatted(.dateTime.weekday(.abbreviated).hour().minute()) }
        if let last = last { return "Last fast · \(last / 3600)h \(last / 60 % 60)m" }
        return ""
    }
}
