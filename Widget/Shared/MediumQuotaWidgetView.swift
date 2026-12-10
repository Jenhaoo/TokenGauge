import SwiftUI

/// 中等尺寸：紧迫度最高的三个账号各占一行，复用小尺寸的选窗与配色规则。
struct MediumQuotaWidgetView: View {
    let snapshot: WidgetSnapshot
    let now: Date

    private var accounts: [WidgetAccountSnapshot] {
        Array(snapshot.rankedAccounts.prefix(WidgetShared.mediumAccountLimit))
    }

    private var updatedText: String {
        String(localized: "更新于 \(Format.relative(snapshot.updatedAt, now: now))")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Text(String(localized: "额度"))
                    .font(.caption.weight(.semibold))
                Spacer(minLength: 4)
                Text(updatedText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            if accounts.isEmpty {
                WidgetUnavailableView()
            } else {
                VStack(spacing: 7) {
                    ForEach(accounts) { account in
                        row(account)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func row(_ account: WidgetAccountSnapshot) -> some View {
        Link(destination: WidgetShared.DeepLink.account(account.id)) {
            HStack(spacing: 8) {
                Image(systemName: account.provider.symbolName)
                    .font(.caption)
                    .foregroundStyle(Theme.providerTint(account.provider))
                    .frame(width: 16)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(account.name)
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                        if let title = account.windowTitleDisplay {
                            Text(title)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    if let countdown = account.countdownText(now: now) {
                        Text(countdown)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                Text(account.primaryDisplay(mode: snapshot.effectiveDisplayMode))
                    .font(.system(.callout, design: .rounded).weight(.semibold))
                    .foregroundStyle(account.urgencyColor)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                account.accessibilityDescription(now: now, mode: snapshot.effectiveDisplayMode)
            )
        }
        .buttonStyle(.plain)
    }
}
