import Foundation

/// Codex CLI 同款设备码登录：App 内展示用户码并轮询，用户在浏览器完成授权。
///
/// 流程：
/// 1. `start()` 请求 `device_auth_id` 与 `user_code`；
/// 2. 用户打开验证页输入用户码；
/// 3. `poll(pending:)` 按 interval 轮询，未批准时返回 403/404；
/// 4. 批准后拿到服务端下发的 PKCE，`exchange(_:)` 换取 token。
///
/// 本类型不读写 Keychain、不打印 token；调用方拿到凭证后交给 `UsageStore.addAccount`。
struct CodexDeviceLogin: Sendable {
    struct Pending: Sendable, Equatable {
        let deviceAuthID: String
        let userCode: String
        let interval: TimeInterval
        let expiresAt: Date
    }

    /// 服务端在批准后下发的 PKCE 参数。
    struct Authorization: Sendable, Equatable {
        let code: String
        let codeVerifier: String
    }

    /// 便于单测替换的 HTTP 传输；生产环境走 `HTTPClient`。
    typealias Transport = @Sendable (URL, [String: String], Data) async throws -> HTTPResponse

    /// Codex CLI 内置的公开 client_id；没有 client_secret。
    static let defaultClientID = "app_EMoamEEZ73f0CkXaXp7hrann"
    static let defaultUserCodeURL = URL(string: "https://auth.openai.com/api/accounts/deviceauth/usercode")!
    static let defaultPollURL = URL(string: "https://auth.openai.com/api/accounts/deviceauth/token")!
    static let defaultTokenURL = URL(string: "https://auth.openai.com/oauth/token")!
    static let defaultVerificationURL = URL(string: "https://auth.openai.com/codex/device")!
    static let defaultRedirectURI = "https://auth.openai.com/deviceauth/callback"
    /// 无论服务端是否给出更晚的过期时间，最多轮询 15 分钟。
    static let defaultPollingLimit: TimeInterval = 15 * 60

    static let liveTransport: Transport = { url, headers, body in
        try await HTTPClient.post(url, headers: headers, body: body, timeout: 30)
    }

    let clientID: String
    let userCodeURL: URL
    let pollURL: URL
    let tokenURL: URL
    let verificationURL: URL
    let redirectURI: String
    let transport: Transport

    init(
        clientID: String = Self.defaultClientID,
        userCodeURL: URL = Self.defaultUserCodeURL,
        pollURL: URL = Self.defaultPollURL,
        tokenURL: URL = Self.defaultTokenURL,
        verificationURL: URL = Self.defaultVerificationURL,
        redirectURI: String = Self.defaultRedirectURI,
        transport: @escaping Transport = Self.liveTransport
    ) {
        self.clientID = clientID
        self.userCodeURL = userCodeURL
        self.pollURL = pollURL
        self.tokenURL = tokenURL
        self.verificationURL = verificationURL
        self.redirectURI = redirectURI
        self.transport = transport
    }

    /// 请求一次性用户码。返回后即可展示并在后台轮询。
    func start(now: Date = .now) async throws -> Pending {
        let body = ProviderBody.json(["client_id": clientID])
        let response = try await transport(userCodeURL, Self.jsonHeaders, body)
        switch response.statusCode {
        case 200:
            break
        case 404:
            throw UsageError(.unavailable, String(localized: "当前账号或工作区未启用设备码登录，请改用粘贴 auth.json"))
        case 403:
            throw UsageError(.unavailable, String(localized: "登录服务拒绝了请求，请稍后重试"))
        case 429:
            throw UsageError(.rateLimited, String(localized: "请求过于频繁，请稍后重试"))
        default:
            throw UsageError(.unavailable, String(localized: "无法获取 Codex 登录码（HTTP \(response.statusCode)）"))
        }
        guard let object = response.jsonObject as? [String: Any] else {
            throw UsageError(.parsing, String(localized: "Codex 登录服务返回了无法解析的数据"))
        }
        return try Self.pending(fromUserCodeResponse: object, now: now)
    }

    /// 按 interval 轮询直到用户批准、过期或取消。403/404 表示尚未批准。
    func poll(
        pending: Pending,
        now: @Sendable () -> Date = { .now },
        sleep: @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }
    ) async throws -> Authorization {
        let body = ProviderBody.json([
            "device_auth_id": pending.deviceAuthID,
            "user_code": pending.userCode
        ])
        while true {
            try Task.checkCancellation()
            guard now() < pending.expiresAt else {
                throw UsageError(.invalidCredential, String(localized: "登录码已过期，请重新获取"))
            }

            let response = try await transport(pollURL, Self.jsonHeaders, body)
            switch response.statusCode {
            case 200:
                guard let object = response.jsonObject as? [String: Any],
                      let code = JSONValue.string(object["authorization_code"]),
                      let codeVerifier = JSONValue.string(object["code_verifier"])
                else {
                    throw UsageError(.parsing, String(localized: "Codex 登录服务返回了无法解析的授权数据"))
                }
                return Authorization(code: code, codeVerifier: codeVerifier)
            case 403, 404:
                break
            case 400:
                throw UsageError(.invalidCredential, String(localized: "登录码无效或已过期，请重新获取"))
            case 429:
                throw UsageError(.rateLimited, String(localized: "登录请求过于频繁，请稍后重试"))
            case 500...599:
                throw UsageError(.unavailable, String(localized: "Codex 登录服务暂时不可用（HTTP \(response.statusCode)）"))
            default:
                throw UsageError(.unavailable, String(localized: "Codex 登录失败（HTTP \(response.statusCode)）"))
            }

            try await sleep(pending.interval)
        }
    }

    /// 用服务端下发的 PKCE 把授权码换成 token。凭证只返回给调用方，不落盘、不打印。
    func exchange(_ authorization: Authorization, now: Date = .now) async throws -> CredentialRecord {
        let pairs = Self.tokenRequestPairs(
            code: authorization.code,
            codeVerifier: authorization.codeVerifier,
            clientID: clientID,
            redirectURI: redirectURI
        )
        let response = try await transport(
            tokenURL,
            [
                "Accept": "application/json",
                "Content-Type": "application/x-www-form-urlencoded"
            ],
            ProviderBody.form(pairs)
        )
        switch response.statusCode {
        case 200:
            break
        case 400, 401, 403:
            throw UsageError(.invalidCredential, String(localized: "授权码无效或已过期，请重新登录"))
        case 429:
            throw UsageError(.rateLimited, String(localized: "登录请求过于频繁，请稍后重试"))
        default:
            throw UsageError(.unavailable, String(localized: "Codex 登录失败（HTTP \(response.statusCode)）"))
        }
        guard let object = response.jsonObject as? [String: Any] else {
            throw UsageError(.parsing, String(localized: "Codex 登录服务返回了无法解析的数据"))
        }
        return try Self.credential(fromTokenResponse: object, now: now)
    }

    // MARK: - 纯函数（可单测）

    static func pending(fromUserCodeResponse object: [String: Any], now: Date) throws -> Pending {
        guard let deviceAuthID = JSONValue.string(object["device_auth_id"]),
              let userCode = JSONValue.string(object["user_code"])
        else {
            throw UsageError(.parsing, String(localized: "Codex 登录服务返回了无法解析的登录码"))
        }
        let interval = max(1, JSONValue.double(object["interval"]) ?? 5)
        let limit = now.addingTimeInterval(defaultPollingLimit)
        let serverExpiry = DateParsing.iso8601(object["expires_at"]) ?? DateParsing.epoch(object["expires_at"])
        return Pending(
            deviceAuthID: deviceAuthID,
            userCode: userCode,
            interval: interval,
            expiresAt: min(serverExpiry ?? limit, limit)
        )
    }

    static func tokenRequestPairs(
        code: String,
        codeVerifier: String,
        clientID: String,
        redirectURI: String
    ) -> [(String, String)] {
        [
            ("grant_type", "authorization_code"),
            ("client_id", clientID),
            ("code", code),
            ("redirect_uri", redirectURI),
            ("code_verifier", codeVerifier)
        ]
    }

    static func credential(fromTokenResponse object: [String: Any], now: Date) throws -> CredentialRecord {
        guard let accessToken = JSONValue.string(object["access_token"]) else {
            throw UsageError(.parsing, String(localized: "Codex 登录响应缺少 access_token"))
        }
        let idToken = JSONValue.string(object["id_token"])
        let expiresIn = JSONValue.double(object["expires_in"])
        return CredentialRecord(
            kind: .oauthJSON,
            accessToken: accessToken,
            refreshToken: JSONValue.string(object["refresh_token"]),
            expiresAt: expiresIn.map { now.addingTimeInterval($0) },
            externalAccountID: accountID(fromIDToken: idToken),
            idToken: idToken
        )
    }

    /// ChatGPT account id 藏在 id_token 的 `https://api.openai.com/auth` claim 里。
    static func accountID(fromIDToken idToken: String?) -> String? {
        guard let idToken, let payload = jwtPayload(idToken) else { return nil }
        let auth = payload["https://api.openai.com/auth"] as? [String: Any]
        return JSONValue.string(auth?["chatgpt_account_id"])
    }

    static func jwtPayload(_ token: String) -> [String: Any]? {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2, let data = base64URLDecode(String(parts[1])) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private static let jsonHeaders = [
        "Accept": "application/json",
        "Content-Type": "application/json"
    ]

    private static func base64URLDecode(_ value: String) -> Data? {
        var base64 = value
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }
        return Data(base64Encoded: base64)
    }
}
