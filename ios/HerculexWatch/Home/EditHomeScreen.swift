// Home, arranged on the watch: pick a tile, then move or hide it. The colours
// are a list of their own.
import SwiftUI
import WatchKit

struct EditHomeScreen: View {
    @EnvironmentObject var store: WatchStore
    @State var selected: String
    let open: (String) -> Void

    var body: some View {
        let u = HxScale(size: WKInterfaceDevice.current().screenBounds.size)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: u(8)) {
                    ForEach(store.layout.knownTiles, id: \.id) { row(u, $0) }
                    colours(u)
                }
                .padding(.horizontal, u(14))
            }
            .safeAreaInset(edge: .bottom, spacing: u(8)) { controls(u) }
            .onAppear { proxy.scrollTo(selected, anchor: .center) }
            .onChange(of: store.layout) { _, _ in proxy.scrollTo(selected) }
        }
        .navigationTitle("Edit Home")
    }

    @ViewBuilder private func row(_ u: HxScale, _ tile: WatchLayout.Tile) -> some View {
        if let kind = HomeTile(rawValue: tile.id) {
            let style = HomeTileStyle.of(kind)
            let picked = tile.id == selected
            let note = !tile.shown ? "Hidden" : store.layout.noRoom(tile.id) ? "No room" : ""
            let shape = RoundedRectangle(cornerRadius: u(28), style: .continuous)
            Button { selected = tile.id } label: {
                HStack(spacing: u(14)) {
                    Image(systemName: style.symbol).font(.system(size: u(26)))
                        .foregroundStyle(picked ? Color.white : style.tint)
                        .frame(width: u(34))
                        .opacity(tile.shown ? 1 : 0.45)
                    Text(style.name).font(u.title(26)).lineLimit(1).opacity(tile.shown ? 1 : 0.45)
                    Spacer(minLength: 0)
                    Text(note).font(u.text(22, bold: false)).lineLimit(1)
                        .foregroundStyle(picked ? Color.white : HxTheme.secondary)
                }
                .padding(.horizontal, u(20))
                .frame(maxWidth: .infinity, minHeight: u(60))
                .background(picked ? HxTheme.deepBlue : HxTheme.tile, in: shape)
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
        }
    }

    private func colours(_ u: HxScale) -> some View {
        let shape = RoundedRectangle(cornerRadius: u(28), style: .continuous)
        let chosen = store.layout.colours == WatchLayout.phoneColours ? "Like phone"
            : store.colourChoices.first { $0.id == store.layout.colours }?.name ?? ""
        return Button { open("colours") } label: {
            HStack(spacing: u(10)) {
                Text("Colours").font(u.title(26)).lineLimit(1).fixedSize()
                Spacer(minLength: 0)
                Text(chosen).font(u.text(22, bold: false)).foregroundStyle(HxTheme.secondary)
                    .lineLimit(1).minimumScaleFactor(u.fit(22, 0.8))
            }
            .padding(.horizontal, u(20))
            .frame(maxWidth: .infinity, minHeight: u(60))
            .background(HxTheme.tile, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
    }

    private func controls(_ u: HxScale) -> some View {
        let shown = store.layout.tiles.first { $0.id == selected }?.shown ?? true
        let fixed = selected == HomeTile.workout.rawValue
        return HStack(spacing: u(12)) {
            round(u, "chevron.up", "Move up") { $0.move(selected, by: -1) }
            round(u, "chevron.down", "Move down") { $0.move(selected, by: 1) }
            round(u, shown ? "eye.slash.fill" : "eye.fill", shown ? "Hide" : "Show") { $0.toggle(selected) }
                .disabled(fixed)
                .opacity(fixed ? 0.35 : 1)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, u(4))
        .background(Color.black)
    }

    private func round(_ u: HxScale, _ symbol: String, _ label: String,
                       change: @escaping (inout WatchLayout) -> Void) -> some View {
        Button { store.arrange(change) } label: {
            Image(systemName: symbol).font(.system(size: u(28), weight: .bold))
                .frame(width: u(78), height: u(70))
                .background(HxTheme.button, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// The phone's colour list, on the watch.
struct WatchColoursScreen: View {
    @EnvironmentObject var store: WatchStore

    var body: some View {
        let u = HxScale(size: WKInterfaceDevice.current().screenBounds.size)
        let choices = store.colourChoices
        ScrollView {
            VStack(spacing: u(9)) {
                ForEach(choices) { row(u, $0) }
                if choices.isEmpty {
                    Text("Open Herculex on your iPhone").font(u.text(24, bold: false))
                        .foregroundStyle(HxTheme.secondary)
                        .multilineTextAlignment(.center).padding(.vertical, u(16))
                }
            }
            .padding(.horizontal, u(14))
        }
        .navigationTitle("Colours")
    }

    private func row(_ u: HxScale, _ choice: ColourChoice) -> some View {
        let picked = choice.id == store.layout.colours
        let shape = RoundedRectangle(cornerRadius: u(34), style: .continuous)
        return Button { store.arrange { $0.colours = choice.id } } label: {
            HStack(spacing: u(14)) {
                Circle().fill(HxTheme.hex(choice.swatch))
                    .frame(width: u(40), height: u(40))
                    .overlay {
                        if choice.id == WatchLayout.phoneColours {
                            Image(systemName: "iphone").font(.system(size: u(22), weight: .bold))
                                .foregroundStyle(.black)
                        }
                    }
                Text(choice.name).font(u.title(25)).lineLimit(2).minimumScaleFactor(u.fit(25, 0.8))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if picked { Image(systemName: "checkmark").font(.system(size: u(24), weight: .bold)) }
            }
            .padding(.horizontal, u(22))
            .frame(maxWidth: .infinity, minHeight: u(78))
            .background(picked ? HxTheme.deepBlue : HxTheme.tile, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
    }
}
