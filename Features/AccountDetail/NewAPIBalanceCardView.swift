import SwiftUI

/// New API 的余额型卡片：本月已用为主数字，今日已用为辅；
/// 若实例忽略日期区间（今日与本月相同），只显示一个“累计已用”。
struct NewAPIBalanceCardView: View {
    let balance: Balance

    private var currency: String { balance.currency }

    private var monthUsed: Decimal {
        balance.monthlyUsed ?? balance.used ?? 0
    }

    private var todayUsed: Decimal? { balance.todayUsed }

    private var isAggregate: Bool { todayUsed == nil }

    private var headline: String {
        isAggregate ? String(localized: "累计已用") : String(localized: "本月已用")
    }

    private var limit: Decimal? { balance.total }

    private var remaining: Decimal? {
        limit.map { $0 - monthUsed }
    }

    private var usedPercent: Double? {
        guard let limit, limit > 0 else { return nil }
        return NSDecimalNumber(decimal: monthUsed / limit * 100).doubleValue
    }

    private var badgeText: String {
        guard let remaining else { return String(localized: "无上限") }
        return remaining < 0
            ? String(localized: "超出 \(Format.money(-remaining, currency: currency))")
            : String(localized: "剩余 \(Format.money(remaining, currency: currency))")
    }

    private var badgeColor: Color {
        guard let remaining else { return Theme.providerTint(.newapi) }
        return remaining < 0 ? .red : .green
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(headline)
                    .font(.headline)
                Spacer()
                Text(badgeText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(badgeColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(badgeColor.opacity(0.12)))
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Format.money(monthUsed, currency: currency))
                    .font(.system(size: 38, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(currency)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            if todayUsed != nil || limit != nil {
                HStack(spacing: 10) {
                    if let todayUsed {
                        metric(title: String(localized: "今日已用"), value: Format.money(todayUsed, currency: currency))
                    }
                    if let limit {
                        metric(title: String(localized: "额度上限"), value: Format.money(limit, currency: currency))
                    }
                }
            }

            if isAggregate {
                Text(String(localized: "该实例的 billing 接口忽略日期区间，仅返回累计用量。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let usedPercent, let remaining {
                VStack(alignment: .leading, spacing: 6) {
                    QuotaBarView(fillPercent: usedPercent, color: Theme.providerTint(.newapi))
                    HStack {
                        Text(String(localized: "已用 \(Format.money(monthUsed, currency: currency))"))
                        Spacer()
                        Text(remaining < 0 ? String(localized: "超出 \(Format.money(-remaining, currency: currency))") : String(localized: "剩余 \(Format.money(remaining, currency: currency))"))
                    }
                    .font(.caption2)
                    .foregroundStyle(remaining < 0 ? Color.red : Color.secondary)
                }
            } else {
                Text(String(localized: "该实例未设置额度上限，仅统计用量。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .tokenCard()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(headline) \(Format.money(monthUsed, currency: currency))")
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
