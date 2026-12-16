import SwiftUI
import WidgetKit

struct FeedEntry: TimelineEntry { let date: Date; let feed: WidgetFeed }

struct FeedTimeline: TimelineProvider {
    func placeholder(in context: Context) -> FeedEntry {
        FeedEntry(date: Date(), feed: WidgetFeed(recent: [L.t("widget.sample1"), L.t("widget.sample2")], monthCount: 96, updated: Date()))
    }
    func getSnapshot(in context: Context, completion: @escaping (FeedEntry) -> Void) {
        let f = WidgetFeed.load()
        completion(f.recent.isEmpty && context.isPreview ? placeholder(in: context) : FeedEntry(date: Date(), feed: f))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<FeedEntry>) -> Void) {
        completion(Timeline(entries: [FeedEntry(date: Date(), feed: WidgetFeed.load())], policy: .after(Date().addingTimeInterval(3600))))
    }
}

private let coral = Color(red: 1, green: 0.435, blue: 0.38)
private let ink = Color(red: 0.17, green: 0.17, blue: 0.2)
private let cream = Color(red: 1, green: 0.957, blue: 0.918)

struct FeedView: View {
    let entry: FeedEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack { AccessoryWidgetBackground(); Image(systemName: "bubble.left.fill").font(.title3) }
                .widgetURL(URL(string: "oshirep://compose"))
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text(L.t("app.name")).font(.headline)
                Text(L.f("widget.month %d", entry.feed.monthCount)).font(.caption)
                Text(L.t("widget.compose")).font(.caption.bold())
            }
            .widgetURL(URL(string: "oshirep://compose"))
        default:
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(L.t("app.name")).font(.system(size: 13, weight: .heavy)).foregroundStyle(coral)
                    Spacer()
                    Text(L.f("widget.month %d", entry.feed.monthCount)).font(.system(size: 12, weight: .heavy)).foregroundStyle(coral)
                }
                if entry.feed.recent.isEmpty {
                    Text(L.t("widget.empty")).font(.system(size: 13)).foregroundStyle(ink.opacity(0.7))
                }
                ForEach(Array(entry.feed.recent.prefix(family == .systemSmall ? 2 : 3).enumerated()), id: \.offset) { _, t in
                    Text("・" + t).font(.system(size: 13)).foregroundStyle(ink).lineLimit(1)
                }
                Spacer(minLength: 2)
                Link(destination: URL(string: "oshirep://compose")!) {
                    Text(L.t("widget.compose")).font(.system(size: 14, weight: .heavy)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 32).background(coral, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .containerBackground(cream, for: .widget)
        }
    }
}

struct FeedWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "OshiRepFeed", provider: FeedTimeline()) { FeedView(entry: $0).containerBackground(cream, for: .widget) }
            .configurationDisplayName(L.t("app.name"))
            .description(L.t("widget.desc"))
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

@available(iOS 18.0, *)
private struct ComposeControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.hgsldswk.oshirepdiary.compose") {
            ControlWidgetButton(action: OpenCompose(.compose)) {
                Label(L.t("widget.compose"), systemImage: "bubble.left.fill")
            }
        }
        .displayName("\(L.t("widget.compose"))")
    }
}

@main
struct OshiRepWidgets: WidgetBundle {
    var body: some Widget {
        FeedWidget()
        if #available(iOS 18.0, *) { ComposeControl() }
    }
}
