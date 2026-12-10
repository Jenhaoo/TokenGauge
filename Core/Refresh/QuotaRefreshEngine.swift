import Foundation

extension Notification.Name {
    /// App Intent 完成刷新并写入持久化后广播，供 App 内的 UsageStore 同步内存状态。
    static let quotaIntentDidRefresh = Notification.Name("com.aiciz.tokengauge.quotaIntentDidRefresh")
}

/// 不依赖 UI 的额度抓取引擎：App 内刷新与 App Intents 共用同一份网络/Keychain 逻辑。
enum QuotaRefreshEngine {
    struct Outcome: Sendable {
        var accountID: UUID
        var fetchedAt: Date
        var result: Result<ProviderFetchResult, UsageError>
    }

    /// 当前写入刷新后凭证应使用的属性组合，与 App 内 iCloud 同步开关保持一致。
    static var credentialProfile: KeychainProfile {
        UserDefaults.standard.bool(forKey: SettingsKeys.iCloudSyncEnabled) ? .synchronized : .localOnly
    }

    /// 抓取单个账号：从 Keychain 读取凭证后请求供应商。
    static func fetch(account: Account) async -> Outcome {
        do {
            guard let credential = try KeychainStore.credential(for: account.id) else {
                throw UsageError(.invalidCredential, String(localized: "钥匙串中没有该账号的凭证，请删除后重新添加"))
            }
            let result = try await ProviderRegistry.adapter(for: account.provider)
                .fetchUsage(account: account, credential: credential)
            return Outcome(accountID: account.id, fetchedAt: .now, result: .success(result))
        } catch let error as UsageError {
            return Outcome(accountID: account.id, fetchedAt: .now, result: .failure(error))
        } catch {
            return Outcome(
                accountID: account.id,
                fetchedAt: .now,
                result: .failure(UsageError(.unavailable, error.localizedDescription))
            )
        }
    }

    /// 把抓取结果合并进快照：失败时保留上一次成功数据，只更新 issue。
    static func snapshot(for outcome: Outcome, existing: UsageSnapshot?) -> UsageSnapshot {
        switch outcome.result {
        case .success(let result):
            return UsageSnapshot(
                accountID: outcome.accountID,
                fetchedAt: outcome.fetchedAt,
                usage: result.usage,
                issue: nil
            )
        case .failure(let error):
            let issue = UsageIssue(kind: error.kind, message: error.message, occurredAt: outcome.fetchedAt)
            if var existing {
                existing.issue = issue
                return existing
            }
            return UsageSnapshot(
                accountID: outcome.accountID,
                fetchedAt: outcome.fetchedAt,
                usage: ProviderUsage(),
                issue: issue
            )
        }
    }
}
