import XCTest
@testable import TokenGauge

final class CredentialImporterTests: XCTestCase {
    // MARK: - 自动识别

    func testDetectsClaudeCredentials() throws {
        let text = """
        {
          "claudeAiOauth": {
            "accessToken": "sk-ant-oat01-access",
            "refreshToken": "sk-ant-ort01-refresh",
            "expiresAt": 1800000000000,
            "subscriptionType": "max"
          }
        }
        """

        let draft = try CredentialImporter.detect(text)

        XCTAssertEqual(draft.provider, .claude)
        XCTAssertEqual(draft.credential.kind, .oauthJSON)
        XCTAssertEqual(draft.credential.accessToken, "sk-ant-oat01-access")
        XCTAssertEqual(draft.credential.refreshToken, "sk-ant-ort01-refresh")
        XCTAssertEqual(draft.credential.expiresAt, Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertEqual(draft.credential.planHint, "max")
        XCTAssertEqual(draft.credentialText, text)
    }

    func testDetectsLegacyClaudeTokenAtTopLevel() throws {
        let text = #"{"accessToken":"sk-ant-oat01-legacy","refreshToken":"r"}"#

        let draft = try CredentialImporter.detect(text)

        XCTAssertEqual(draft.provider, .claude)
        XCTAssertEqual(draft.credential.accessToken, "sk-ant-oat01-legacy")
    }

    func testDetectsCodexAuthJSON() throws {
        let text = """
        {
          "OPENAI_API_KEY": null,
          "tokens": {
            "id_token": "id-token",
            "access_token": "access-token",
            "refresh_token": "refresh-token",
            "account_id": "account-123"
          },
          "last_refresh": "2026-12-01T00:00:00Z"
        }
        """

        let draft = try CredentialImporter.detect(text)

        XCTAssertEqual(draft.provider, .codex)
        XCTAssertEqual(draft.credential.accessToken, "access-token")
        XCTAssertEqual(draft.credential.refreshToken, "refresh-token")
        XCTAssertEqual(draft.credential.externalAccountID, "account-123")
        XCTAssertEqual(draft.credential.idToken, "id-token")
        XCTAssertEqual(draft.credentialText, text)
    }

    func testDetectsCodexTopLevelTokenWithAccountID() throws {
        let text = #"{"access_token":"a","refresh_token":"r","account_id":"acct"}"#

        let draft = try CredentialImporter.detect(text)

        XCTAssertEqual(draft.provider, .codex)
        XCTAssertEqual(draft.credential.externalAccountID, "acct")
    }

    func testDetectsGeminiOAuthCredentials() throws {
        let text = """
        {
          "access_token": "ya29.access",
          "refresh_token": "1//refresh",
          "scope": "https://www.googleapis.com/auth/cloud-platform",
          "token_type": "Bearer",
          "expiry_date": 1800000000000
        }
        """

        let draft = try CredentialImporter.detect(text)

        XCTAssertEqual(draft.provider, .gemini)
        XCTAssertEqual(draft.credential.accessToken, "ya29.access")
        XCTAssertEqual(draft.credential.refreshToken, "1//refresh")
        XCTAssertEqual(draft.credential.expiresAt, Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertEqual(draft.credentialText, text)
    }

    func testDetectsOpenCodeAPIKeyAndKeepsOnlyTheKey() throws {
        let text = """
        {
          "anthropic": { "type": "oauth", "access": "opaque", "refresh": "opaque" },
          "opencode": { "type": "api", "key": "sk-opencode-zen" }
        }
        """

        let draft = try CredentialImporter.detect(text)

        XCTAssertEqual(draft.provider, .opencodeGo)
        XCTAssertEqual(draft.credential.kind, .apiKey)
        XCTAssertEqual(draft.credential.apiKey, "sk-opencode-zen")
        XCTAssertEqual(draft.credentialText, "sk-opencode-zen")
    }

    // MARK: - 错误

    func testRejectsMalformedJSON() {
        XCTAssertThrowsError(try CredentialImporter.detect(#"{"claudeAiOauth":"#)) { error in
            XCTAssertTrue(error.localizedDescription.contains("JSON"))
        }
    }

    func testRejectsUnknownStructure() {
        let text = #"{"some":"thing","nested":{"value":1}}"#

        XCTAssertThrowsError(try CredentialImporter.detect(text)) { error in
            XCTAssertTrue(error.localizedDescription.contains("无法识别"))
        }
    }

    func testRejectsCodexFileWithoutAccessToken() {
        let text = #"{"tokens":{"refresh_token":"only-refresh"}}"#

        XCTAssertThrowsError(try CredentialImporter.detect(text)) { error in
            XCTAssertTrue(error.localizedDescription.contains("tokens.access_token"))
        }
    }

    // MARK: - 指定供应商（粘贴流程行为不变）

    func testExplicitParseKeepsPasteBehavior() throws {
        let claude = try CredentialImporter.parse(
            #"{"claudeAiOauth":{"accessToken":"a"}}"#,
            provider: .claude
        )
        XCTAssertEqual(claude.accessToken, "a")

        let codex = try CredentialImporter.parse(#"{"tokens":{"access_token":"b"}}"#, provider: .codex)
        XCTAssertEqual(codex.accessToken, "b")

        let gemini = try CredentialImporter.parse(#"{"access_token":"c"}"#, provider: .gemini)
        XCTAssertEqual(gemini.accessToken, "c")

        let geminiKey = try CredentialImporter.parse(
            "  AIza-key  ",
            provider: .gemini,
            geminiUsesAPIKey: true
        )
        XCTAssertEqual(geminiKey.apiKey, "AIza-key")

        let deepseek = try CredentialImporter.parse(" sk-deepseek \n", provider: .deepseek)
        XCTAssertEqual(deepseek.kind, .apiKey)
        XCTAssertEqual(deepseek.apiKey, "sk-deepseek")
    }

    func testExplicitParseRejectsEmptyAPIKey() {
        XCTAssertThrowsError(try CredentialImporter.parse("  ", provider: .deepseek)) { error in
            XCTAssertTrue(error.localizedDescription.contains("DeepSeek"))
        }
    }

    // MARK: - 文件读取

    func testDetectContentsOfFileReadsOnlyTheGivenFile() throws {
        let url = try temporaryJSONFile(
            named: "auth.json",
            contents: #"{"tokens":{"access_token":"from-file","refresh_token":"r"}}"#
        )
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let draft = try CredentialImporter.detect(contentsOf: url)

        XCTAssertEqual(draft.provider, .codex)
        XCTAssertEqual(draft.credential.accessToken, "from-file")
    }

    func testDetectContentsOfMissingFileThrowsReadableError() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathComponent(".credentials.json")

        XCTAssertThrowsError(try CredentialImporter.detect(contentsOf: url)) { error in
            XCTAssertTrue(error.localizedDescription.contains("无法读取文件"))
        }
    }

    private func temporaryJSONFile(named name: String, contents: String) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(name)
        try contents.write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}
