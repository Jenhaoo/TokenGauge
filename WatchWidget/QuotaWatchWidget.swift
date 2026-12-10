import SwiftUI
import WidgetKit

@main
struct TokenGaugeWatchWidgets: WidgetBundle {
    var body: some Widget {
        QuotaWatchWidget()
    }
}

struct QuotaWatchEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    let isStale: Bool
}

/// 复杂功能只读手表本地缓存，不联网、不读凭证。
struct QuotaWatchProvider: TimelineProvider {
    func placeholder(in context: Context) -> QuotaWatchEntry {
        QuotaWatchEntry(date: .now, snapshot: .placeholder, isStale: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (QuotaWatchEntry) -> Void) {
        completion(entry(now: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<QuotaWatchEntry>) -> Void) {
        let now = Date()
        let entry = entry(now: now)
        let next: Date
        if let snapshot = entry.snapshot, !entry.isStale {
            next = snapshot.nextRefreshDate(now: now)
        } else {
            next = now.addingTimeInterval(WidgetShared.reloadInterval)
        }
        completion(Timeline(entries: [entry], policy: .after(next)))
    }

    private func entry(now: Date) -> QuotaWatchEntry {
        let snapshot = WatchSnapshotStore.load()
        return QuotaWatchEntry(
            date: now,
            snapshot: snapshot,
            isStale: snapshot?.isStale(now: now) ?? true
        )
    }
}

struct QuotaWatchWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TokenGaugeQuotaWatchWidget", provider: QuotaWatchProvider()) { entry in
            QuotaWatchEntryView(entry: entry)
        }
        .configurationDisplayName(String(localized: "TokenGauge 额度"))
        .description(String(localized: "显示最紧迫账号的额度与重置倒计时。"))
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}
