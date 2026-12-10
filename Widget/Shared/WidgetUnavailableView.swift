import SwiftUI

/// 快照缺失、过期或没有账号时的统一提示，避免显示误导性的 0%。
struct WidgetUnavailableView: View {
    var compact = false

    var body: some View {
        if compact {
            Text(String(localized: "打开 TokenGauge 刷新数据"))
                .font(.system(size: 9))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
                .lineLimit(3)
                .accessibilityLabel(String(localized: "打开 TokenGauge 刷新数据"))
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: "arrow.clockwise")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                Text(String(localized: "打开 TokenGauge 刷新数据"))
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(16)
            .accessibilityElement(children: .combine)
        }
    }
}
