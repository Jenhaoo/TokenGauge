import XCTest
@testable import TokenGauge

final class ProviderCategoryTests: XCTestCase {
    func testDisplayOrderAndNames() {
        XCTAssertEqual(ProviderCategory.allCases, [.subscription, .apiKey, .gateway])
        XCTAssertEqual(ProviderCategory.allCases.map(\.displayName), ["订阅", "API Key", "聚合网关"])
        XCTAssertEqual(
            [QuotaStyle.windowQuota, .balance, .usage].map(\.displayName),
            ["窗口配额", "余额", "用量"]
        )
    }

    /// 全部供应商必须映射到唯一类别与额度风格，新增供应商时不得遗漏。
    func testEveryProviderIsCategorized() {
        let expected: [ProviderID: (ProviderCategory, QuotaStyle)] = [
            .claude: (.subscription, .windowQuota),
            .codex: (.subscription, .windowQuota),
            .gemini: (.subscription, .windowQuota),
            .opencodeGo: (.subscription, .windowQuota),
            .deepseek: (.apiKey, .balance),
            .deepinfra: (.apiKey, .balance),
            .kimi: (.apiKey, .usage),
            .zai: (.apiKey, .usage),
            .alibaba: (.apiKey, .usage),
            .openrouter: (.gateway, .balance),
            .newapi: (.gateway, .balance),
            .custom: (.gateway, .usage),
        ]

        XCTAssertEqual(ProviderID.allCases.count, 12)
        XCTAssertEqual(expected.count, ProviderID.allCases.count)
        for provider in ProviderID.allCases {
            XCTAssertEqual(provider.category, expected[provider]?.0, "\(provider.rawValue) 分类不符")
            XCTAssertEqual(provider.quotaStyle, expected[provider]?.1, "\(provider.rawValue) 额度风格不符")
            XCTAssertEqual(provider.hasBalance, provider.quotaStyle == .balance)
            XCTAssertEqual(provider.summary, "\(provider.category.displayName) · \(provider.quotaStyle.displayName)")
        }
    }

    /// 分组顺序为订阅、API Key、聚合网关，且每家供应商只出现在一个组里。
    func testGroupMembership() {
        let groups = ProviderCategory.allCases.map { category in
            ProviderID.allCases.filter { $0.category == category }
        }

        XCTAssertEqual(groups.map(\.count), [4, 5, 3])
        XCTAssertEqual(groups.flatMap { $0 }.count, ProviderID.allCases.count)
    }
}
