import Foundation

enum ProviderRegistry {
    private static let adapters: [ProviderID: any ProviderAdapter] = {
        let all: [any ProviderAdapter] = [
            ClaudeAdapter(),
            CodexAdapter(),
            GeminiAdapter(),
            DeepSeekAdapter(),
            DeepInfraAdapter(),
            OpenRouterAdapter(),
            KimiAdapter(),
            ZAIAdapter(),
            AlibabaAdapter(),
            OpenCodeGoAdapter(),
            NewAPIAdapter(),
            CustomAdapter()
        ]
        return Dictionary(uniqueKeysWithValues: all.map { ($0.provider, $0) })
    }()

    static func adapter(for provider: ProviderID) -> any ProviderAdapter {
        guard let adapter = adapters[provider] else {
            preconditionFailure("未注册的供应商：\(provider.rawValue)")
        }
        return adapter
    }
}
