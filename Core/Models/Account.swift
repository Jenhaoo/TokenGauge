import Foundation

/// 账号的公开配置。秘密凭证只进 Keychain，绝不写进这里。
struct AccountConfiguration: Codable, Hashable, Sendable {
    /// Kimi：china / international；阿里百炼：intl / cn；Z.ai：zai / zhipu / dev。
    var region: String?
    /// Gemini 等供应商用于区分凭证形式。
    var authMode: String?
    /// New API 等自建实例的站点根地址，已规范化、不含 `/v1`。非秘密。
    var baseURL: String?
    /// 自定义站点的模型列表路径，默认 `/models`，拼在 Base URL 后。非秘密。
    var modelListPath: String? = nil

    static let empty = AccountConfiguration()

    var regionTitle: String? {
        switch region {
        case "china": String(localized: "中国站")
        case "international": String(localized: "国际站")
        case "intl": String(localized: "国际站")
        case "cn": String(localized: "中国内地")
        case "zai": "Z.ai"
        case "zhipu": String(localized: "智谱")
        case "dev": String(localized: "智谱 Dev")
        default: nil
        }
    }
}

struct Account: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var provider: ProviderID
    var name: String
    var configuration: AccountConfiguration
    var createdAt: Date

    init(
        id: UUID = UUID(),
        provider: ProviderID,
        name: String,
        configuration: AccountConfiguration = .empty,
        createdAt: Date = .now
    ) {
        self.id = id
        self.provider = provider
        self.name = name
        self.configuration = configuration
        self.createdAt = createdAt
    }
}
