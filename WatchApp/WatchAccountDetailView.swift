import SwiftUI

/// 手表详情：展示该账号的全部额度窗口与余额，以及最近一次同步时间。
struct WatchAccountDetailView: View {
    let account: WidgetAccountSnapshot
    let displayMode: QuotaDisplayMode
    let lastSyncedAt: Date?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            List {
                Section {
                    if account.windows.isEmpty && account.balance == nil {
                        Text(String(localized: "暂无额度数据"))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(account.windows) { window in
                        WatchWindowRow(window: window, displayMode: displayMode, now: context.date)
                    }
                } header: {
                    Text(String(localized: "额度窗口"))
                }

                if let balance = account.balance {
                    Section(String(localized: "余额")) {
                        Text(Format.money(balance.amount, currency: balance.currency))
                            .font(.system(.body, design: .rounded).weight(.semibold))
                    }
                }

                Section(String(localized: "上次同步")) {
                    Text(lastSyncedAt.map { Format.relative($0, now: context.date) } ?? String(localized: "尚未刷新"))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(account.name)
    }
}

private struct WatchWindowRow: View {
    let window: WidgetQuotaWindow
    let displayMode: QuotaDisplayMode
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(window.displayTitle)
                    .font(.headline)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(QuotaDisplayFormatter(mode: displayMode).percentText(forUsed: window.usedPercent))
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.urgencyColor(window.usedPercent))
            }
            Text(Format.countdown(until: window.resetAt, now: now))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}
