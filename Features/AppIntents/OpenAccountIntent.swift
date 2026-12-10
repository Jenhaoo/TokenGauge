import AppIntents
import Foundation

/// 在 App 内打开指定账号详情：复用小组件同一条深链 `tokengauge://account/<uuid>`。
struct OpenAccountIntent: AppIntent {
    static let title: LocalizedStringResource = "打开 TokenGauge 账号"
    static let description = IntentDescription("在 TokenGauge 中打开指定账号的额度详情。")

    @Parameter(title: "账号")
    var account: QuotaAccountEntity

    func perform() async throws -> some IntentResult & OpensIntent {
        guard let id = account.uuid else { throw QuotaIntentError.accountNotFound }
        return .result(opensIntent: OpenURLIntent(WidgetShared.DeepLink.account(id)))
    }
}
