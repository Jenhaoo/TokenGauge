import XCTest
@testable import TokenGauge

final class CodexDeviceLoginTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testStartRequestsUserCodeAndParsesPending() async throws {
        let json = """
        {"device_auth_id":"deviceauth_abc","user_code":"ABCD-EFGHI","interval":"5","expires_at":1800000300}
        """
        let stub = StubTransport([response(200, json)])
        let login = CodexDeviceLogin(transport: stub.transport)

        let pending = try await login.start(now: now)

        let captured = await stub.firstRequest()
        let request = try XCTUnwrap(captured)
        XCTAssertEqual(request.url, CodexDeviceLogin.defaultUserCodeURL)
        XCTAssertEqual(request.headers["Content-Type"], "application/json")
        XCTAssertEqual(request.headers["Accept"], "application/json")
        let body = try XCTUnwrap(
            JSONSerialization.jsonObject(with: request.body) as? [String: Any]
        )
        XCTAssertEqual(body["client_id"] as? String, CodexDeviceLogin.defaultClientID)

        XCTAssertEqual(pending.deviceAuthID, "deviceauth_abc")
        XCTAssertEqual(pending.userCode, "ABCD-EFGHI")
        XCTAssertEqual(pending.interval, 5)
        XCTAssertEqual(pending.expiresAt, now.addingTimeInterval(300))
    }

    func testPendingCapsExpiryAtFifteenMinutes() throws {
        let pending = try CodexDeviceLogin.pending(
            fromUserCodeResponse: [
                "device_auth_id": "deviceauth_abc",
                "user_code": "ABCD-EFGHI",
                "interval": 1,
                "expires_at": now.addingTimeInterval(3_600)
            ],
            now: now
        )
        XCTAssertEqual(pending.expiresAt, now.addingTimeInterval(CodexDeviceLogin.defaultPollingLimit))
    }

    func testPendingDefaultsIntervalWhenMissing() throws {
        let pending = try CodexDeviceLogin.pending(
            fromUserCodeResponse: [
                "device_auth_id": "deviceauth_abc",
                "user_code": "ABCD-EFGHI"
            ],
            now: now
        )
        XCTAssertEqual(pending.interval, 5)
        XCTAssertEqual(pending.expiresAt, now.addingTimeInterval(CodexDeviceLogin.defaultPollingLimit))
    }

    func testPendingRejectsResponseWithoutUserCode() {
        XCTAssertThrowsError(
            try CodexDeviceLogin.pending(
                fromUserCodeResponse: ["device_auth_id": "deviceauth_abc"],
                now: now
            )
        ) { error in
            XCTAssertTrue(error.localizedDescription.contains("登录码"))
        }
    }

    func testPollTreats403AsPendingThenReturnsAuthorization() async throws {
        let now = self.now
        let stub = StubTransport([
            response(403, ""),
            response(
                200,
                #"{"authorization_code":"ac_123","code_challenge":"challenge","code_verifier":"ver_456"}"#
            )
        ])
        let login = CodexDeviceLogin(transport: stub.transport)
        let pending = CodexDeviceLogin.Pending(
            deviceAuthID: "deviceauth_abc",
            userCode: "ABCD-EFGHI",
            interval: 5,
            expiresAt: now.addingTimeInterval(900)
        )

        let authorization = try await login.poll(
            pending: pending,
            now: { now },
            sleep: { _ in }
        )

        XCTAssertEqual(authorization, CodexDeviceLogin.Authorization(code: "ac_123", codeVerifier: "ver_456"))
        let count = await stub.requestCount
        XCTAssertEqual(count, 2)
        let captured = await stub.firstRequest()
        let first = try XCTUnwrap(captured)
        XCTAssertEqual(first.url, CodexDeviceLogin.defaultPollURL)
        let body = try XCTUnwrap(
            JSONSerialization.jsonObject(with: first.body) as? [String: Any]
        )
        XCTAssertEqual(body["device_auth_id"] as? String, "deviceauth_abc")
        XCTAssertEqual(body["user_code"] as? String, "ABCD-EFGHI")
    }

    func testPollStopsWhenCodeExpires() async {
        let now = self.now
        let pending = CodexDeviceLogin.Pending(
            deviceAuthID: "deviceauth_abc",
            userCode: "ABCD-EFGHI",
            interval: 5,
            expiresAt: now
        )
        let login = CodexDeviceLogin(transport: StubTransport([response(403, "")]).transport)

        do {
            _ = try await login.poll(pending: pending, now: { now }, sleep: { _ in })
            XCTFail("过期的登录码不应继续轮询")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("过期"))
        }
    }

    func testPollRejectsUnknownUserCode() async {
        let now = self.now
        let pending = CodexDeviceLogin.Pending(
            deviceAuthID: "deviceauth_abc",
            userCode: "ABCD-EFGHI",
            interval: 5,
            expiresAt: now.addingTimeInterval(900)
        )
        let login = CodexDeviceLogin(transport: StubTransport([response(400, "")]).transport)

        do {
            _ = try await login.poll(pending: pending, now: { now }, sleep: { _ in })
            XCTFail("400 应作为错误返回")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("登录码"))
        }
    }

    func testExchangeSendsExpectedFormParameters() async throws {
        let stub = StubTransport([
            response(200, #"{"access_token":"at","refresh_token":"rt","id_token":"id"}"#)
        ])
        let login = CodexDeviceLogin(transport: stub.transport)

        _ = try await login.exchange(
            CodexDeviceLogin.Authorization(code: "ac_123", codeVerifier: "ver_456"),
            now: now
        )

        let captured = await stub.firstRequest()
        let request = try XCTUnwrap(captured)
        XCTAssertEqual(request.url, CodexDeviceLogin.defaultTokenURL)
        XCTAssertEqual(request.headers["Content-Type"], "application/x-www-form-urlencoded")
        let text = String(decoding: request.body, as: UTF8.self)
        let components = try XCTUnwrap(URLComponents(string: "https://example.com?\(text)"))
        let items = Dictionary(
            (components.queryItems ?? []).map { ($0.name, $0.value ?? "") },
            uniquingKeysWith: { $1 }
        )
        XCTAssertEqual(items["grant_type"], "authorization_code")
        XCTAssertEqual(items["client_id"], CodexDeviceLogin.defaultClientID)
        XCTAssertEqual(items["code"], "ac_123")
        XCTAssertEqual(items["redirect_uri"], CodexDeviceLogin.defaultRedirectURI)
        XCTAssertEqual(items["code_verifier"], "ver_456")
    }

    func testCredentialReadsAccountIDFromIDToken() throws {
        let idToken = makeJWT(payload: [
            "https://api.openai.com/auth": [
                "chatgpt_account_id": "acct_123",
                "chatgpt_plan_type": "plus"
            ]
        ])
        let credential = try CodexDeviceLogin.credential(
            fromTokenResponse: [
                "access_token": "at",
                "refresh_token": "rt",
                "id_token": idToken,
                "expires_in": 3_600
            ],
            now: now
        )

        XCTAssertEqual(credential.kind, .oauthJSON)
        XCTAssertEqual(credential.accessToken, "at")
        XCTAssertEqual(credential.refreshToken, "rt")
        XCTAssertEqual(credential.idToken, idToken)
        XCTAssertEqual(credential.externalAccountID, "acct_123")
        XCTAssertNil(credential.planHint)
        XCTAssertEqual(credential.expiresAt, now.addingTimeInterval(3_600))
    }

    func testCredentialWithoutIDTokenHasNoAccountID() throws {
        let credential = try CodexDeviceLogin.credential(
            fromTokenResponse: ["access_token": "at"],
            now: now
        )
        XCTAssertNil(credential.externalAccountID)
        XCTAssertNil(credential.idToken)
        XCTAssertNil(credential.expiresAt)
    }

    func testCredentialRejectsResponseWithoutAccessToken() {
        XCTAssertThrowsError(
            try CodexDeviceLogin.credential(fromTokenResponse: ["refresh_token": "rt"], now: now)
        ) { error in
            XCTAssertTrue(error.localizedDescription.contains("access_token"))
        }
    }

    func testJWTClaimsParsingIgnoresMalformedToken() {
        XCTAssertNil(CodexDeviceLogin.accountID(fromIDToken: "not-a-jwt"))
        XCTAssertNil(CodexDeviceLogin.accountID(fromIDToken: nil))
        XCTAssertNil(CodexDeviceLogin.accountID(fromIDToken: "a.%%%.c"))
    }

    // MARK: - 工具

    private func response(_ status: Int, _ json: String) -> HTTPResponse {
        HTTPResponse(data: Data(json.utf8), statusCode: status, headers: [:])
    }

    private func makeJWT(payload: [String: Any]) -> String {
        let header = #"{"alg":"none","typ":"JWT"}"#
        let payloadData = try! JSONSerialization.data(withJSONObject: payload)
        return [header, String(decoding: payloadData, as: UTF8.self), "signature"]
            .map(base64URL)
            .joined(separator: ".")
    }

    private func base64URL(_ value: String) -> String {
        Data(value.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

private actor StubTransport {
    private var responses: [HTTPResponse]
    private var requests: [(url: URL, headers: [String: String], body: Data)] = []

    init(_ responses: [HTTPResponse]) {
        self.responses = responses
    }

    var requestCount: Int { requests.count }

    func firstRequest() -> (url: URL, headers: [String: String], body: Data)? {
        requests.first
    }

    func next(url: URL, headers: [String: String], body: Data) -> HTTPResponse {
        requests.append((url, headers, body))
        guard !responses.isEmpty else {
            return HTTPResponse(data: Data(), statusCode: 500, headers: [:])
        }
        return responses.removeFirst()
    }

    nonisolated var transport: CodexDeviceLogin.Transport {
        { url, headers, body in
            await self.next(url: url, headers: headers, body: body)
        }
    }
}
