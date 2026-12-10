import AppIntents
import Foundation

/// Siri / 快捷指令 / 聚焦里可选的 TokenGauge 账号。
struct QuotaAccountEntity: AppEntity, Identifiable, Hashable, Sendable {
    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "TokenGauge 账号")
    }

    static var defaultQuery: QuotaAccountQuery { QuotaAccountQuery() }

    /// 账号 UUID 字符串，作为 AppEntity 的稳定标识。
    let id: String
    let name: String
    let providerName: String
    let systemImageName: String

    init(account: Account) {
        id = account.id.uuidString
        name = account.name
        providerName = account.provider.displayName
        systemImageName = account.provider.symbolName
    }

    var uuid: UUID? {
        UUID(uuidString: id)
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(providerName)",
            image: .init(systemName: systemImageName)
        )
    }
}

/// 从本地持久化的账号列表解析实体；不依赖 UI 是否已打开。
struct QuotaAccountQuery: EntityQuery {
    private var service: QuotaIntentService { QuotaIntentService() }

    func entities(for identifiers: [QuotaAccountEntity.ID]) async throws -> [QuotaAccountEntity] {
        let wanted = Set(identifiers)
        return service.accounts()
            .map(QuotaAccountEntity.init(account:))
            .filter { wanted.contains($0.id) }
    }

    func suggestedEntities() async throws -> [QuotaAccountEntity] {
        service.accounts().map(QuotaAccountEntity.init(account:))
    }

    func defaultResult() async -> QuotaAccountEntity? {
        try? await suggestedEntities().first
    }
}
