import SwiftUI

/// 一行并列展示账号的所有主要窗口（最多三个），让列表即可看到 5 小时 / 周 / 月。
struct MiniWindowStripView: View {
    let windows: [QuotaWindow]
    let mode: QuotaDisplayMode

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            HStack(alignment: .top, spacing: 10) {
                ForEach(Array(windows.prefix(3))) { window in
                    MiniWindowMetricView(window: window, now: context.date, mode: mode)
                }
            }
        }
    }
}
