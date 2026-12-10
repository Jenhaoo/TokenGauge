import SwiftUI
import XCTest
@testable import TokenGauge

final class QuotaDisplayTests: XCTestCase {
    // MARK: - 换算

    func testRemainingModeConvertsUsedPercent() {
        let formatter = QuotaDisplayFormatter(mode: .remaining)

        XCTAssertEqual(formatter.displayPercent(forUsed: 85), 15)
        XCTAssertEqual(formatter.fillPercent(forUsed: 85), 15)
        XCTAssertEqual(formatter.percentText(forUsed: 85), "剩余 15%")
        XCTAssertEqual(formatter.compactPercentText(forUsed: 85), "剩余15%")
        XCTAssertEqual(formatter.barePercentText(forUsed: 85), "15%")
        XCTAssertEqual(formatter.accessibilityText(forUsed: 85), "剩余 15%")
        XCTAssertEqual(formatter.columnTitle, "剩余")
    }

    func testUsedModeKeepsUsedPercent() {
        let formatter = QuotaDisplayFormatter(mode: .used)

        XCTAssertEqual(formatter.displayPercent(forUsed: 85), 85)
        XCTAssertEqual(formatter.fillPercent(forUsed: 85), 85)
        XCTAssertEqual(formatter.percentText(forUsed: 85), "85%")
        XCTAssertEqual(formatter.compactPercentText(forUsed: 85), "85%")
        XCTAssertEqual(formatter.barePercentText(forUsed: 85), "85%")
        XCTAssertEqual(formatter.accessibilityText(forUsed: 85), "已用 85%")
        XCTAssertEqual(formatter.columnTitle, "已用")
    }

    func testBoundariesAndClamping() {
        let remaining = QuotaDisplayFormatter(mode: .remaining)
        XCTAssertEqual(remaining.displayPercent(forUsed: 0), 100)
        XCTAssertEqual(remaining.displayPercent(forUsed: 100), 0)
        XCTAssertEqual(remaining.displayPercent(forUsed: -20), 100)
        XCTAssertEqual(remaining.displayPercent(forUsed: 120), 0)
        XCTAssertEqual(remaining.percentText(forUsed: 0), "剩余 100%")
        XCTAssertEqual(remaining.percentText(forUsed: 100), "剩余 0%")
        XCTAssertEqual(remaining.barePercentText(forUsed: 0), "100%")
        XCTAssertEqual(remaining.barePercentText(forUsed: 100), "0%")

        let used = QuotaDisplayFormatter(mode: .used)
        XCTAssertEqual(used.displayPercent(forUsed: 0), 0)
        XCTAssertEqual(used.displayPercent(forUsed: 100), 100)
        XCTAssertEqual(used.displayPercent(forUsed: -20), 0)
        XCTAssertEqual(used.displayPercent(forUsed: 120), 100)
    }

    func testMissingValueStaysPlaceholder() {
        let remaining = QuotaDisplayFormatter(mode: .remaining)
        XCTAssertNil(remaining.displayPercent(forUsed: nil))
        XCTAssertEqual(remaining.fillPercent(forUsed: nil), 0)
        XCTAssertEqual(remaining.percentText(forUsed: nil), "—")
        XCTAssertEqual(remaining.barePercentText(forUsed: nil), "—")
        XCTAssertEqual(remaining.accessibilityText(forUsed: nil), "额度未知")
    }

    // MARK: - 颜色

    func testUrgencyColorAlwaysUsesUsedPercent() {
        let used = QuotaDisplayFormatter(mode: .used)
        let remaining = QuotaDisplayFormatter(mode: .remaining)

        // 已用 90%（剩余 10%）在两种口径下都应为红色。
        XCTAssertEqual(remaining.urgencyColor(forUsed: 90), .red)
        XCTAssertEqual(used.urgencyColor(forUsed: 90), .red)
        XCTAssertEqual(remaining.urgencyColor(forUsed: 10), .green)
        XCTAssertEqual(used.urgencyColor(forUsed: 10), .green)
    }

    // MARK: - 持久化

    func testDisplayModeDefaultsToUsedAndPersists() throws {
        let suiteName = "QuotaDisplayModeTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        XCTAssertEqual(QuotaDisplayMode.stored(in: defaults), .used)

        QuotaDisplayMode.remaining.store(in: defaults)

        XCTAssertEqual(QuotaDisplayMode.stored(in: defaults), .remaining)
        XCTAssertEqual(
            QuotaDisplayMode.stored(in: try XCTUnwrap(UserDefaults(suiteName: suiteName))),
            .remaining
        )

        QuotaDisplayMode.reset(in: defaults)
        XCTAssertEqual(QuotaDisplayMode.stored(in: defaults), .used)
    }
}
