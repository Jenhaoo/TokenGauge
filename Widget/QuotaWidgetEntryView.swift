import WidgetKit
import SwiftUI

/// 按尺寸选择内容，并在快照缺失/过期时统一显示“打开 App”提示。
struct QuotaWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family

    let entry: QuotaEntry

    var body: some View {
        content
            .containerBackground(for: .widget) { background }
            .widgetURL(deepLink)
    }

    @ViewBuilder
    private var content: some View {
        if let snapshot = entry.snapshot, !entry.isStale {
            switch family {
            case .systemMedium:
                MediumQuotaWidgetView(snapshot: snapshot, now: entry.date)
            case .accessoryCircular:
                AccessoryCircularQuotaWidgetView(snapshot: snapshot, now: entry.date)
            case .accessoryInline:
                AccessoryInlineQuotaWidgetView(snapshot: snapshot, now: entry.date)
            default:
                SmallQuotaWidgetView(snapshot: snapshot, now: entry.date)
            }
        } else {
            WidgetUnavailableView(compact: isAccessory)
        }
    }

    private var isAccessory: Bool {
        family == .accessoryCircular || family == .accessoryInline
    }

    @ViewBuilder
    private var background: some View {
        if isAccessory {
            Color.clear
        } else {
            LinearGradient(
                colors: [
                    Color(uiColor: .secondarySystemGroupedBackground),
                    Color(uiColor: .systemGroupedBackground)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    private var deepLink: URL {
        if family != .systemMedium,
           !entry.isStale,
           let id = entry.snapshot?.mostUrgentAccount?.id {
            return WidgetShared.DeepLink.account(id)
        }
        return WidgetShared.DeepLink.dashboard
    }
}
