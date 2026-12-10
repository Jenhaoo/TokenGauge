import SwiftUI
import UIKit

struct BalanceCardView: View {
    let balance: Balance

    private var money: String {
        Format.money(balance.amount, currency: balance.currency)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(String(localized: "账户余额"))
                    .font(.headline)
                Spacer()
                Text(balance.amount > 0 ? String(localized: "可用") : String(localized: "已用尽"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(balance.amount > 0 ? Color.green : Color.red)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule().fill((balance.amount > 0 ? Color.green : Color.red).opacity(0.12))
                    )
            }

            Text(money)
                .font(.system(size: 38, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .foregroundStyle(balance.amount > 0 ? Color.primary : Color.red)

            if let total = balance.total, let used = balance.used, total > 0 {
                let percent = NSDecimalNumber(decimal: used / total * 100).doubleValue
                VStack(alignment: .leading, spacing: 6) {
                    QuotaBarView(fillPercent: percent, color: .blue)
                    HStack {
                        Text(String(localized: "已用 \(Format.money(used, currency: balance.currency))"))
                        Spacer()
                        Text(String(localized: "总额 \(Format.money(total, currency: balance.currency))"))
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
            }

            if let paid = balance.paid, let granted = balance.granted {
                HStack(spacing: 10) {
                    metric(title: String(localized: "充值"), value: Format.money(paid, currency: balance.currency))
                    metric(title: String(localized: "赠送"), value: Format.money(granted, currency: balance.currency))
                }
            } else if let detail = Format.balanceDetail(balance) {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .tokenCard()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "账户余额 \(money)"))
    }

    private func metric(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .minimumScaleFactor(0.7)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.04)))
    }
}
