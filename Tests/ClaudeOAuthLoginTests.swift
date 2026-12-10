import XCTest
@testable import TokenGauge

final class ClaudeOAuthLoginTests: XCTestCase {
    private let login = ClaudeOAuthLogin()

    func testStartBuildsExpectedAuthorizationRequest() throws {
        let pending = try login.start()
        let components = try XCTUnwrap(
            URLComponents(url: pending.authorizationURL, resolvingAgainstBaseURL: false)
        )
        XCTAssertEqual(components.scheme, "https")
        XCTAssertEqual(components.host, "platform.claude.com")
        XCTAssertEqual(components.path, "/oauth/authorize")

        let items = Dictionary(
            (components.queryItems ?? []).map { ($0.name, $0.value ?? "") },
            uniquingKeysWith: { $1 }
        )
        XCTAssertEqual(items["code"], "true")
        XCTAssertEqual(items["client_id"], ClaudeOAuthLogin.defaultClientID)
        XCTAssertEqual(items["response_type"], "code")
        XCTAssertEqual(items["redirect_uri"], ClaudeOAuthLogin.defaultRedirectURI)
        XCTAssertEqual(items["scope"], ClaudeOAuthLogin.defaultScope)
        XCTAssertEqual(items["code_challenge"], ClaudeOAuthLogin.codeChallenge(for: pending.codeVerifier))
        XCTAssertEqual(items["code_challenge_method"], "S256")
        XCTAssertEqual(items["state"], pending.state)

        XCTAssertEqual(pending.codeVerifier.count, 43)
        XCTAssertEqual(pending.state.count, 43)
        XCTAssertTrue(pending.codeVerifier.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" })
    }

    func testStartGeneratesFreshValues() throws {
        let first = try login.start()
        let second = try login.start()
        XCTAssertNotEqual(first.codeVerifier, second.codeVerifier)
        XCTAssertNotEqual(first.state, second.state)
    }

    func testCodeChallengeMatchesRFC7636Vector() {
        let verifier = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
        XCTAssertEqual(
            ClaudeOAuthLogin.codeChallenge(for: verifier),
            "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"
        )
    }

    func testParsesManualCodeWithState() throws {
        let pending = try login.start()

        let code = try ClaudeOAuthLogin.authorizationCode(
            from: "  abc123#\(pending.state)\n",
            pending: pending
        )

        XCTAssertEqual(code, "abc123")
    }

    func testRejectsCodeWithoutState() throws {
        let pending = try login.start()

        XCTAssertThrowsError(try ClaudeOAuthLogin.authorizationCode(from: "abc123", pending: pending)) { error in
            XCTAssertTrue(error.localizedDescription.contains("#"))
        }
    }

    func testRejectsStateMismatch() {
        let pending = ClaudeOAuthLogin.Pending(
            authorizationURL: URL(string: "https://platform.claude.com/oauth/authorize")!,
            state: "expected",
            codeVerifier: "verifier"
        )

        XCTAssertThrowsError(
            try ClaudeOAuthLogin.authorizationCode(from: "abc123#other", pending: pending)
        ) { error in
            XCTAssertTrue(error.localizedDescription.contains("不匹配"))
        }
    }

    func testRejectsWebAddressInsteadOfCode() throws {
        let pending = try login.start()

        XCTAssertThrowsError(
            try ClaudeOAuthLogin.authorizationCode(
                from: "https://platform.claude.com/oauth/code/callback?code=abc",
                pending: pending
            )
        ) { error in
            XCTAssertTrue(error.localizedDescription.contains("网址"))
        }
    }

    func testBuildsCredentialFromTokenResponse() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let credential = try ClaudeOAuthLogin.credential(
            fromTokenResponse: [
                "access_token": "sk-ant-oat01-access",
                "refresh_token": "sk-ant-ort01-refresh",
                "expires_in": 28_800,
                "scope": ClaudeOAuthLogin.defaultScope
            ],
            now: now
        )

        XCTAssertEqual(credential.kind, .oauthJSON)
        XCTAssertEqual(credential.accessToken, "sk-ant-oat01-access")
        XCTAssertEqual(credential.refreshToken, "sk-ant-ort01-refresh")
        XCTAssertEqual(credential.expiresAt, now.addingTimeInterval(28_800))
    }

    func testCredentialWithoutExpiresInHasNoExpiry() throws {
        let credential = try ClaudeOAuthLogin.credential(
            fromTokenResponse: [
                "access_token": "sk-ant-oat01-access",
                "refresh_token": "sk-ant-ort01-refresh"
            ],
            now: .now
        )

        XCTAssertNil(credential.expiresAt)
    }

    func testRejectsTokenResponseWithoutAccessToken() {
        XCTAssertThrowsError(
            try ClaudeOAuthLogin.credential(
                fromTokenResponse: ["refresh_token": "only-refresh"],
                now: .now
            )
        ) { error in
            XCTAssertTrue(error.localizedDescription.contains("access_token"))
        }
    }
}
