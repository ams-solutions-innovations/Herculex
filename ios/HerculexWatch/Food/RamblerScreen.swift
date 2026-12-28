// Say what you ate. The meal follows the time of day and can be changed; the
// phone works out the food.
import SwiftUI
import WatchKit

struct RamblerScreen: View {
    @EnvironmentObject var store: WatchStore
    @State private var heard: String
    @State private var meal = ""
    @State private var picked: String?
    @State private var sent = false
    @State private var choosing = false

    init(heard: String = "") { _heard = State(initialValue: heard) }

    private static let halo = HxTheme.hex(0x3A2503)
    private static let ink = HxTheme.hex(0x1C1000)

    private var slots: [MealChoice] { FoodLogic.slots(store.quickadd) }

    var body: some View {
        HxCanvas { u in
            HxTitle(u: u, text: "Rambler", x: 90, width: 180)
            if sent {
                saved(u)
            } else if heard.isEmpty {
                waiting(u)
            } else {
                check(u)
            }
        }
        .confirmationDialog("Meal", isPresented: $choosing) {
            ForEach(slots, id: \.key) { slot in Button(slot.label) { meal = slot.key; picked = slot.key } }
        }
        .onAppear { if meal.isEmpty { meal = FoodLogic.meal(at: Date(), slots: slots.map(\.key)) } }
    }

    /// The watch's own dictation and keyboard.
    private func speak<Label: View>(@ViewBuilder label: () -> Label) -> some View {
        TextFieldLink(prompt: Text("Say what you ate"), label: label) { words in
            let words = words.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !words.isEmpty else { return }
            heard = words
            meal = FoodLogic.meal(kept: picked, at: Date(), slots: slots.map(\.key))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func waiting(_ u: HxScale) -> some View {
        speak {
            Image(systemName: "mic.fill").font(.system(size: u(80))).foregroundStyle(Self.ink)
                .frame(width: u(180), height: u(180)).background(HxTheme.amber, in: Circle())
                .background(Circle().fill(Self.halo).padding(-u(14)))
                .contentShape(Circle())
        }
        .accessibilityLabel("Start talking")
        .at(u, 94, 98 + u.clockShift, 180, 180)
        Text("Say what you ate").font(u.title(32)).lineLimit(1).minimumScaleFactor(u.fit(32, 0.8))
            .at(u, 24, 314, 320, 40)
        Text("It picks the meal by time").font(u.text(22, bold: false)).foregroundStyle(HxTheme.secondary)
            .lineLimit(1).minimumScaleFactor(u.fit(22, 0.8))
            .at(u, 24, 364, 320, 32)
    }

    @ViewBuilder private func check(_ u: HxScale) -> some View {
        Text("“\(heard)”").font(u.title(36)).lineLimit(5).minimumScaleFactor(u.fit(36, 0.6))
            .at(u, 26, 96 + u.clockShift, 316, 180, alignment: .topLeading)
        Button { choosing = true } label: {
            HStack(spacing: u(8)) {
                Text(slots.first { $0.key == meal }?.label ?? "Meal").font(u.text(24)).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: u(18), weight: .bold))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(HxTheme.button, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Changes the meal")
        .at(u, 74, 284, 220, 54)
        speak {
            Image(systemName: "mic.fill").font(.system(size: u(36))).foregroundStyle(HxTheme.amber)
                .frame(width: u(84), height: u(84)).background(Self.halo, in: Circle())
                .contentShape(Circle())
        }
        .accessibilityLabel("Say it again")
        .at(u, 14, 350, 84, 84)
        HxWideButton(u: u, title: "Log it", fill: HxTheme.amber, ink: Self.ink) {
            sent = store.command("ramblerCommand", values: ["text": heard, "mealKey": meal], quiet: true)
        }
        .at(u, 108, 350, 246, 84)
    }

    @ViewBuilder private func saved(_ u: HxScale) -> some View {
        Image(systemName: "checkmark").font(.system(size: u(56), weight: .bold)).foregroundStyle(HxTheme.hex(0x04140A))
            .frame(width: u(116), height: u(116)).background(HxTheme.green, in: Circle())
            .at(u, 126, 112 + u.clockShift, 116, 116)
        Text("Saved").font(u.title(44)).at(u, 24, 252, 320, 54)
        Text("Your iPhone works out the calories").font(u.text(24, bold: false)).foregroundStyle(HxTheme.secondary)
            .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(u.fit(24, 0.8))
            .at(u, 30, 312, 308, 80, alignment: .top)
    }
}
