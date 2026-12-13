import SwiftUI

/// 小尺寸：最紧迫账号的最紧迫窗口，百分比 + 重置倒计时。
struct SmallQuotaWidgetView: View {
    let snapshot: WidgetSnapshot
    let now: Date

    private var account: WidgetAccountSnapshot? {
        snapshot.mostUrgentAccount
    }

    private var formatter: QuotaDisplayFormatter {
        QuotaDisplayFormatter(mode: snapshot.effectiveDisplayMode)
    }

    var body: some View {
        Group {
            if let account,
               account.worstWindow != nil || account.balance != nil {
                VStack(alignment: .leading, spacing: 0) {
                    header(account)
                    Spacer(minLength: 6)
                    if let window = account.worstWindow {
                        windowBody(account: account, window: window)
                    } else if let balance = account.balance {
                        balanceBody(balance: balance)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    account.accessibilityDescription(now: now, mode: snapshot.effectiveDisplayMode)
                )
            } else {
                WidgetUnavailableView()
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func header(_ account: WidgetAccountSnapshot) -> some View {
        HStack(spacing: 5) {
            Image(systemName: account.provider.symbolName)
                .font(.caption2)
                .foregroundStyle(Theme.providerTint(account.provider))
            Text(account.name)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private func windowBody(account: WidgetAccountSnapshot, window: WidgetQuotaWindow) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Format.percent(formatter.displayPercent(forUsed: window.usedPercent)))
                .font(.system(size: 42, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.urgencyColor(window.usedPercent))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)

            Text(String(localized: "\(window.displayTitle)\(snapshot.effectiveDisplayMode.title)"))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer(minLength: 4)

            HStack(spacing: 3) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.caption2)
                Text(account.countdownText(now: now) ?? String(localized: "重置时间未知"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }

    private func balanceBody(balance: WidgetBalanceSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Format.money(balance.amount, currency: balance.currency))
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(String(localized: "可用余额"))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}
