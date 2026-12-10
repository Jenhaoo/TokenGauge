import AppIntents
import Foundation

/// 刷新全部或指定账号的额度；控制中心「刷新额度」按钮复用同一个 intent。
///
/// 控制中心的 App Intent 在小组件扩展进程中执行，无法读取 App 的 Keychain 凭证与本机状态，
/// 因此这里需要拉起 App，让刷新在 App 进程内完成。
struct RefreshQuotasIntent: AppIntent {
    static let title: LocalizedStringResource = "刷新 TokenGauge 额度"
    static let description = IntentDescription("刷新全部账号或指定账号的额度，并更新小组件。")
    static let openAppWhenRun: Bool = true

    @Parameter(title: "账号", description: "不选则刷新全部账号。")
    var account: QuotaAccountEntity?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let service = QuotaIntentService()
        let summary = try await service.refresh(
            accountID: account?.uuid,
            displayMode: QuotaDisplayMode.stored(in: .standard)
        )
        return .result(dialog: IntentDialog(stringLiteral: summary.dialog))
    }
}
