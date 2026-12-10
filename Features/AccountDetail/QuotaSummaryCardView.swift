import SwiftUI

/// 把 5 小时、每周、每月等额度窗口合并到一张卡片，固定顺序、一屏可见。
struct QuotaSummaryCardView: View {
    let usage: ProviderUsage
    let mode: QuotaDisplayMode

    @State private var showSecondary = false

    private var formatter: QuotaDisplayFormatter {
        QuotaDisplayFormatter(mode: mode)
    }

    private var sorted: [QuotaWindow] { usage.sortedWindows }

    private var primary: [QuotaWindow] {
        let core = sorted.filter {
            $0.kind == .session || $0.kind == .weekly || $0.kind == .monthly
        }
        if !core.isEmpty { return core }
        return Array(
            sorted.sorted { ($0.usedPercent ?? 0) > ($1.usedPercent ?? 0) }.prefix(3)
        )
    }

    private var secondary: [QuotaWindow] {
        let primaryIDs = Set(primary.map(\.id))
        return sorted.filter { !primaryIDs.contains($0.id) }
    }

    private var secondaryTitle: String {
        secondary.allSatisfy { $0.kind == .model } ? String(localized: "模型细分") : String(localized: "更多窗口")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "额度窗口"))
                .font(.headline)

            HStack(spacing: 8) {
                Text(String(localized: "窗口"))
                    .frame(width: 96, alignment: .leading)
                Spacer(minLength: 0)
                Text(formatter.columnTitle)
                    .frame(width: 58, alignment: .trailing)
                Text(String(localized: "重置"))
                    .frame(width: 62, alignment: .trailing)
            }
            .font(.caption2)
            .foregroundStyle(.tertiary)

            VStack(spacing: 10) {
                ForEach(primary) { window in
                    QuotaRowView(window: window, mode: mode)
                }
            }

            if !secondary.isEmpty {
                Divider()
                DisclosureGroup(isExpanded: $showSecondary) {
                    VStack(spacing: 10) {
                        ForEach(secondary) { window in
                            QuotaRowView(window: window, mode: mode)
                        }
                    }
                    .padding(.top, 8)
                } label: {
                    HStack(spacing: 6) {
                        Text(secondaryTitle)
                            .font(.caption.weight(.medium))
                        Text(String(localized: "\(secondary.count) 项"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .tint(.secondary)
            }
        }
        .tokenCard()
    }
}
