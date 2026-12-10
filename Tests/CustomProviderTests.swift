import XCTest
@testable import TokenGauge

final class CustomProviderTests: XCTestCase {
    // MARK: - 供应商映射

    func testCustomProviderIdentityAndMapping() {
        XCTAssertEqual(ProviderID.custom.displayName, "自定义站点")
        XCTAssertEqual(ProviderID.custom.credentialKind, .apiKey)
        XCTAssertEqual(ProviderID.custom.category, .gateway)
        XCTAssertEqual(ProviderID.custom.quotaStyle, .usage)
        XCTAssertEqual(ProviderID.custom.summary, "聚合网关 · 用量")
        XCTAssertFalse(ProviderID.custom.hasBalance)
        XCTAssertFalse(ProviderID.custom.supportsBaseURLOverride)
    }

    // MARK: - Base URL 与模型列表路径

    func testBaseURLKeepsV1AndAppendsDefaultModelsPath() throws {
        let configuration = AccountConfiguration(baseURL: "https://relay.example.com/v1")

        XCTAssertEqual(
            try CustomSite.modelsURL(for: configuration).absoluteString,
            "https://relay.example.com/v1/models"
        )
    }

    func testBaseURLTrailingSlashAndSubpath() throws {
        XCTAssertEqual(
            try CustomSite.modelsURL(
                for: AccountConfiguration(baseURL: "https://relay.example.com/")
            ).absoluteString,
            "https://relay.example.com/models"
        )
        XCTAssertEqual(
            try CustomSite.modelsURL(
                for: AccountConfiguration(baseURL: "https://relay.example.com/openai/v1")
            ).absoluteString,
            "https://relay.example.com/openai/v1/models"
        )
    }

    func testCustomModelListPathIsNormalized() throws {
        XCTAssertEqual(CustomSite.normalizedModelListPath(nil), "/models")
        XCTAssertEqual(CustomSite.normalizedModelListPath("   "), "/models")
        XCTAssertEqual(CustomSite.normalizedModelListPath("models"), "/models")
        XCTAssertEqual(CustomSite.normalizedModelListPath(" /v1/models "), "/v1/models")

        let configuration = AccountConfiguration(
            baseURL: "https://relay.example.com",
            modelListPath: "v1/models"
        )
        XCTAssertEqual(
            try CustomSite.modelsURL(for: configuration).absoluteString,
            "https://relay.example.com/v1/models"
        )
    }

    func testMissingOrInvalidBaseURLThrowsUnavailable() {
        for configuration in [
            AccountConfiguration(),
            AccountConfiguration(baseURL: ""),
            AccountConfiguration(baseURL: "   "),
            AccountConfiguration(baseURL: "relay.example.com")
        ] {
            XCTAssertThrowsError(try CustomSite.modelsURL(for: configuration)) { error in
                XCTAssertEqual((error as? UsageError)?.kind, .unavailable)
            }
        }
    }

    // MARK: - 模型列表解析

    func testParseOpenAIDataIDs() throws {
        let payload = """
        {
          "object": "list",
          "data": [
            {"id": "gpt-5.2", "object": "model", "owned_by": "openai"},
            {"id": "claude-fable-5", "object": "model", "created": 1793491200},
            {"id": "deepseek-v4.1-flash", "object": "model"}
          ]
        }
        """
        let response = HTTPResponse(data: Data(payload.utf8), statusCode: 200, headers: [:])

        let models = try CustomModelListing.parse(response)

        XCTAssertEqual(
            models.map(\.modelID),
            ["claude-fable-5", "deepseek-v4.1-flash", "gpt-5.2"]
        )
        XCTAssertEqual(models.first?.displayName, "claude-fable-5")
        XCTAssertEqual(
            models.first { $0.modelID == "gpt-5.2" }?.ownedBy,
            "openai"
        )
    }

    func testMalformedModelListThrowsParsingError() {
        let response = HTTPResponse(data: Data("{}".utf8), statusCode: 200, headers: [:])
        XCTAssertThrowsError(try CustomModelListing.parse(response)) { error in
            XCTAssertEqual((error as? UsageError)?.kind, .parsing)
        }
    }

    // MARK: - 用量

    func testFetchUsageReturnsEmptyWithoutError() async throws {
        let account = Account(
            provider: .custom,
            name: "Relay",
            configuration: AccountConfiguration(baseURL: "https://relay.example.com/v1")
        )
        let credential = CredentialRecord(kind: .apiKey, apiKey: "sk-test")

        let result = try await CustomAdapter().fetchUsage(account: account, credential: credential)

        XCTAssertTrue(result.usage.windows.isEmpty)
        XCTAssertNil(result.usage.balance)
        XCTAssertFalse(result.usage.hasQuotaData)
        XCTAssertNil(result.refreshedCredential)
    }

    // MARK: - 无额度账号的展示状态

    func testNoQuotaAccountShowsNeutralStatusInsteadOfZero() {
        XCTAssertFalse(ProviderUsage().hasQuotaData)

        XCTAssertEqual(
            AccountQuotaStatus.resolve(provider: .custom, usage: ProviderUsage()),
            .notProvided
        )
        XCTAssertEqual(AccountQuotaStatus.notProvided.title, "未提供额度接口")

        XCTAssertEqual(
            AccountQuotaStatus.resolve(provider: .custom, usage: nil),
            .notProvided
        )
        XCTAssertEqual(
            AccountQuotaStatus.resolve(
                provider: .custom,
                usage: ProviderUsage(
                    windows: [
                        QuotaWindow(id: "session", kind: .session, usedPercent: 12)
                    ]
                )
            ),
            .available
        )
    }

    // MARK: - 排序

    func testEmptyQuotaAccountsKeepStableOrderOutsideUrgencyRanking() {
        let urgent = Account(provider: .claude, name: "B")
        let customFirst = Account(provider: .custom, name: "Z")
        let customSecond = Account(provider: .custom, name: "A")

        let ranked = ProviderSection.rankedAccounts(
            [customFirst, urgent, customSecond],
            urgency: { $0.provider == .claude ? 90 : 0 },
            hasQuotaData: { $0.provider != .custom }
        )

        XCTAssertEqual(ranked.map(\.name), ["B", "Z", "A"])
    }
}
