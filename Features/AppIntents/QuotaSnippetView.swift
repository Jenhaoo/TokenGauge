import SwiftUI

/// 查询结果卡片：在支持 snippet 的系统界面里展示账号与各额度窗口。
struct QuotaSnippetView: View {
    let summary: QuotaSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: summary.systemImageName)
                    .font(.title3)
                    .foregroundStyle(Theme.providerTint(summary.provider))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    if !summary.subtitle.isEmpty {
                        Text(summary.subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            ForEach(summary.lines) { line in
                HStack(alignment: .firstTextBaseline) {
                    Text(line.title)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 12)
                    Text(line.value)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
            }

            if let footnote = summary.footnote {
                Text(footnote)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var title: String {
        if summary.isAggregate {
            return String(localized: "最需要关注：\(summary.accountName)")
        }
        return summary.accountName
    }
}
