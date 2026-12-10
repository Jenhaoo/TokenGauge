import XCTest
@testable import TokenGauge

/// 仅在本机配置了真实端点凭证时运行；未配置时自动跳过，不影响常规测试。
/// 凭证来自环境变量或本机配置文件，绝不写入源码、提交或日志。
final class ModelCatalogIntegrationTests: XCTestCase {
    private struct IntegrationConfig {
        var baseURL: URL
        var token: String
    }

    func testRealModelsEndpointParsesAndSearches() async throws {
        let config = try loadConfig()
        let models = try await fetchModels(config: config)

        XCTAssertFalse(models.isEmpty, "真实端点没有返回模型")
        let sample = try XCTUnwrap(models.first)
        XCTAssertFalse(sample.modelID.isEmpty)
        XCTAssertTrue(sample.matchesSearch(sample.modelID))
        XCTAssertTrue(sample.matchesSearch(sample.displayName))
        XCTAssertTrue(sample.matchesSearch(sample.modelID.uppercased()))
        XCTAssertEqual(Set(models.map(\.modelID)).count, models.count, "真实端点返回了重复模型 ID")
    }

    func testRealModelsEndpointRejectsInvalidToken() async throws {
        let config = try loadConfig()
        let url = config.baseURL.appendingPathComponent("v1/models")
        let response = try await HTTPClient.get(
            url,
            headers: [
                "Authorization": "Bearer invalid-integration-token",
                "Accept": "application/json"
            ],
            timeout: 30
        )

        XCTAssertThrowsError(try ModelListingSupport.ensureSuccess(response, provider: .codex)) { error in
            XCTAssertEqual((error as? UsageError)?.kind, .invalidCredential)
        }
    }

    private func fetchModels(config: IntegrationConfig) async throws -> [ModelInfo] {
        let url = config.baseURL.appendingPathComponent("v1/models")
        let response = try await HTTPClient.get(
            url,
            headers: [
                "Authorization": "Bearer \(config.token)",
                "Accept": "application/json"
            ],
            timeout: 30
        )
        try ModelListingSupport.ensureSuccess(response, provider: .codex)
        let root = try ModelListingSupport.root(response, provider: .codex)
        let entries = try ModelListingSupport.entries(in: root, key: "data", provider: .codex)
        return ModelListingSupport.openAIEntries(entries, provider: .codex)
    }

    private func loadConfig() throws -> IntegrationConfig {
        if let token = ProcessInfo.processInfo.environment["ANTHROPIC_AUTH_TOKEN"], !token.isEmpty {
            return try config(token: token)
        }
        if let path = ProcessInfo.processInfo.environment["TOKENGAUGE_INTEGRATION_CONFIG"],
           let config = try? readConfig(at: URL(fileURLWithPath: path)) {
            return config
        }
        // gitignored 的本机测试配置，随测试 bundle 读取，不进入仓库。
        if let url = Bundle(for: ModelCatalogIntegrationTests.self)
            .url(forResource: "Integration.local", withExtension: "json"),
           let config = try? readConfig(at: url) {
            return config
        }
        throw XCTSkip("未配置真实端点凭证；设置 ANTHROPIC_AUTH_TOKEN 或 Tests/Integration.local.json 后运行")
    }

    private func config(token: String) throws -> IntegrationConfig {
        let base = ProcessInfo.processInfo.environment["TOKENGAUGE_INTEGRATION_BASE_URL"]
            ?? "https://example.com"
        guard let url = URL(string: base) else {
            throw XCTSkip("集成测试 base URL 无效")
        }
        return IntegrationConfig(baseURL: url, token: token)
    }

    private func readConfig(at url: URL) throws -> IntegrationConfig {
        let data = try Data(contentsOf: url)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = root["token"] as? String, !token.isEmpty,
              let base = root["baseURL"] as? String,
              let baseURL = URL(string: base)
        else {
            throw XCTSkip("集成测试配置缺少 baseURL 或 token")
        }
        return IntegrationConfig(baseURL: baseURL, token: token)
    }
}
