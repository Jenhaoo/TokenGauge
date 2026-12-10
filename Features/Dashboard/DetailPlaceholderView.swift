import SwiftUI
import UIKit

struct DetailPlaceholderView: View {
    let store: UsageStore
    var onAddAccount: () -> Void

    private var formatter: QuotaDisplayFormatter {
        QuotaDisplayFormatter(mode: store.displayMode)
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "rectangle.split.2x1.fill")
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(.tint)
                    Text(String(localized: "选择一个账号"))
                        .font(.largeTitle.bold())
                    Text(String(localized: "左侧按供应商分组列出账号。展开内屏时，列表与详情会同时显示。"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 12) {
                    stat(title: String(localized: "账号"), value: "\(store.accounts.count)")
                    stat(title: String(localized: "供应商"), value: "\(Set(store.accounts.map(\.provider)).count)")
                    stat(title: String(localized: "最近刷新"), value: Format.relative(store.lastRefreshed))
                }

                if let urgent = store.sections.lazy.flatMap(\.accounts).first(where: { store.hasQuotaData($0) }),
                   let snapshot = store.snapshot(for: urgent) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(String(localized: "最需要关注"))
                            .font(.headline)
                        HStack(spacing: 12) {
                            ProviderBadgeView(provider: urgent.provider, size: 36)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(urgent.name)
                                    .font(.subheadline.weight(.semibold))
                                Text(urgent.provider.displayName)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(formatter.percentText(forUsed: snapshot.usage.urgencyPercent))
                                .font(.system(.title2, design: .rounded, weight: .bold))
                                .foregroundStyle(Theme.urgencyColor(snapshot.usage.urgencyPercent))
                        }
                    }
                    .tokenCard()
                }

                Button {
                    onAddAccount()
                } label: {
                    Label(String(localized: "添加供应商账号"), systemImage: "plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            .frame(maxWidth: 620, alignment: .leading)
            .padding(24)
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private func stat(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .minimumScaleFactor(0.7)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
    }
}
