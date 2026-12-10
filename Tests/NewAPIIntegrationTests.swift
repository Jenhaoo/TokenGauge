import XCTest
@testable import TokenGauge

/// 仅在本机配置了真实 New API 实例凭证时运行；未配置时自动跳过，不影响常规测试。
/// 凭证来自环境变量或 gitignored 的 Tests/Integration.local.json，绝不写入源码、提交或日志。
final class NewAPIIntegrationTests: XCTestCase {
    func testLiveUsageAndModels() async throws {
        let config = try loadConfig()
        let account = Account(
            provider: .newapi,
            name: "集成测试",
            configuration: AccountConfiguration(baseURL: config.baseURL.absoluteString)
        )
        let credential = CredentialRecord(kind: .apiKey, apiKey: config.token)

        let result = try await NewAPIAdapter().fetchUsage(account: account, credential: credential)
        let balance = try XCTUnwrap(result.usage.balance)
        XCTAssertEqual(balance.currency, "USD")
        let monthly = try XCTUnwrap(balance.monthlyUsed)
        XCTAssertGreaterThanOrEqual(monthly, 0)
        if let today = balance.todayUsed {
            XCTAssertGreaterThanOrEqual(today, 0)
            XCTAssertNotEqual(today, monthly, "仅当今日与本月不同时才应分开展示")
        }
        XCTAssertTrue(result.usage.windows.isEmpty)

        let models = try await NewAPIModelListing().fetchModels(account: account, credential: credential)
        XCTAssertFalse(models.isEmpty, "真实实例没有返回模型")
    }

    private struct IntegrationConfig {
        var baseURL: URL
        var token: String
    }

    private func loadConfig() throws -> IntegrationConfig {
        if let token = ProcessInfo.processInfo.environment["ANTHROPIC_AUTH_TOKEN"], !token.isEmpty {
            return try config(token: token, base: nil)
        }
        if let url = Bundle(for: NewAPIIntegrationTests.self)
            .url(forResource: "Integration.local", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let token = root["token"] as? String, !token.isEmpty {
            return try config(token: token, base: root["baseURL"] as? String)
        }
        throw XCTSkip("未配置 New API 实例凭证；设置 ANTHROPIC_AUTH_TOKEN 或 Tests/Integration.local.json 后运行")
    }

    private func config(token: String, base: String?) throws -> IntegrationConfig {
        let raw = base
            ?? ProcessInfo.processInfo.environment["TOKENGAUGE_INTEGRATION_BASE_URL"]
            ?? "https://example.com"
        let baseURL = try NewAPIBaseURL.normalize(raw)
        return IntegrationConfig(baseURL: baseURL, token: token)
    }
}
