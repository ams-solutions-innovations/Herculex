import SwiftUI
import WidgetKit

struct HerculexEntry: TimelineEntry {
    let date: Date
    let cache: WatchJSON
    /// The running workout's envelope, empty when none runs.
    let active: WatchJSON
    let updatedAt: Date?
}

struct HerculexTimeline: TimelineProvider {
    func placeholder(in context: Context) -> HerculexEntry { HerculexEntry(date: .now, cache: [:], active: [:], updatedAt: nil) }
    func getSnapshot(in context: Context, completion: @escaping (HerculexEntry) -> Void) { completion(load()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<HerculexEntry>) -> Void) {
        let entry = load()
        let midnight = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: entry.date))!
        let refresh = min(midnight, entry.date.addingTimeInterval(15 * 60))
        // A running fast counts in minutes, so it needs an entry for each.
        let fasting = WatchProtocol.payload(WatchProtocol.json(entry.cache["fasting"]))["hasActiveFast"] as? Bool == true
        let minutes = fasting ? (1..<15).map { entry.date.addingTimeInterval(Double($0) * 60) }.filter { $0 < refresh } : []
        let later = (minutes + [midnight]).map {
            HerculexEntry(date: $0, cache: entry.cache, active: entry.active, updatedAt: entry.updatedAt)
        }
        completion(Timeline(entries: [entry] + later, policy: .after(refresh)))
    }
    private func load() -> HerculexEntry {
        let disk = WatchDiskStore(name: "watch-widgets", shared: true)
        let timestamp = WatchProtocol.number(disk.read("updatedAt"))
        return HerculexEntry(date: .now, cache: WatchProtocol.json(disk.read("cache")),
                            active: WatchProtocol.json(disk.read("active")),
                            updatedAt: timestamp > 0 ? Date(timeIntervalSince1970: timestamp / 1000) : nil)
    }
}

struct HerculexComplication: Widget {
    let metric: String
    let title: String
    let icon: String
    // WidgetKit requires an empty initializer; the bundles below always pass their own values.
    init() { self.init(metric: "calories", title: "Calories", icon: "flame.fill") }
    init(metric: String, title: String, icon: String) {
        self.metric = metric; self.title = title; self.icon = icon
    }
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "com.ams.herculex.watch." + metric, provider: HerculexTimeline()) { entry in
            HerculexWidgetView(entry: entry, metric: metric, title: title, icon: icon)
                .containerBackground(Color.black, for: .widget)
        }
        .configurationDisplayName("Herculex · " + title)
        .description("Your Herculex " + title.lowercased() + " at a glance.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

struct HerculexWidgetView: View {
    let entry: HerculexEntry
    let metric: String
    let title: String
    let icon: String
    @Environment(\.widgetFamily) private var family
    var body: some View {
        let data = FaceData.make(metric: metric, title: title, icon: icon, cache: entry.cache,
                                 active: entry.active, updatedAt: entry.updatedAt, date: entry.date)
        FaceView(data: data, family: family)
            .widgetURL(URL(string: "herculex://" + FaceLogic.route(metric, live: data.live)))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(data.sentence)
    }
}

@main
struct HerculexWatchWidgets: WidgetBundle {
    var body: some Widget {
        NutritionWidgets().body
        ActivityWidgets().body
    }
}

struct NutritionWidgets: WidgetBundle {
    var body: some Widget {
        HerculexComplication(metric: "calories", title: "Calories", icon: "fork.knife")
        HerculexComplication(metric: "protein", title: "Protein", icon: "p.circle.fill")
        HerculexComplication(metric: "carbs", title: "Carbs", icon: "leaf.fill")
        HerculexComplication(metric: "fats", title: "Fat", icon: "drop.fill")
        HerculexComplication(metric: "water_ml", title: "Water", icon: "waterbottle.fill")
    }
}

struct ActivityWidgets: WidgetBundle {
    var body: some Widget {
        HerculexComplication(metric: "fasting", title: "Fasting", icon: "timer")
        HerculexComplication(metric: "cns", title: "Readiness", icon: "bolt.fill")
        HerculexComplication(metric: "weekly_sets", title: "Weekly sets", icon: "number")
        HerculexComplication(metric: "weekly_tonnage", title: "Weekly volume", icon: "chart.bar.fill")
        HerculexComplication(metric: "rambler", title: "Rambler", icon: "mic.fill")
        WorkoutShortcutWidgets().body
    }
}

struct WorkoutShortcutWidgets: WidgetBundle {
    var body: some Widget {
        HerculexComplication(metric: "workout", title: "Workout", icon: "dumbbell.fill")
    }
}
