import CryptoKit
import Foundation

/// Claude Code 同款浏览器登录：手动复制授权码，不需要 URL scheme 或本地回调监听。
///
/// 流程：
/// 1. `start()` 生成 PKCE 与 state，返回授权 URL；
/// 2. 用 `ASWebAuthenticationSession` 或外部 Safari 打开；
/// 3. 用户在授权页复制 `code#state`，回到 App 粘贴；
/// 4. `exchange(pastedCode:pending:)` 换取 token，返回 `CredentialRecord`。
///
/// 本类型不读写 Keychain、不打印 token；调用方拿到凭证后交给 `UsageStore.addAccount`。
struct ClaudeOAuthLogin: Sendable {
    struct Pending: Sendable {
        let authorizationURL: URL
        let state: String
        let codeVerifier: String
    }

    /// Claude Code 2.1.337 内置的公开 client_id；没有 client_secret。
    static let defaultClientID = "9d1c250a-e61b-44d9-88ed-5944d1962f5e"
    /// Claude Code 使用的授权入口。
    static let defaultAuthorizeURL = URL(string: "https://platform.claude.com/oauth/authorize")!
    static let defaultTokenURL = URL(string: "https://platform.claude.com/v1/oauth/token")!
    /// 手动回调页展示 `code#state`，不重定向回 App。
    static let defaultRedirectURI = "https://platform.claude.com/oauth/code/callback"
    static let defaultScope = "user:profile user:inference user:sessions:claude_code"

    let clientID: String
    let authorizeURL: URL
    let tokenURL: URL
    let redirectURI: String
    let scope: String

    init(
        clientID: String = Self.defaultClientID,
        authorizeURL: URL = Self.defaultAuthorizeURL,
        tokenURL: URL = Self.defaultTokenURL,
        redirectURI: String = Self.defaultRedirectURI,
        scope: String = Self.defaultScope
    ) {
        self.clientID = clientID
        self.authorizeURL = authorizeURL
        self.tokenURL = tokenURL
        self.redirectURI = redirectURI
        self.scope = scope
    }

    /// 生成一次登录所需的 PKCE、state 与授权 URL。
    func start() throws -> Pending {
        let codeVerifier = Self.randomBase64URL(byteCount: 32)
        let state = Self.randomBase64URL(byteCount: 32)
        var components = URLComponents(url: authorizeURL, resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "code", value: "true"),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "scope", value: scope),
            URLQueryItem(name: "code_challenge", value: Self.codeChallenge(for: codeVerifier)),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state)
        ]
        guard let authorizationURL = components?.url else {
            throw UsageError(.unavailable, String(localized: "无法生成 Claude 登录地址"))
        }
        return Pending(
            authorizationURL: authorizationURL,
            state: state,
            codeVerifier: codeVerifier
        )
    }

    /// 用授权页展示的 `code#state` 换取 token。凭证只返回给调用方，不落盘、不打印。
    func exchange(
        pastedCode: String,
        pending: Pending,
        now: Date = .now
    ) async throws -> CredentialRecord {
        let code = try Self.authorizationCode(from: pastedCode, pending: pending)
        let payload: [String: String] = [
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": redirectURI,
            "client_id": clientID,
            "code_verifier": pending.codeVerifier,
            "state": pending.state
        ]
        let body: Data
        do {
            body = try JSONSerialization.data(withJSONObject: payload)
        } catch {
            throw UsageError(.parsing, String(localized: "无法生成 Claude 登录请求"))
        }

        let response = try await HTTPClient.post(
            tokenURL,
            headers: [
                "Accept": "application/json",
                "Content-Type": "application/json"
            ],
            body: body,
            timeout: 30
        )
        switch response.statusCode {
        case 200:
            break
        case 400, 401, 403:
            throw UsageError(.invalidCredential, String(localized: "授权码无效或已过期，请重新登录"))
        case 429:
            throw UsageError(.rateLimited, String(localized: "登录请求过于频繁，请稍后重试"))
        default:
            throw UsageError(.unavailable, String(localized: "Claude 登录失败（HTTP \(response.statusCode)）"))
        }
        guard let object = response.jsonObject as? [String: Any] else {
            throw UsageError(.parsing, String(localized: "Claude 登录服务返回了无法解析的数据"))
        }
        return try Self.credential(fromTokenResponse: object, now: now)
    }

    // MARK: - 纯函数（可单测）

    /// 授权页展示的是 `code#state`；必须校验 state，避免把别的登录尝试的 code 混进来。
    static func authorizationCode(from pasted: String, pending: Pending) throws -> String {
        let trimmed = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw UsageError(.invalidCredential, String(localized: "请粘贴授权页显示的授权码"))
        }
        if trimmed.lowercased().hasPrefix("http://") || trimmed.lowercased().hasPrefix("https://") {
            throw UsageError(.invalidCredential, String(localized: "请粘贴页面显示的授权码，而不是网址"))
        }
        let parts = trimmed.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else {
            throw UsageError(.invalidCredential, String(localized: "授权码格式不完整，请复制包含 # 的完整内容"))
        }
        let code = String(parts[0]).trimmingCharacters(in: .whitespaces)
        let state = String(parts[1]).trimmingCharacters(in: .whitespaces)
        guard !code.isEmpty, !state.isEmpty else {
            throw UsageError(.invalidCredential, String(localized: "授权码格式不完整，请复制包含 # 的完整内容"))
        }
        guard state == pending.state else {
            throw UsageError(.invalidCredential, String(localized: "授权码与本次登录不匹配，请重新登录"))
        }
        return code
    }

    static func credential(fromTokenResponse object: [String: Any], now: Date) throws -> CredentialRecord {
        guard let accessToken = JSONValue.string(object["access_token"]) else {
            throw UsageError(.parsing, String(localized: "Claude 登录响应缺少 access_token"))
        }
        let expiresIn = JSONValue.double(object["expires_in"])
        return CredentialRecord(
            kind: .oauthJSON,
            accessToken: accessToken,
            refreshToken: JSONValue.string(object["refresh_token"]),
            expiresAt: expiresIn.map { now.addingTimeInterval($0) }
        )
    }

    /// RFC 7636 S256：BASE64URL(SHA256(verifier))。
    static func codeChallenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return base64URL(Data(digest))
    }

    private static func randomBase64URL(byteCount: Int) -> String {
        base64URL(Data((0..<byteCount).map { _ in UInt8.random(in: .min ... .max) }))
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
