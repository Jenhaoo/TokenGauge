import SwiftUI
import UIKit

struct AccountRowView: View {
    let account: Account
    let snapshot: UsageSnapshot?
    let mode: QuotaDisplayMode
    var isRefreshing: Bool = false
    var isPendingSync: Bool = false

    private var topWindow: QuotaWindow? {
        snapshot?.usage.windows.max { ($0.usedPercent ?? 0) < ($1.usedPercent ?? 0) }
    }

    private var ringPercent: Double? {
        if let topWindow, let used = topWindow.usedPercent { return used }
        guard let balance = snapshot?.usage.balance, let total = balance.total, total > 0,
              let used = balance.used
        else { return nil }
        return NSDecimalNumber(decimal: used / total * 100).doubleValue
    }

    private var ringColor: Color {
        if snapshot?.usage.balance != nil { return .blue }
        return Theme.urgencyColor(topWindow?.usedPercent)
    }

    private var centerText: String? {
        snapshot?.usage.balance?.currencySymbol.trimmingCharacters(in: .whitespaces)
    }

    /// 列表行最多并列三个窗口：5 小时 / 周 / 月优先，不足三个时用模型等窗口补齐。
    private var compactWindows: [QuotaWindow] {
        guard let usage = snapshot?.usage else { return [] }
        let sorted = usage.sortedWindows
        let core = sorted.filter {
            $0.kind == .session || $0.kind == .weekly || $0.kind == .monthly
        }
        if core.count >= 3 { return Array(core.prefix(3)) }
        var result = core
        let others = sorted
            .filter { window in !core.contains(where: { $0.id == window.id }) }
            .sorted { ($0.usedPercent ?? 0) > ($1.usedPercent ?? 0) }
        for window in others {
            result.append(window)
            if result.count == 3 { break }
        }
        return result
    }

    var body: some View {
        Group {
            if isPendingSync {
                pendingSyncRow
            } else if account.provider == .newapi {
                newAPIRow
            } else if account.provider == .custom {
                customRow
            } else if snapshot?.usage.balance != nil {
                balanceRow
            } else {
                quotaRow
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    // MARK: - 等待 iCloud 凭证

    private var pendingSyncRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "icloud.and.arrow.down")
                .font(.body)
                .foregroundStyle(.secondary)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(account.name)
                        .font(.headline)
                        .lineLimit(1)
                    metaTag
                }
                Text(String(localized: "等待 iCloud 同步"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)
        }
        .accessibilityIdentifier("pending-sync-\(account.id.uuidString)")
    }

    // MARK: - New API：按用量计费的余额型账号

    private var newAPIUsedPercent: Double? {
        guard let balance = snapshot?.usage.balance,
              let total = balance.total,
              total > 0,
              let used = balance.monthlyUsed ?? balance.used
        else { return nil }
        return NSDecimalNumber(decimal: used / total * 100).doubleValue
    }

    private var newAPIHeadline: String {
        guard let balance = snapshot?.usage.balance else { return String(localized: "本月已用") }
        return balance.todayUsed == nil ? String(localized: "累计已用") : String(localized: "本月已用")
    }

    private var newAPIRow: some View {
        let balance = snapshot?.usage.balance
        let monthUsed = balance?.monthlyUsed ?? balance?.used
        let todayUsed = balance?.todayUsed
        let currency = balance?.currency ?? "USD"
        let limit = balance?.total

        return HStack(alignment: .center, spacing: 12) {
            MiniRingView(
                percent: newAPIUsedPercent,
                color: Theme.providerTint(.newapi),
                hasIssue: snapshot?.issue != nil,
                centerText: "$"
            )

            VStack(alignment: .leading, spacing: 3) {
                nameLine

                if let issue = snapshot?.issue {
                    issueLine(issue)
                } else if monthUsed != nil {
                    if let todayUsed {
                        Text(String(localized: "今日已用 \(Format.money(todayUsed, currency: currency))"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if let limit {
                        let remaining = limit - (monthUsed ?? 0)
                        Text(remaining < 0
                            ? String(localized: "上限 \(Format.money(limit, currency: currency)) · 超出 \(Format.money(-remaining, currency: currency))")
                            : String(localized: "上限 \(Format.money(limit, currency: currency)) · 剩余 \(Format.money(remaining, currency: currency))"))
                            .font(.caption2)
                            .foregroundStyle(remaining < 0 ? Color.red : Color.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    } else {
                        Text(String(localized: "额度无上限"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                } else {
                    Text(String(localized: "尚未刷新"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 4)

            if let monthUsed {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(newAPIHeadline)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(Format.money(monthUsed, currency: currency))
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                        .foregroundStyle(snapshot?.issue == nil ? Color.primary : Color.primary.opacity(0.5))
                }
            }
        }
    }

    // MARK: - 自定义站点：未提供额度接口

    private var customRow: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: account.provider.symbolName)
                .font(.body)
                .foregroundStyle(Theme.providerTint(account.provider))
                .frame(width: 38, height: 38)
                .background(
                    Circle().fill(Theme.providerTint(account.provider).opacity(0.12))
                )

            VStack(alignment: .leading, spacing: 3) {
                nameLine

                if let issue = snapshot?.issue {
                    issueLine(issue)
                } else {
                    Text(AccountQuotaStatus.resolve(provider: account.provider, usage: snapshot?.usage).title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 4)
        }
    }

    // MARK: - 余额型账号（保持原有显示）

    private var balanceRow: some View {
        HStack(alignment: .center, spacing: 12) {
            MiniRingView(
                percent: ringPercent,
                color: ringColor,
                hasIssue: snapshot?.issue != nil,
                centerText: centerText
            )

            VStack(alignment: .leading, spacing: 3) {
                nameLine

                if let issue = snapshot?.issue {
                    issueLine(issue)
                } else if let balance = snapshot?.usage.balance {
                    Text(String(localized: "余额 \(Format.money(balance.amount, currency: balance.currency))"))
                        .font(.subheadline)
                        .lineLimit(1)
                    if let detail = Format.balanceDetail(balance) {
                        Text(detail)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                } else {
                    Text(String(localized: "尚未刷新"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 4)

            if let balance = snapshot?.usage.balance, snapshot?.issue == nil {
                Text(Format.money(balance.amount, currency: balance.currency))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    .foregroundStyle(balance.amount > 0 ? Color.primary : Color.red)
            }
        }
    }

    // MARK: - 额度型账号：一行同时显示全部主要窗口

    private var quotaRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(account.name)
                    .font(.headline)
                    .lineLimit(1)
                metaTag
                if isRefreshing {
                    ProgressView()
                        .controlSize(.mini)
                }
                Spacer(minLength: 4)
                if snapshot?.issue != nil {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            if let issue = snapshot?.issue {
                if snapshot?.usage.windows.isEmpty == false {
                    Text(String(localized: "\(issue.kind.title) · 显示 \(Format.relative(snapshot?.fetchedAt)) 的数据"))
                        .font(.caption2)
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                } else {
                    Text(issue.displayMessage)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            if !compactWindows.isEmpty {
                MiniWindowStripView(windows: compactWindows, mode: mode)
                    .opacity(snapshot?.issue == nil ? 1 : 0.5)
            } else if snapshot?.issue == nil {
                Text(String(localized: "尚未刷新"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var nameLine: some View {
        HStack(spacing: 6) {
            Text(account.name)
                .font(.headline)
                .lineLimit(1)
            metaTag
            if isRefreshing {
                ProgressView()
                    .controlSize(.mini)
            }
        }
    }

    private var metaTag: some View {
        Text(account.provider.summary)
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Capsule().fill(Color.primary.opacity(0.07)))
    }

    private func issueLine(_ issue: UsageIssue) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(issue.kind.title, systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.orange)
                .lineLimit(1)
            if snapshot?.usage.windows.isEmpty == false || snapshot?.usage.balance != nil {
                Text(String(localized: "显示 \(Format.relative(snapshot?.fetchedAt)) 的数据"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                Text(issue.displayMessage)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}
