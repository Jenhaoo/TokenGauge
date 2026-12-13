import XCTest
@testable import TokenGauge

final class DeepInfraProviderTests: XCTestCase {
    // MARK: - 余额

    func testAvailableBalanceSubtractsUnbilledRecent() throws {
        let usage = try DeepInfraAdapter.usage(from: try fixtureResponse("deepinfra-me"))

        XCTAssertTrue(usage.windows.isEmpty)
        let balance = try XCTUnwrap(usage.balance)
        // 真实账户校准：可用资金 10 − 未出账用量 6.11 = 3.89。
        XCTAssertEqual(balance.amount, Decimal(string: "3.89"))
        XCTAssertEqual(balance.currency, "USD")
        XCTAssertNil(balance.total)

        let notes = noteValues(usage)
        XCTAssertEqual(
            notes[String(localized: "本期已用（已从余额扣除）")],
            Format.money(Decimal(string: "6.11")!, currency: "USD")
        )
        XCTAssertNil(notes[String(localized: "余额来源")])
    }

    func testAvailableBalanceWithoutRecentUsesStripeBalanceOnly() throws {
        let usage = try DeepInfraAdapter.usage(from: try fixtureResponse("deepinfra-no-recent"))

        let balance = try XCTUnwrap(usage.balance)
        XCTAssertEqual(balance.amount, Decimal(string: "10"))
        XCTAssertTrue(usage.notes.isEmpty)
    }

    func testPositiveStripeBalanceBecomesNegativeAvailableFunds() throws {
        let response = HTTPResponse(
            data: Data(#"{"checklist":{"stripe_balance":12.5}}"#.utf8),
            statusCode: 200,
            headers: [:]
        )
        let usage = try DeepInfraAdapter.usage(from: response)

        XCTAssertEqual(usage.balance?.amount, Decimal(string: "-12.5"))
    }

    func testScopedCreditsTakePrecedenceAndUseCents() throws {
        let usage = try DeepInfraAdapter.usage(from: try fixtureResponse("deepinfra-scoped"))

        let balance = try XCTUnwrap(usage.balance)
        // 只累计未过期的 500 分 = $5.00；已过期的 900 分不计入，
        // recent 6.11 也不在 scoped 路径中二次扣减。
        XCTAssertEqual(balance.amount, Decimal(string: "5"))
        XCTAssertEqual(
            noteValues(usage)[String(localized: "余额来源")],
            String(localized: "限定额度")
        )
        XCTAssertNil(noteValues(usage)[String(localized: "本期已用（已从余额扣除）")])
    }

    func testScopedCreditsConvertCentsToDollars() throws {
        let response = HTTPResponse(
            data: Data(#"{"checklist":{"stripe_balance":0,"scoped_credits":[{"remaining_cents":389,"expired":false}]}}"#.utf8),
            statusCode: 200,
            headers: [:]
        )
        let usage = try DeepInfraAdapter.usage(from: response)

        XCTAssertEqual(usage.balance?.amount, Decimal(string: "3.89"))
    }

    // MARK: - 缺失字段与错误响应

    func testMissingChecklistThrowsParsingError() {
        let response = HTTPResponse(
            data: Data(#"{"uid":"user_123","email":null}"#.utf8),
            statusCode: 200,
            headers: [:]
        )
        XCTAssertThrowsError(try DeepInfraAdapter.usage(from: response)) { error in
            XCTAssertEqual((error as? UsageError)?.kind, .parsing)
        }
    }

    func testMalformedStripeBalanceThrowsParsingError() {
        let response = HTTPResponse(
            data: Data(#"{"checklist":{"stripe_balance":"not-a-number"}}"#.utf8),
            statusCode: 200,
            headers: [:]
        )
        XCTAssertThrowsError(try DeepInfraAdapter.usage(from: response)) { error in
            XCTAssertEqual((error as? UsageError)?.kind, .parsing)
        }
    }

    func testUnauthorizedKeyThrowsInvalidCredential() {
        let response = HTTPResponse(data: Data(), statusCode: 401, headers: [:])
        XCTAssertThrowsError(try DeepInfraAdapter.usage(from: response)) { error in
            XCTAssertEqual((error as? UsageError)?.kind, .invalidCredential)
        }
    }

    func testForbiddenKeyThrowsInvalidCredential() {
        let response = HTTPResponse(data: Data(), statusCode: 403, headers: [:])
        XCTAssertThrowsError(try DeepInfraAdapter.usage(from: response)) { error in
            XCTAssertEqual((error as? UsageError)?.kind, .invalidCredential)
        }
    }

    func testServerErrorIsReportedAsUnavailable() {
        let response = HTTPResponse(data: Data(), statusCode: 503, headers: [:])
        XCTAssertThrowsError(try DeepInfraAdapter.usage(from: response)) { error in
            XCTAssertEqual((error as? UsageError)?.kind, .unavailable)
        }
    }

    // MARK: - 接入地址

    func testUsageURLAddsChecklistQueryAndHonorsBaseURLOverride() throws {
        let configuration = AccountConfiguration(baseURL: "https://mirror.example.com/")

        XCTAssertEqual(
            try DeepInfraBaseURL.usageURL(for: configuration).absoluteString,
            "https://mirror.example.com/v1/me?checklist=true"
        )
        XCTAssertEqual(
            try DeepInfraBaseURL.modelsURL(for: configuration).absoluteString,
            "https://mirror.example.com/v1/openai/models"
        )
    }

    func testDefaultBaseURLIsOfficialEndpoint() throws {
        XCTAssertEqual(
            try DeepInfraBaseURL.usageURL(for: .empty).absoluteString,
            "https://api.deepinfra.com/v1/me?checklist=true"
        )
    }

    // MARK: - 模型

    func testModelsParseMetadataPricingAndTags() throws {
        let models = try DeepInfraModelListing.parse(try fixtureResponse("deepinfra-models"))

        XCTAssertEqual(models.count, 3)
        let qwen = try XCTUnwrap(models.first { $0.modelID == "Qwen/Qwen3-32B" })
        XCTAssertEqual(qwen.displayName, "Qwen/Qwen3-32B")
        XCTAssertEqual(qwen.contextLength, 40_960)
        XCTAssertEqual(qwen.outputLimit, 40_960)
        XCTAssertEqual(qwen.modelDescription, "Qwen3 is a dense reasoning-capable model.")
        XCTAssertEqual(qwen.ownedBy, "deepinfra")
        XCTAssertTrue(qwen.isReasoning)
        let pricing = try XCTUnwrap(qwen.pricing)
        XCTAssertEqual(pricing.currency, "USD")
        XCTAssertEqual(try XCTUnwrap(pricing.inputPerMillion), 0.08, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(pricing.outputPerMillion), 0.28, accuracy: 0.0001)

        // 按秒计费的视频模型没有 token 价格，不能当作免费。
        let video = try XCTUnwrap(models.first { $0.modelID == "Lightricks/LTX-2.5-Fast" })
        XCTAssertNil(video.pricing)
        XCTAssertNil(video.contextLength)
        XCTAssertFalse(video.isReasoning)

        let bare = try XCTUnwrap(models.first { $0.modelID == "bare-model" })
        XCTAssertEqual(bare.displayName, "bare-model")
        XCTAssertNil(bare.pricing)
        XCTAssertNil(bare.modelDescription)
        XCTAssertNotNil(bare.rawJSON)
    }

    // MARK: - 工具

    private func noteValues(_ usage: ProviderUsage) -> [String: String] {
        Dictionary(uniqueKeysWithValues: usage.notes.map { ($0.label, $0.value) })
    }

    private func fixtureResponse(_ name: String) throws -> HTTPResponse {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures")
            .appendingPathComponent("\(name).json")
        let data = try Data(contentsOf: url)
        return HTTPResponse(data: data, statusCode: 200, headers: ["content-type": "application/json"])
    }
}
