import SwiftUI

/// 无数据或过期时的矩形占位：提示回到 iPhone 刷新，并给出上次同步时间。
struct WatchWidgetUnavailableRectangularView: View {
    let lastSyncedAt: Date?
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(String(localized: "打开 iPhone 刷新"))
                .font(.headline)
                .lineLimit(1)
            if let lastSyncedAt {
                Text(String(localized: "上次同步 \(Format.relative(lastSyncedAt, now: now))"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                Text(String(localized: "尚无同步数据"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// 圆形槽位空间有限，用图标与「刷新」代替整句提示。
struct WatchWidgetUnavailableCircularView: View {
    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: "iphone")
                .font(.system(size: 14))
            Text(String(localized: "刷新"))
                .font(.system(size: 9, weight: .semibold))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "打开 iPhone 刷新"))
    }
}
