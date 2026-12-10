import AppIntents
import SwiftUI
import WidgetKit

/// 控制中心「刷新额度」按钮：直接执行 `RefreshQuotasIntent`，与 Siri/快捷指令共用一套逻辑。
struct RefreshAllControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.aiciz.tokengauge.control.refreshAll") {
            ControlWidgetButton(action: RefreshQuotasIntent()) {
                Label("刷新额度", systemImage: "arrow.clockwise")
            }
            .tint(Theme.brandTint)
        }
        .displayName("刷新额度")
        .description("立即刷新所有账号的额度。")
    }
}
