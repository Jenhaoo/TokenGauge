import AppIntents
import Foundation
import SwiftUI

/// 查询额度摘要：不传账号时汇总最需要关注的账号，传账号时返回该账号各窗口。
struct QuotaQueryIntent: AppIntent {
    static let title: LocalizedStringResource = "查询 TokenGauge 额度"
    static let description = IntentDescription("查看最需要关注的账号，或指定账号各额度窗口的已用/剩余。")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "账号", description: "不选则汇总最需要关注的账号。")
    var account: QuotaAccountEntity?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        let service = QuotaIntentService()
        let summary = try service.summary(
            accountID: account?.uuid,
            displayMode: QuotaDisplayMode.stored(in: .standard)
        )
        return .result(dialog: IntentDialog(stringLiteral: summary.dialog)) {
            QuotaSnippetView(summary: summary)
        }
    }
}
