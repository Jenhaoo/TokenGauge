import AppIntents
import SwiftUI
import WidgetKit

/// 控制中心「打开 TokenGauge」按钮：点击后通过深链打开 App 仪表盘。
struct OpenTokenGaugeControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.aiciz.tokengauge.control.open") {
            ControlWidgetButton(action: OpenURLIntent(WidgetShared.DeepLink.dashboard)) {
                Label("打开 TokenGauge", systemImage: "gauge.with.dots.needle.50percent")
            }
            .tint(Theme.brandTint)
        }
        .displayName("打开 TokenGauge")
        .description("打开 TokenGauge 仪表盘。")
    }
}
