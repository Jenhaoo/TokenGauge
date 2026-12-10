import SwiftUI
import WidgetKit

/// 额度实时活动的锁屏与灵动岛配置。状态由系统从 App 进程传入，扩展只负责渲染。
struct QuotaLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: QuotaLiveActivityAttributes.self) { context in
            QuotaLiveActivityLockScreenView(context: context)
                .activityBackgroundTint(Color.black.opacity(0.15))
                .activitySystemActionForegroundColor(Theme.brandTint)
        } dynamicIsland: { context in
            QuotaLiveActivityDynamicIsland(context: context).body
        }
    }
}
