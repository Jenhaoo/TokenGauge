import Foundation

/// 供应商的额度呈现方式，仅用于标签展示。
enum QuotaStyle: String, Codable, Sendable {
    /// 5 小时 / 每周等窗口配额。
    case windowQuota
    /// 账户余额。
    case balance
    /// 按用量统计，无固定窗口。
    case usage

    var displayName: String {
        switch self {
        case .windowQuota: String(localized: "窗口配额")
        case .balance: String(localized: "余额")
        case .usage: String(localized: "用量")
        }
    }
}

/// 内置供应商与通用自定义站点。原始值进入持久化文件，不要随意改名。
enum ProviderID: String, Codable, CaseIterable, Identifiable, Sendable {
    case claude
    case codex
    case gemini
    case deepseek
    case deepinfra
    case openrouter
    case kimi
    case zai
    case alibaba
    case opencodeGo = "opencode-go"
    case newapi
    case custom

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .claude: "Anthropic Claude"
        case .codex: "OpenAI Codex"
        case .gemini: "Google Gemini"
        case .deepseek: "DeepSeek"
        case .deepinfra: "DeepInfra"
        case .openrouter: "OpenRouter"
        case .kimi: "Kimi (Moonshot)"
        case .zai: "Z.ai / GLM"
        case .alibaba: String(localized: "阿里百炼")
        case .opencodeGo: "OpenCode Go"
        case .newapi: "New API"
        case .custom: String(localized: "自定义站点")
        }
    }

    var shortName: String {
        switch self {
        case .claude: "Claude"
        case .codex: "Codex"
        case .gemini: "Gemini"
        case .deepseek: "DeepSeek"
        case .deepinfra: "DeepInfra"
        case .openrouter: "OpenRouter"
        case .kimi: "Kimi"
        case .zai: "Z.ai"
        case .alibaba: String(localized: "百炼")
        case .opencodeGo: "OpenCode"
        case .newapi: "New API"
        case .custom: String(localized: "自定义")
        }
    }

    /// SF Symbols 名称。刻意使用通用图形，不复制厂商商标。
    var symbolName: String {
        switch self {
        case .claude: "brain.head.profile"
        case .codex: "chevron.left.forwardslash.chevron.right"
        case .gemini: "sparkles"
        case .deepseek: "waveform.path.ecg.rectangle"
        case .deepinfra: "cpu.fill"
        case .openrouter: "arrow.triangle.branch"
        case .kimi: "moon.stars.fill"
        case .zai: "square.grid.2x2.fill"
        case .alibaba: "cloud.fill"
        case .opencodeGo: "square.stack.3d.up.fill"
        case .newapi: "server.rack"
        case .custom: "globe"
        }
    }

    enum CredentialKind: String, Codable, Sendable {
        /// Claude Code / Codex / Gemini CLI 导出的 OAuth 凭证 JSON。
        case oauthJSON
        /// 直接粘贴的 API key 或会话 token。
        case apiKey
    }

    var credentialKind: CredentialKind {
        switch self {
        case .claude, .codex: .oauthJSON
        case .gemini: .oauthJSON
        case .deepseek, .deepinfra, .openrouter, .kimi, .zai, .alibaba, .opencodeGo, .newapi, .custom: .apiKey
        }
    }

    /// 是否支持多账号。v1 全部支持；保留此属性是为了让适配器声明能力。
    var supportsMultipleAccounts: Bool { true }

    var hasBalance: Bool {
        self == .deepseek || self == .deepinfra || self == .openrouter || self == .newapi
    }

    /// 是否支持用自定义 Base URL 指向自建镜像/代理。
    /// Kimi 的用量与模型分属两个主机，订阅类账号的 OAuth 绑定官方端点，均不适用。
    var supportsBaseURLOverride: Bool {
        switch self {
        case .deepseek, .deepinfra, .openrouter, .zai, .alibaba: true
        default: false
        }
    }

    /// 接入类型。新增供应商时由穷尽 switch 强制补全。
    var category: ProviderCategory {
        switch self {
        case .claude, .codex, .gemini, .opencodeGo: .subscription
        case .deepseek, .deepinfra, .kimi, .zai, .alibaba: .apiKey
        case .openrouter, .newapi, .custom: .gateway
        }
    }

    /// 额度呈现方式，与接入类型正交。
    var quotaStyle: QuotaStyle {
        switch self {
        case .claude, .codex, .gemini, .opencodeGo: .windowQuota
        case .deepseek, .deepinfra, .openrouter, .newapi: .balance
        case .kimi, .zai, .alibaba, .custom: .usage
        }
    }

    /// 卡片标签：接入类型 + 额度呈现方式。
    var summary: String {
        "\(category.displayName) · \(quotaStyle.displayName)"
    }
}
