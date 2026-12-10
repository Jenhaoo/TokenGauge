import XCTest
@testable import TokenGauge

final class ProviderBaseURLTests: XCTestCase {
    // MARK: - 规范化

    func testNormalizeTrimsWhitespaceAndTrailingSlash() throws {
        XCTAssertEqual(
            try ProviderBaseURL.normalize("  https://mirror.example.com/api/  ").absoluteString,
            "https://mirror.example.com/api"
        )
    }

    func testNormalizeKeepsV1Suffix() throws {
        XCTAssertEqual(
            try ProviderBaseURL.normalize("https://openrouter.ai/api/v1").absoluteString,
            "https://openrouter.ai/api/v1"
        )
        XCTAssertEqual(
            try ProviderBaseURL.normalize("https://proxy.example.com/v1/").absoluteString,
            "https://proxy.example.com/v1"
        )
    }

    func testNormalizeDropsQueryAndFragment() throws {
        XCTAssertEqual(
            try ProviderBaseURL.normalize("https://mirror.example.com/base?token=1#frag").absoluteString,
            "https://mirror.example.com/base"
        )
    }

    func testNormalizeRejectsInvalidInput() {
        for raw in ["", "   ", "mirror.example.com", "ftp://mirror.example.com", "https://"] {
            XCTAssertThrowsError(try ProviderBaseURL.normalize(raw), "应拒绝：\(raw)") { error in
                XCTAssertEqual((error as? UsageError)?.kind, .unavailable)
            }
        }
    }

    // MARK: - DeepSeek

    func testDeepSeekUsesOfficialDefaults() throws {
        let configuration = configuration(baseURL: "   ")
        XCTAssertEqual(
            try DeepSeekBaseURL.usageURL(for: configuration).absoluteString,
            "https://api.deepseek.com/user/balance"
        )
        XCTAssertEqual(
            try DeepSeekBaseURL.modelsURL(for: configuration).absoluteString,
            "https://api.deepseek.com/models"
        )
    }

    func testDeepSeekUsesOverride() throws {
        let configuration = configuration(baseURL: "https://mirror.example.com/deepseek/")
        XCTAssertEqual(
            try DeepSeekBaseURL.usageURL(for: configuration).absoluteString,
            "https://mirror.example.com/deepseek/user/balance"
        )
        XCTAssertEqual(
            try DeepSeekBaseURL.modelsURL(for: configuration).absoluteString,
            "https://mirror.example.com/deepseek/models"
        )
    }

    // MARK: - OpenRouter

    func testOpenRouterUsesOfficialDefault() throws {
        let configuration = configuration()
        XCTAssertEqual(
            try OpenRouterBaseURL.usageURL(for: configuration).absoluteString,
            "https://openrouter.ai/api/v1/credits"
        )
        XCTAssertEqual(
            try OpenRouterBaseURL.modelsURL(for: configuration).absoluteString,
            "https://openrouter.ai/api/v1/models"
        )
    }

    func testOpenRouterOverrideKeepsV1Path() throws {
        let configuration = configuration(baseURL: "https://proxy.example.com/openrouter/v1")
        XCTAssertEqual(
            try OpenRouterBaseURL.usageURL(for: configuration).absoluteString,
            "https://proxy.example.com/openrouter/v1/credits"
        )
        XCTAssertEqual(
            try OpenRouterBaseURL.modelsURL(for: configuration).absoluteString,
            "https://proxy.example.com/openrouter/v1/models"
        )
    }

    // MARK: - Z.ai

    func testZAIUsesRegionDefaults() throws {
        XCTAssertEqual(
            try ZAIBaseURL.usageURL(for: configuration(region: "zai")).absoluteString,
            "https://api.z.ai/api/monitor/usage/quota/limit"
        )
        XCTAssertEqual(
            try ZAIBaseURL.modelsURL(for: configuration(region: "zhipu")).absoluteString,
            "https://open.bigmodel.cn/api/paas/v4/models"
        )
    }

    func testZAIOverrideReplacesRegionHost() throws {
        let configuration = configuration(region: "zhipu", baseURL: "https://mirror.example.com/glm")
        XCTAssertEqual(
            try ZAIBaseURL.usageURL(for: configuration).absoluteString,
            "https://mirror.example.com/glm/api/monitor/usage/quota/limit"
        )
        XCTAssertEqual(
            try ZAIBaseURL.modelsURL(for: configuration).absoluteString,
            "https://mirror.example.com/glm/api/paas/v4/models"
        )
    }

    // MARK: - 阿里百炼

    func testAlibabaUsesOfficialInternationalDefaults() throws {
        let configuration = configuration(region: "intl")
        XCTAssertEqual(
            try AlibabaBaseURL.usageURL(for: configuration).absoluteString,
            "https://modelstudio.console.alibabacloud.com/data/api.json?action=zeldaEasy.broadscope-bailian.codingPlan.queryCodingPlanInstanceInfoV2&product=broadscope-bailian&api=queryCodingPlanInstanceInfoV2&currentRegionId=ap-southeast-1"
        )
        XCTAssertEqual(
            try AlibabaBaseURL.modelsURL(for: configuration).absoluteString,
            "https://dashscope-intl.aliyuncs.com/compatible-mode/v1/models"
        )
    }

    func testAlibabaUsesOfficialChinaDefaults() throws {
        let configuration = configuration(region: "cn")
        XCTAssertEqual(
            try AlibabaBaseURL.usageURL(for: configuration).absoluteString,
            "https://bailian.console.aliyun.com/data/api.json?action=zeldaEasy.broadscope-bailian.codingPlan.queryCodingPlanInstanceInfoV2&product=broadscope-bailian&api=queryCodingPlanInstanceInfoV2&currentRegionId=cn-beijing"
        )
        XCTAssertEqual(
            try AlibabaBaseURL.modelsURL(for: configuration).absoluteString,
            "https://dashscope.aliyuncs.com/compatible-mode/v1/models"
        )
    }

    func testAlibabaOverrideReplacesUsageAndModelsHosts() throws {
        let configuration = configuration(region: "cn", baseURL: "https://mirror.example.com/bailian")
        XCTAssertEqual(
            try AlibabaBaseURL.usageURL(for: configuration).absoluteString,
            "https://mirror.example.com/bailian/data/api.json?action=zeldaEasy.broadscope-bailian.codingPlan.queryCodingPlanInstanceInfoV2&product=broadscope-bailian&api=queryCodingPlanInstanceInfoV2&currentRegionId=cn-beijing"
        )
        XCTAssertEqual(
            try AlibabaBaseURL.modelsURL(for: configuration).absoluteString,
            "https://mirror.example.com/bailian/compatible-mode/v1/models"
        )
    }

    // MARK: - 工具

    private func configuration(region: String? = nil, baseURL: String? = nil) -> AccountConfiguration {
        AccountConfiguration(region: region, authMode: nil, baseURL: baseURL)
    }
}
