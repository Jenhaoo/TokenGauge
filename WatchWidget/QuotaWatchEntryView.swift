import SwiftUI
import WidgetKit

/// 按 accessory family 分派：圆形/单行复用 Widget/Shared 现有视图，矩形新增。
struct QuotaWatchEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: QuotaWatchEntry

    var body: some View {
        content
            .containerBackground(.clear, for: .widget)
            .widgetURL(deepLink)
    }

    @ViewBuilder
    private var content: some View {
        if let snapshot = entry.snapshot, !entry.isStale, let account = snapshot.mostUrgentAccount {
            switch family {
            case .accessoryCircular:
                AccessoryCircularQuotaWidgetView(snapshot: snapshot, now: entry.date)
            case .accessoryInline:
                AccessoryInlineQuotaWidgetView(snapshot: snapshot, now: entry.date)
            default:
                AccessoryRectangularQuotaView(
                    account: account,
                    displayMode: snapshot.effectiveDisplayMode,
                    now: entry.date
                )
            }
        } else {
            switch family {
            case .accessoryCircular:
                WatchWidgetUnavailableCircularView()
            case .accessoryInline:
                Text(String(localized: "打开 iPhone 刷新"))
                    .lineLimit(1)
            default:
                WatchWidgetUnavailableRectangularView(
                    lastSyncedAt: entry.snapshot?.updatedAt,
                    now: entry.date
                )
            }
        }
    }

    private var deepLink: URL? {
        guard let snapshot = entry.snapshot,
              !entry.isStale,
              let account = snapshot.mostUrgentAccount else {
            return WatchShared.DeepLink.dashboard
        }
        return WatchShared.DeepLink.account(account.id)
    }
}
