import XCTest
@testable import TokenGauge

final class LocalizationTests: XCTestCase {
    /// 每个 String Catalog key 都必须有非空、且不含中文的英文值。
    func testEveryCatalogEntryHasNonChineseEnglishValue() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Support/Localizable.xcstrings")
        let data = try Data(contentsOf: url)
        let root = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any],
            "Localizable.xcstrings 不是有效的 JSON"
        )
        let strings = try XCTUnwrap(root["strings"] as? [String: Any])
        XCTAssertFalse(strings.isEmpty)

        for key in strings.keys.sorted() {
            let entry = strings[key] as? [String: Any] ?? [:]
            let localizations = entry["localizations"] as? [String: Any] ?? [:]
            let englishValues = values(in: localizations["en"] as? [String: Any])

            XCTAssertFalse(englishValues.isEmpty, "缺少英文：\(key)")
            for value in englishValues {
                XCTAssertFalse(
                    value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                    "英文为空：\(key)"
                )
                XCTAssertNil(
                    value.range(of: "\\p{Han}", options: .regularExpression),
                    "英文中仍含中文：\(key) = \(value)"
                )
            }
        }
    }

    /// 持久化快照里的中文文案必须能在英文环境重新解析，覆盖主人报告的三处。
    func testPersistedSnapshotTextResolvesInEnglish() throws {
        let appBundle = Bundle(for: UsageStore.self)
        let englishURL = try XCTUnwrap(
            appBundle.url(
                forResource: "Localizable",
                withExtension: "strings",
                subdirectory: nil,
                localization: "en"
            )
        )
        let data = try Data(contentsOf: englishURL)
        let table = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: String]
        )
        let lookup: (String) -> String = { table[$0] ?? $0 }

        XCTAssertEqual(LocalizedSnapshotText.resolve("5 小时窗口", lookup: lookup), "5-hour window")
        XCTAssertEqual(LocalizedSnapshotText.resolve("每周窗口", lookup: lookup), "Weekly window")
        XCTAssertEqual(LocalizedSnapshotText.resolve("每月窗口", lookup: lookup), "Monthly window")
        XCTAssertEqual(LocalizedSnapshotText.resolve("计费方式", lookup: lookup), "Billing")
        XCTAssertEqual(
            LocalizedSnapshotText.resolve("本期已用（已从余额扣除）", lookup: lookup),
            "Current period usage (already deducted from balance)"
        )
        XCTAssertEqual(LocalizedSnapshotText.resolve("按量付费", lookup: lookup), "Pay-as-you-go")
        XCTAssertEqual(LocalizedSnapshotText.resolve("Opus 每周", lookup: lookup), "Opus Weekly")
    }

    private func values(in localization: [String: Any]?) -> [String] {
        guard let localization else { return [] }
        var result: [String] = []

        if let unit = localization["stringUnit"] as? [String: Any],
           let value = unit["value"] as? String {
            result.append(value)
        }

        if let variations = localization["variations"] as? [String: Any] {
            for case let plural as [String: Any] in variations.values {
                for case let variant as [String: Any] in plural.values {
                    if let unit = variant["stringUnit"] as? [String: Any],
                       let value = unit["value"] as? String {
                        result.append(value)
                    }
                }
            }
        }

        return result
    }
}
