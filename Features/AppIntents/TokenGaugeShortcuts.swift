import AppIntents

/// 为 Siri / 快捷指令 / 聚焦自动注册的中文短语。
struct TokenGaugeShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: QuotaQueryIntent(),
            phrases: [
                "查看 \(.applicationName) 额度",
                "用 \(.applicationName) 查额度"
            ],
            shortTitle: "查看额度",
            systemImageName: "gauge.with.dots.needle.50percent"
        )
        AppShortcut(
            intent: RefreshQuotasIntent(),
            phrases: [
                "刷新 \(.applicationName) 额度",
                "用 \(.applicationName) 刷新额度"
            ],
            shortTitle: "刷新额度",
            systemImageName: "arrow.clockwise"
        )
        AppShortcut(
            intent: OpenAccountIntent(),
            phrases: [
                "在 \(.applicationName) 打开账号"
            ],
            shortTitle: "打开账号",
            systemImageName: "person.crop.circle"
        )
    }

    static var shortcutTileColor: ShortcutTileColor { .red }
}
