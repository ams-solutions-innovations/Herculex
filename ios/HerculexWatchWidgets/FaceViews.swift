// The watch face pieces as they are drawn. The widgets show them, and so does
// the debug build's `-demo face`, to take pictures of them.
import SwiftUI
import WidgetKit

struct FaceData {
    let metric: String
    let title: String
    let icon: String
    /// nil until the phone has sent something to show.
    let piece: FacePiece?
    let workout: FaceWorkout
    /// Older than an hour.
    let stale: Bool

    static func make(metric: String, title: String, icon: String, cache: WatchJSON, active: WatchJSON,
                     updatedAt: Date?, date: Date) -> FaceData {
        let workouts = cache["workouts"].map { WatchProtocol.array(WatchProtocol.json($0)["workouts_json"]) }
        let day = WatchProtocol.day(date)
        return FaceData(metric: metric, title: title, icon: icon,
                        piece: FaceLogic.piece(metric, cache: cache, day: day, now: date),
                        workout: FaceLogic.workout(active: active, workouts: workouts, day: day),
                        stale: updatedAt.map { date.timeIntervalSince($0) > 3600 } ?? true)
    }

    var live: Bool {
        if case .live = workout { return true }
        return false
    }

    /// One line, for the inline family and VoiceOver.
    var sentence: String {
        switch metric {
        case "rambler": return "Say what you ate"
        case "workout":
            switch workout {
            case .live(let done, let total, _, _): return "\(done) \(HomeLogic.setsCaption(total: total))"
            case .today(let name, let exercises): return "\(name) · \(exercises) exercises"
            case .idle: return "Start workout"
            }
        default:
            guard let piece = piece else { return "\(title) —" }
            switch metric {
            case "calories": return "\(piece.text) \(piece.unit)"
            case "cns": return "Readiness \(piece.text)%"
            case "fasting": return "Fasting \(piece.text)"
            default: return "\(title) \(piece.text) \(piece.unit)"
            }
        }
    }
}

enum FaceColour {
    static let deepBlue = hex(0x0063CC)
    static let pale = hex(0x3F8CDD)
    static let amber = hex(0xFF9F0A)
    static let ink = hex(0x1C1000)

    static func of(_ metric: String) -> Color {
        switch metric {
        case "calories": return hex(0x30D158)
        case "protein", "water_ml": return hex(0x4DA3FF)
        case "carbs": return hex(0x34C759)
        case "fats": return hex(0xFFD60A)
        case "cns": return hex(0xBF5AF2)
        case "fasting": return hex(0x64D2FF)
        case "rambler": return amber
        default: return hex(0x0A84FF)
        }
    }

    private static func hex(_ value: UInt32) -> Color {
        Color(red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }
}

private func number(_ size: CGFloat) -> Font { .custom("SpaceGrotesk-Light_Bold", fixedSize: max(11, size)) }
private func word(_ size: CGFloat) -> Font { .custom("Manrope-Bold", fixedSize: max(11, size)) }

struct FaceView: View {
    let data: FaceData
    let family: WidgetFamily
    @Environment(\.widgetRenderingMode) private var rendering

    var body: some View {
        switch family {
        case .accessoryInline:
            Label(data.sentence, systemImage: data.icon)
        case .accessoryCorner:
            Text(cornerText).font(number(20)).minimumScaleFactor(0.6).widgetAccentable()
                .widgetLabel(data.title)
        case .accessoryCircular:
            GeometryReader { geometry in
                circular(min(geometry.size.width, geometry.size.height))
                    .frame(width: geometry.size.width, height: geometry.size.height)
            }
        default:
            rectangular
        }
    }

    private var cornerText: String {
        if data.metric == "rambler" { return "Say it" }
        if data.metric == "workout" {
            if case .live(let done, let total, _, _) = data.workout { return total > 0 ? "\(done)/\(total)" : "\(done)" }
            return "Start"
        }
        return data.piece?.text ?? "—"
    }

    // MARK: Circular

    @ViewBuilder private func circular(_ side: CGFloat) -> some View {
        switch data.metric {
        case "rambler":
            disc(side, FaceColour.amber, "mic.fill", FaceColour.ink)
        case "workout":
            if case .live(let done, let total, _, _) = data.workout {
                ring(side, FoodLogic.share(Double(done), of: Double(total)), FaceColour.of("workout")) {
                    ViewThatFits(in: .horizontal) {
                        Text(total > 0 ? "\(done)/\(total)" : "\(done)").font(number(side * 0.27))
                        VStack(spacing: 0) {
                            Text("\(done)").font(number(side * 0.27))
                            Text("of \(total)").font(word(side * 0.2))
                        }
                    }
                }
            } else {
                disc(side, FaceColour.deepBlue, data.icon, .white)
            }
        default:
            ring(side, data.piece?.fraction ?? 0, FaceColour.of(data.metric)) {
                VStack(spacing: 0) {
                    Image(systemName: data.icon).font(.system(size: side * 0.22, weight: .bold))
                        .foregroundStyle(FaceColour.of(data.metric)).widgetAccentable()
                    Text(data.piece?.round ?? data.piece?.text ?? "—").font(number(side * 0.24))
                }
            }
        }
    }

    private func disc(_ side: CGFloat, _ fill: Color, _ symbol: String, _ ink: Color) -> some View {
        ZStack {
            if rendering == .fullColor {
                Circle().fill(fill)
            } else {
                AccessoryWidgetBackground().clipShape(Circle())
            }
            Image(systemName: symbol).font(.system(size: side * 0.46, weight: .bold))
                .foregroundStyle(rendering == .fullColor ? ink : .white).widgetAccentable()
        }
    }

    private func ring<Content: View>(_ side: CGFloat, _ fraction: Double, _ tint: Color,
                                     @ViewBuilder content: () -> Content) -> some View {
        let width = side * 0.11
        return ZStack {
            Circle().stroke(tint.opacity(0.28), lineWidth: width).padding(width / 2)
            if fraction > 0 {
                Circle().trim(from: 0, to: min(1, fraction))
                    .stroke(tint, style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(width / 2)
                    .widgetAccentable()
            }
            content().lineLimit(1).minimumScaleFactor(0.97).padding(.horizontal, width + 1)
        }
    }

    // MARK: Rectangular

    @ViewBuilder private var rectangular: some View {
        switch data.metric {
        case "workout": card(FaceColour.deepBlue, .white) { workout }
        case "rambler":
            card(FaceColour.amber, FaceColour.ink) {
                line("mic.fill", "Rambler", "Say what you ate")
            }
        default: metric
        }
    }

    private func card<Content: View>(_ fill: Color, _ ink: Color, @ViewBuilder content: () -> Content) -> some View {
        content()
            .foregroundStyle(rendering == .fullColor ? ink : .white)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background {
                if rendering == .fullColor {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(fill)
                }
            }
    }

    private func line(_ symbol: String, _ top: String, _ bottom: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 22, weight: .bold)).widgetAccentable()
            VStack(alignment: .leading, spacing: 1) {
                Text(top).font(number(18)).lineLimit(1).minimumScaleFactor(0.7)
                Text(bottom).font(word(12)).lineLimit(1).minimumScaleFactor(0.92)
            }
        }
    }

    @ViewBuilder private var workout: some View {
        switch data.workout {
        case .live(let done, let total, let since, let exercises):
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(total > 0 ? "\(done) of \(total)" : "\(done)").font(number(18)).lineLimit(1).minimumScaleFactor(0.7)
                        .widgetAccentable()
                    HStack(spacing: 3) {
                        Text("sets ·")
                        Text(since, style: .timer).monospacedDigit()
                    }
                    .font(word(12)).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                columns(exercises)
            }
        case .today(let name, let exercises):
            line("dumbbell.fill", name, "Today · \(exercises) exercises")
        case .idle:
            line("dumbbell.fill", "Workout", "Start")
        }
    }

    /// The workout as a small stack: a column per exercise, four blocks at most.
    private func columns(_ exercises: [FaceColumn]) -> some View {
        let width = min(8, max(3, 68 / CGFloat(max(1, exercises.count)) - 2))
        return HStack(alignment: .bottom, spacing: 2) {
            ForEach(Array(exercises.enumerated()), id: \.offset) { _, exercise in
                let blocks = max(1, min(4, exercise.total))
                let filled = exercise.total > 4
                    ? (exercise.done >= exercise.total ? 4 : exercise.done * 4 / exercise.total) : exercise.done
                VStack(spacing: 2) {
                    ForEach((0..<blocks).reversed(), id: \.self) { block in
                        RoundedRectangle(cornerRadius: 2).fill(block < filled ? Color.white : FaceColour.pale)
                            .frame(width: width, height: 8)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    private var metric: some View {
        let tint = FaceColour.of(data.metric)
        return VStack(alignment: .leading, spacing: 1) {
            Label(data.title, systemImage: data.icon).font(word(12)).foregroundStyle(tint)
                .lineLimit(1).widgetAccentable()
            if let piece = data.piece {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(piece.text).font(number(22))
                    Text(piece.unit).font(word(12)).foregroundStyle(.secondary)
                }
                .lineLimit(1).minimumScaleFactor(0.92)
                if data.stale {
                    Text("Open to sync").font(word(11)).foregroundStyle(.secondary).lineLimit(1)
                } else if !data.metric.hasPrefix("weekly") {
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(tint.opacity(0.28))
                            if piece.fraction > 0 {
                                Capsule().fill(tint).frame(width: max(5, geometry.size.width * min(1, piece.fraction)))
                                    .widgetAccentable()
                            }
                        }
                    }
                    .frame(height: 5)
                }
            } else {
                Text("Open Herculex on your iPhone").font(word(12)).lineLimit(2).minimumScaleFactor(0.92)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
