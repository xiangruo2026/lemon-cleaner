import SwiftUI
import WidgetKit

struct NingmengEntry: TimelineEntry {
    var date: Date
    var snapshot: MetricsSnapshot
}

struct NingmengProvider: TimelineProvider {
    func placeholder(in context: Context) -> NingmengEntry {
        NingmengEntry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (NingmengEntry) -> Void) {
        let snapshot = SnapshotStore.load() ?? .placeholder
        completion(NingmengEntry(date: Date(), snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NingmengEntry>) -> Void) {
        let snapshot = SnapshotStore.load() ?? .empty
        let entry = NingmengEntry(date: Date(), snapshot: snapshot)
        let next = Date().addingTimeInterval(15 * 60)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

struct NingmengWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "io.github.xiangruo2026.ningmeng.monitor", provider: NingmengProvider()) { entry in
            NingmengWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetBackground()
                }
        }
        .configurationDisplayName("柠檬")
        .description("查看 CPU、温度、风扇、内存、磁盘和网络。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .containerBackgroundRemovable(true)
    }
}

private struct WidgetBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        scheme == .dark ? Color(white: 0.11) : Color(white: 0.97)
    }
}

@main
struct NingmengWidgetBundle: WidgetBundle {
    var body: some Widget {
        NingmengWidget()
    }
}
