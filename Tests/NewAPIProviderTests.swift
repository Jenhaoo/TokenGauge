import XCTest
@testable import TokenGauge

final class NewAPIProviderTests: XCTestCase {
    // MARK: - 用量

    func testUsageCentsConvertToUSD() throws {
        let response = try fixtureResponse("newapi-usage")
        let cents = try NewAPIAdapter.usageCents(from: response)
        XCTAssertEqual(cents, 17_886.45, accuracy: 0.0001)

        let usd = NewAPIAdapter.usd(fromCents: cents)
        XCTAssertEqual(usd, Decimal(string: "178.8645"))
        XCTAssertEqual(NSDecimalNumber(decimal: usd).doubleValue, 178.8645, accuracy: 0.000001)
    }

    func testMalformedUsageThrowsParsingError() {
        let response = HTTPResponse(data: Data("{}".utf8), statusCode: 200, headers: [:])
        XCTAssertThrowsError(try NewAPIAdapter.usageCents(from: response)) { error in
            XCTAssertEqual((error as? UsageError)?.kind, .parsing)
        }
    }

    // MARK: - 日期区间被忽略时的聚合

    func testEqualMonthAndTodayTotalsCollapseIntoAggregate() {
        let balance = NewAPIAdapter.balance(monthCents: 17_886.45, todayCents: 17_886.45, limit: nil)

        XCTAssertEqual(balance.monthlyUsed, Decimal(string: "178.8645"))
        XCTAssertNil(balance.todayUsed, "区间被忽略时不应并列显示今日与本月")
        XCTAssertNil(balance.total)
    }

    func testDifferentMonthAndTodayTotalsStaySeparate() {
        let balance = NewAPIAdapter.balance(
            monthCents: 17_886.45,
            todayCents: 1_234,
            limit: Decimal(string: "500")
        )

        XCTAssertEqual(balance.monthlyUsed, Decimal(string: "178.8645"))
        XCTAssertEqual(balance.todayUsed, Decimal(string: "12.34"))
        XCTAssertEqual(balance.total, Decimal(string: "500"))
        XCTAssertEqual(balance.amount, Decimal(string: "321.1355"))
    }

    // MARK: - 额度上限

    func testDefaultHundredMillionLimitMeansUnlimited() throws {
        let response = try fixtureResponse("newapi-subscription-unlimited")
        XCTAssertNil(try NewAPIAdapter.limitUSD(from: response))
    }

    func testSubscriptionUsesHardLimit() throws {
        let response = try fixtureResponse("newapi-subscription")
        XCTAssertEqual(try NewAPIAdapter.limitUSD(from: response), Decimal(string: "20"))
    }

    func testSubscriptionFallsBackToSoftLimitWhenHardIsMissing() throws {
        let payload = #"{"soft_limit_usd": 12.5}"#
        let response = HTTPResponse(data: Data(payload.utf8), statusCode: 200, headers: [:])
        XCTAssertEqual(try NewAPIAdapter.limitUSD(from: response), Decimal(string: "12.5"))
    }

    func testSubscriptionWithoutLimitsThrowsParsingError() {
        let response = HTTPResponse(data: Data("{}".utf8), statusCode: 200, headers: [:])
        XCTAssertThrowsError(try NewAPIAdapter.limitUSD(from: response)) { error in
            XCTAssertEqual((error as? UsageError)?.kind, .parsing)
        }
    }

    // MARK: - 模型

    func testModelsParseOpenAIShape() throws {
        let models = try NewAPIModelListing.parse(try fixtureResponse("newapi-models"))

        XCTAssertEqual(models.count, 3)
        let haiku = try XCTUnwrap(models.first { $0.modelID == "claude-haiku-5-5" })
        XCTAssertEqual(haiku.displayName, "claude-haiku-5-5")
        XCTAssertEqual(haiku.ownedBy, "claude")
        XCTAssertNotNil(haiku.createdAt)

        let bare = try XCTUnwrap(models.first { $0.modelID == "bare-model" })
        XCTAssertEqual(bare.displayName, "bare-model")
        XCTAssertNil(bare.ownedBy)
        XCTAssertNil(bare.createdAt)
    }

    // MARK: - Base URL 规范化

    func testBaseURLTrimsSlashAndV1Suffix() throws {
        XCTAssertEqual(
            try NewAPIBaseURL.normalize("https://api.example.com/").absoluteString,
            "https://api.example.com"
        )
        XCTAssertEqual(
            try NewAPIBaseURL.normalize("https://api.example.com/v1").absoluteString,
            "https://api.example.com"
        )
        XCTAssertEqual(
            try NewAPIBaseURL.normalize("https://api.example.com/v1/").absoluteString,
            "https://api.example.com"
        )
        XCTAssertEqual(
            try NewAPIBaseURL.normalize("  http://localhost:3000/v1  ").absoluteString,
            "http://localhost:3000"
        )
    }

    func testBaseURLKeepsSubpath() throws {
        XCTAssertEqual(
            try NewAPIBaseURL.normalize("https://example.com/gateway/v1/").absoluteString,
            "https://example.com/gateway"
        )
    }

    func testBaseURLRejectsUnsupportedInput() {
        for raw in ["api.example.com", "ftp://api.example.com", "https://", ""] {
            XCTAssertThrowsError(try NewAPIBaseURL.normalize(raw), "应拒绝：\(raw)") { error in
                XCTAssertEqual((error as? UsageError)?.kind, .unavailable)
            }
        }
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
