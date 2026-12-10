import XCTest
@testable import TokenGauge

final class ModelListingTests: XCTestCase {
    // MARK: - 解析

    func testAnthropicParsesDisplayNameAndCreatedDate() throws {
        let models = try AnthropicModelListing.parse(try fixtureResponse("anthropic-models"))

        XCTAssertEqual(models.count, 3)
        let fable = try XCTUnwrap(models.first { $0.modelID == "claude-fable-5" })
        XCTAssertEqual(fable.displayName, "Claude Fable 5")
        XCTAssertNotNil(fable.createdAt)
        XCTAssertNil(fable.pricing)
        XCTAssertNil(fable.contextLength)
        XCTAssertNotNil(fable.rawJSON)
        XCTAssertTrue(fable.rawJSON?.contains("\"display_name\"") == true)

        let unnamed = try XCTUnwrap(models.first { $0.modelID == "claude-without-display-name" })
        XCTAssertEqual(unnamed.displayName, unnamed.modelID)
        XCTAssertNil(unnamed.createdAt)
    }

    func testOpenAIParsesOwnedByAndToleratesMissingFields() throws {
        let models = try CodexModelListing.parse(try fixtureResponse("openai-models"))

        XCTAssertEqual(models.count, 3)
        let codex = try XCTUnwrap(models.first { $0.modelID == "gpt-5.2-codex" })
        XCTAssertEqual(codex.displayName, "gpt-5.2-codex")
        XCTAssertEqual(codex.ownedBy, "openai")
        XCTAssertNotNil(codex.createdAt)

        let bare = try XCTUnwrap(models.first { $0.modelID == "bare-model" })
        XCTAssertEqual(bare.displayName, "bare-model")
        XCTAssertNil(bare.contextLength)
        XCTAssertNil(bare.outputLimit)
        XCTAssertNil(bare.pricing)
        XCTAssertFalse(bare.isFree)
    }

    func testGeminiStripsModelsPrefixAndReadsTokenLimits() throws {
        let models = try GeminiModelListing.parse(try fixtureResponse("gemini-models"))

        XCTAssertEqual(models.count, 3)
        let pro = try XCTUnwrap(models.first { $0.modelID == "gemini-3.1-pro" })
        XCTAssertEqual(pro.displayName, "Gemini 3.1 Pro")
        XCTAssertEqual(pro.contextLength, 1_048_576)
        XCTAssertEqual(pro.outputLimit, 65_536)
        XCTAssertEqual(pro.modelDescription, "旗舰推理模型。")
        XCTAssertFalse(pro.modelID.hasPrefix("models/"))

        let embedding = try XCTUnwrap(models.first { $0.modelID == "embedding-001" })
        XCTAssertNil(embedding.contextLength)
        XCTAssertNil(embedding.outputLimit)
    }

    func testOpenRouterConvertsPerTokenPricingToPerMillion() throws {
        let models = try OpenRouterModelListing.parse(try fixtureResponse("openrouter-models"))

        let fable = try XCTUnwrap(models.first { $0.modelID == "anthropic/claude-fable-5" })
        XCTAssertEqual(fable.contextLength, 1_000_000)
        let pricing = try XCTUnwrap(fable.pricing)
        XCTAssertEqual(pricing.currency, "USD")
        XCTAssertEqual(try XCTUnwrap(pricing.inputPerMillion), 3.0, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(pricing.outputPerMillion), 15.0, accuracy: 0.0001)
        XCTAssertFalse(pricing.isFree)
        XCTAssertEqual(pricing.summary, "入 $3 · 出 $15 / 1M")
        XCTAssertTrue(fable.isReasoning)
    }

    func testOpenRouterFreeTagOnlyWhenPricingIsZero() throws {
        let models = try OpenRouterModelListing.parse(try fixtureResponse("openrouter-models"))

        let free = try XCTUnwrap(models.first { $0.modelID == "deepseek/deepseek-r1:free" })
        XCTAssertTrue(free.isFree)
        XCTAssertTrue(free.isReasoning)

        let minimal = try XCTUnwrap(models.first { $0.modelID == "minimal-model" })
        XCTAssertNil(minimal.pricing)
        XCTAssertFalse(minimal.isFree)

        // 负数价格表示动态定价，不能当作免费。
        let unknown = try XCTUnwrap(models.first { $0.modelID == "unknown-price" })
        XCTAssertNil(unknown.pricing)
        XCTAssertFalse(unknown.isFree)
    }

    func testOpenCodeGoParsesRichModelMetadata() throws {
        let models = try OpenCodeGoModelListing.parse(try fixtureResponse("opencode-go-models"))

        XCTAssertEqual(models.count, 2)
        let model = try XCTUnwrap(models.first { $0.modelID == "deepseek-v4.1-flash" })
        XCTAssertEqual(model.displayName, "DeepSeek V4.1 Flash 1017")
        XCTAssertEqual(
            model.modelDescription,
            "October 17 update of DeepSeek V4.1 Flash with improved reasoning, coding, agentic tasks, and visual understanding"
        )
        XCTAssertEqual(model.canonicalID, "deepseek/deepseek-v4.1-flash-1017")
        XCTAssertEqual(model.family, "deepseek-flash")
        XCTAssertEqual(model.knowledge, "2025-05")
        XCTAssertEqual(model.releaseDate, "2026-10-17")
        XCTAssertEqual(model.openWeights, true)
        XCTAssertEqual(model.contextLength, 1_000_000)
        XCTAssertEqual(model.outputLimit, 384_000)

        let pricing = try XCTUnwrap(model.pricing)
        XCTAssertEqual(pricing.currency, "USD")
        XCTAssertEqual(try XCTUnwrap(pricing.inputPerMillion), 0.15, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(pricing.outputPerMillion), 0.6, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(model.cacheReadPricePerMillion), 0.003, accuracy: 0.000001)
        XCTAssertEqual(pricing.summary, "入 $0.15 · 出 $0.6 / 1M")

        XCTAssertTrue(model.isReasoning)
        XCTAssertEqual(model.reasoningEfforts, ["low", "high", "max"])
        XCTAssertEqual(model.supportsTools, true)
        XCTAssertEqual(model.supportsStructuredOutput, true)
        XCTAssertEqual(model.supportsTemperature, true)
        XCTAssertEqual(model.supportsTopP, true)
        XCTAssertEqual(model.supportsTopK, true)
        XCTAssertEqual(model.supportsSystemUpdates, true)
        XCTAssertEqual(model.supportsEffortUpdates, false)

        XCTAssertEqual(model.inputModalities, ["text", "image/jpeg", "image/png", "image/gif", "image/webp"])
        XCTAssertEqual(model.outputModalities, ["text"])

        let usage = try XCTUnwrap(model.monthlyUsage)
        XCTAssertEqual(usage.go, 100)
        XCTAssertEqual(usage.goPlus, 200)
        XCTAssertEqual(usage.goTeams, 105)
        XCTAssertTrue(usage.hasValues)

        XCTAssertTrue(model.hasRichMetadata)
        XCTAssertNotNil(model.rawJSON)
    }

    func testOpenCodeGoPlainOpenAIShapeLeavesRichFieldsEmpty() throws {
        let models = try OpenCodeGoModelListing.parse(try fixtureResponse("opencode-go-models"))

        let plain = try XCTUnwrap(models.first { $0.modelID == "opencode/grok-code" })
        XCTAssertEqual(plain.contextLength, 256_000)
        XCTAssertNil(plain.pricing)
        XCTAssertNil(plain.cacheReadPricePerMillion)
        XCTAssertNil(plain.reasoningEfforts)
        XCTAssertNil(plain.supportsTools)
        XCTAssertNil(plain.supportsStructuredOutput)
        XCTAssertNil(plain.supportsTemperature)
        XCTAssertNil(plain.supportsTopP)
        XCTAssertNil(plain.supportsTopK)
        XCTAssertNil(plain.supportsSystemUpdates)
        XCTAssertNil(plain.supportsEffortUpdates)
        XCTAssertNil(plain.inputModalities)
        XCTAssertNil(plain.outputModalities)
        XCTAssertNil(plain.knowledge)
        XCTAssertNil(plain.releaseDate)
        XCTAssertNil(plain.family)
        XCTAssertNil(plain.canonicalID)
        XCTAssertNil(plain.openWeights)
        XCTAssertNil(plain.monthlyUsage)
        XCTAssertFalse(plain.hasRichMetadata)
    }

    // MARK: - 失败路径

    func testMalformedPayloadThrowsParsingError() throws {
        let response = try fixtureResponse("malformed-models")
        XCTAssertThrowsError(try CodexModelListing.parse(response)) { error in
            XCTAssertEqual((error as? UsageError)?.kind, .parsing)
        }
        XCTAssertThrowsError(try AnthropicModelListing.parse(response)) { error in
            XCTAssertEqual((error as? UsageError)?.kind, .parsing)
        }
    }

    func testUnsupportedEndpointGivesClearMessage() {
        let response = HTTPResponse(data: Data("not found".utf8), statusCode: 404, headers: [:])
        XCTAssertThrowsError(try ModelListingSupport.ensureSuccess(response, provider: .zai)) { error in
            let usageError = error as? UsageError
            XCTAssertEqual(usageError?.kind, .unavailable)
            XCTAssertTrue(usageError?.message.contains("该供应商未提供模型列表接口") == true)
        }
    }

    func testPricingWithoutValuesIsNotFree() {
        let missing = ModelPricing(inputPerMillion: nil, outputPerMillion: nil, currency: "USD")
        XCTAssertFalse(missing.isFree)
        XCTAssertNil(missing.summary)

        let partial = ModelPricing(inputPerMillion: 0, outputPerMillion: nil, currency: "USD")
        XCTAssertFalse(partial.isFree)

        let free = ModelPricing(inputPerMillion: 0, outputPerMillion: 0, currency: "USD")
        XCTAssertTrue(free.isFree)
        XCTAssertEqual(free.summary, "入 $0 · 出 $0 / 1M")
    }

    func testTokenCountFormatting() {
        XCTAssertEqual(ModelInfo.tokenCount(900), "900")
        XCTAssertEqual(ModelInfo.tokenCount(128_000), "128K")
        XCTAssertEqual(ModelInfo.tokenCount(1_048_576), "1M")
        XCTAssertEqual(ModelInfo.tokenCount(1_500_000), "1.5M")
    }

    // MARK: - 工具

    private func fixtureResponse(_ name: String) throws -> HTTPResponse {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures")
            .appendingPathComponent("\(name).json")
        let data = try Data(contentsOf: url)
        return HTTPResponse(data: data, statusCode: 200, headers: ["content-type": "application/json"])
    }
}
