import Foundation

/// 从粘贴文本或 JSON 文件解析供应商凭证。
/// 纯函数：不读写 Keychain、不写入文件、不打印凭证内容。
enum CredentialImporter {
    /// 自动识别后的导入草案：供应商、解析结果，以及预填到凭证输入框的文本。
    struct Draft: Equatable, Sendable {
        var provider: ProviderID
        var credential: CredentialRecord
        /// OpenCode 等多供应商文件只抽出 API Key，其余类型保留整份 JSON。
        var credentialText: String
    }

    /// 凭证文件超过 1 MB 时直接拒绝，避免读取异常文件拖慢界面。
    private static let maximumFileSize = 1_000_000

    // MARK: - 指定供应商（粘贴流程）

    static func parse(
        _ text: String,
        provider: ProviderID,
        geminiUsesAPIKey: Bool = false
    ) throws -> CredentialRecord {
        switch provider {
        case .claude:
            return try parseClaudeCode(text)
        case .codex:
            return try parseCodex(text)
        case .gemini:
            if geminiUsesAPIKey {
                return try parseAPIKey(text, provider: .gemini)
            }
            return try parseGemini(text)
        default:
            return try parseAPIKey(text, provider: provider)
        }
    }

    // MARK: - 自动识别（文件 / 打开方式导入）

    /// 按 JSON 结构识别供应商：Claude Code credentials、Codex auth.json、
    /// OpenCode auth.json 与 Gemini oauth_creds.json。
    static func detect(_ text: String) throws -> Draft {
        let object = try jsonObject(text)

        if object["claudeAiOauth"] != nil || object["accessToken"] != nil {
            return Draft(
                provider: .claude,
                credential: try parseClaudeCode(text),
                credentialText: text
            )
        }

        if object["tokens"] is [String: Any]
            || (object["access_token"] != nil && object["account_id"] != nil) {
            return Draft(
                provider: .codex,
                credential: try parseCodex(text),
                credentialText: text
            )
        }

        if let apiKey = openCodeAPIKey(in: object) {
            return Draft(
                provider: .opencodeGo,
                credential: CredentialRecord(kind: .apiKey, apiKey: apiKey),
                credentialText: apiKey
            )
        }

        if object["access_token"] != nil {
            return Draft(
                provider: .gemini,
                credential: try parseGemini(text),
                credentialText: text
            )
        }

        throw UsageError(
            .invalidCredential,
            String(localized: "无法识别凭证文件。支持 Claude Code credentials、Codex auth.json、Gemini oauth_creds.json 与 OpenCode auth.json。")
        )
    }

    /// 只读文件内容，安全作用域资源读取后立即释放；不缓存、不写入原文。
    static func detect(contentsOf fileURL: URL) throws -> Draft {
        let accessing = fileURL.startAccessingSecurityScopedResource()
        defer {
            if accessing { fileURL.stopAccessingSecurityScopedResource() }
        }

        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            throw UsageError(.invalidCredential, String(localized: "无法读取文件：\(error.localizedDescription)"))
        }
        guard data.count <= maximumFileSize else {
            throw UsageError(.invalidCredential, String(localized: "文件过大，请选择小于 1 MB 的凭证 JSON"))
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw UsageError(.invalidCredential, String(localized: "文件不是 UTF-8 文本，请确认选择的是 JSON 凭证文件"))
        }
        return try detect(text)
    }

    // MARK: - 各供应商解析

    static func parseClaudeCode(_ text: String) throws -> CredentialRecord {
        let object = try jsonObject(text)
        let oauth = (object["claudeAiOauth"] as? [String: Any]) ?? object
        guard let accessToken = JSONValue.string(oauth["accessToken"]) else {
            throw UsageError(.invalidCredential, String(localized: "未找到 claudeAiOauth.accessToken，请确认粘贴的是 Claude Code 的凭证文件内容"))
        }
        let expiresAt = JSONValue.double(oauth["expiresAt"]).map {
            Date(timeIntervalSince1970: $0 > 10_000_000_000 ? $0 / 1000 : $0)
        }
        return CredentialRecord(
            kind: .oauthJSON,
            accessToken: accessToken,
            refreshToken: JSONValue.string(oauth["refreshToken"]),
            expiresAt: expiresAt,
            planHint: JSONValue.string(oauth["subscriptionType"])
        )
    }

    static func parseCodex(_ text: String) throws -> CredentialRecord {
        let object = try jsonObject(text)
        let tokens = (object["tokens"] as? [String: Any]) ?? object
        guard let accessToken = JSONValue.string(tokens["access_token"]) else {
            throw UsageError(.invalidCredential, String(localized: "未找到 tokens.access_token，请确认粘贴的是 Codex 的 auth.json 内容"))
        }
        return CredentialRecord(
            kind: .oauthJSON,
            accessToken: accessToken,
            refreshToken: JSONValue.string(tokens["refresh_token"]),
            externalAccountID: JSONValue.string(tokens["account_id"]),
            idToken: JSONValue.string(tokens["id_token"]),
            planHint: nil
        )
    }

    static func parseGemini(_ text: String) throws -> CredentialRecord {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("{") {
            let object = try jsonObject(trimmed)
            guard let accessToken = JSONValue.string(object["access_token"]) else {
                throw UsageError(.invalidCredential, String(localized: "未找到 access_token，请确认粘贴的是 Gemini CLI 的 oauth_creds.json 内容"))
            }
            let expiry = JSONValue.double(object["expiry_date"]).map {
                Date(timeIntervalSince1970: $0 > 10_000_000_000 ? $0 / 1000 : $0)
            }
            return CredentialRecord(
                kind: .oauthJSON,
                accessToken: accessToken,
                refreshToken: JSONValue.string(object["refresh_token"]),
                expiresAt: expiry
            )
        }
        guard !trimmed.isEmpty else {
            throw UsageError(.invalidCredential, String(localized: "请输入 Gemini 凭证或 API Key"))
        }
        return CredentialRecord(kind: .apiKey, apiKey: trimmed)
    }

    static func parseAPIKey(_ text: String, provider: ProviderID) throws -> CredentialRecord {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw UsageError(.invalidCredential, String(localized: "请输入 \(provider.shortName) 的 API Key"))
        }
        return CredentialRecord(kind: .apiKey, apiKey: trimmed)
    }

    // MARK: - 辅助

    /// OpenCode 的 auth.json 以供应商 ID 为键，OpenCode Zen 的密钥在 `key` 字段。
    private static func openCodeAPIKey(in object: [String: Any]) -> String? {
        for (providerID, value) in object where providerID.lowercased().contains("opencode") {
            guard let entry = value as? [String: Any] else { continue }
            if let key = JSONValue.string(entry["key"] ?? entry["apiKey"]) {
                return key
            }
        }
        return nil
    }

    private static func jsonObject(_ text: String) throws -> [String: Any] {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            throw UsageError(.invalidCredential, String(localized: "凭证不是有效的 JSON，请检查是否粘贴完整"))
        }
        return object
    }
}
