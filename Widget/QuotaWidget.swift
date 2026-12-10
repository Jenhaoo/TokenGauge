import WidgetKit
import SwiftUI

struct QuotaEntry: TimelineEntry, Sendable {
    let date: Date
    let snapshot: WidgetSnapshot?

    var isStale: Bool {
        snapshot?.isStale(now: date) ?? true
    }
}

/// 只读 App Group 中的本地快照：不联网、不读 Keychain，iCloud 同步开关不影响这里。
struct QuotaTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> QuotaEntry {
        QuotaEntry(date: .now, snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (QuotaEntry) -> Void) {
        completion(currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<QuotaEntry>) -> Void) {
        let entry = currentEntry()
        let next = entry.snapshot?.nextRefreshDate(now: entry.date)
            ?? entry.date.addingTimeInterval(WidgetShared.reloadInterval)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }

    private func currentEntry(now: Date = .now) -> QuotaEntry {
        QuotaEntry(date: now, snapshot: WidgetSnapshotStore.loadDefault())
    }
}

struct QuotaWidget: Widget {
    let kind = "QuotaWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: QuotaTimelineProvider()) { entry in
            QuotaWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("额度一览")
        .description("显示最紧迫的额度窗口、百分比与重置倒计时。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryInline])
    }
}

@main
struct TokenGaugeWidgets: WidgetBundle {
    var body: some Widget {
        QuotaWidget()
        QuotaLiveActivityWidget()
        RefreshAllControl()
        OpenTokenGaugeControl()
    }
}
