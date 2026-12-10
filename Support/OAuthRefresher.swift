import Foundation

/// OAuth2 刷新公共逻辑。返回值里只包含新 token，调用方负责写回 Keychain。
enum OAuthRefresher {
    struct Refreshed: Sendable {
        var accessToken: String
        var refreshToken: String?
        var expiresAt: Date?
        var idToken: String?
    }

    static func refresh(
        tokenURL: URL,
        clientID: String,
        refreshToken: String,
        scope: String? = nil,
        bodyFormat: BodyFormat,
        timeout: TimeInterval = 20
    ) async throws -> Refreshed {
        var headers = ["Accept": "application/json"]
        let body: Data
        switch bodyFormat {
        case .json:
            var payload: [String: String] = [
                "grant_type": "refresh_token",
                "refresh_token": refreshToken,
                "client_id": clientID
            ]
            if let scope { payload["scope"] = scope }
            headers["Content-Type"] = "application/json"
            body = ProviderBody.json(payload)
        case .form:
            var pairs: [(String, String)] = [
                ("grant_type", "refresh_token"),
                ("refresh_token", refreshToken),
                ("client_id", clientID)
            ]
            if let scope { pairs.append(("scope", scope)) }
            headers["Content-Type"] = "application/x-www-form-urlencoded"
            body = ProviderBody.form(pairs)
        }

        let response = try await HTTPClient.post(tokenURL, headers: headers, body: body, timeout: timeout)
        guard (200..<300).contains(response.statusCode),
              let object = response.jsonObject as? [String: Any],
              let accessToken = JSONValue.string(object["access_token"])
        else {
            throw UsageError(.invalidCredential, String(localized: "刷新登录凭证失败，请重新导入凭证"))
        }

        let expiresIn = JSONValue.double(object["expires_in"])
        return Refreshed(
            accessToken: accessToken,
            refreshToken: JSONValue.string(object["refresh_token"]),
            expiresAt: expiresIn.map { Date.now.addingTimeInterval($0) },
            idToken: JSONValue.string(object["id_token"])
        )
    }

    enum BodyFormat: Sendable {
        case json
        case form
    }
}
