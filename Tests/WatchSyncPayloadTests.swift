import XCTest
@testable import TokenGauge

/// 手表推送载荷的编解码往返：JSON、WCSession applicationContext、空快照与余额型账号。
final class WatchSyncPayloadTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testJSONRoundTripWithMultipleWindowsAndBalance() throws {
        let payload = WatchSyncPayload(snapshot: sampleSnapshot(), sentAt: now)
        let data = try JSONEncoder().encode(payload)
        let decoded = try JSONDecoder().decode(WatchSyncPayload.self, from: data)
        XCTAssertEqual(decoded, payload)
        XCTAssertEqual(decoded.snapshot.accounts.count, 2)
        XCTAssertEqual(decoded.snapshot.effectiveDisplayMode, .remaining)
    }

    func testApplicationContextRoundTrip() throws {
        let payload = WatchSyncPayload(snapshot: sampleSnapshot(), sentAt: now)
        let context = payload.applicationContext
        XCTAssertEqual(context["v"] as? Int, WatchSyncPayload.currentVersion)
        XCTAssertNotNil(context["snapshot"] as? Data)
        XCTAssertEqual(context["sentAt"] as? Date, now)

        let restored = try XCTUnwrap(WatchSyncPayload(applicationContext: context))
        XCTAssertEqual(restored, payload)
    }

    func testEmptySnapshotRoundTrip() throws {
        let snapshot = WidgetSnapshot(
            schemaVersion: WidgetSnapshot.currentSchemaVersion,
            updatedAt: now,
            accounts: [],
            displayMode: .used
        )
        let payload = WatchSyncPayload(snapshot: snapshot, sentAt: now)

        let data = try JSONEncoder().encode(payload)
        XCTAssertEqual(try JSONDecoder().decode(WatchSyncPayload.self, from: data), payload)

        let restored = try XCTUnwrap(WatchSyncPayload(applicationContext: payload.applicationContext))
        XCTAssertTrue(restored.snapshot.accounts.isEmpty)
        XCTAssertNil(restored.snapshot.mostUrgentAccount)
    }

    func testRejectsUnsupportedVersionAndMissingFields() {
        let payload = WatchSyncPayload(snapshot: sampleSnapshot(), sentAt: now)
        var context = payload.applicationContext

        context["v"] = WatchSyncPayload.currentVersion + 1
        XCTAssertNil(WatchSyncPayload(applicationContext: context))

        context = payload.applicationContext
        context["snapshot"] = nil
        XCTAssertNil(WatchSyncPayload(applicationContext: context))

        context = payload.applicationContext
        context["sentAt"] = nil
        XCTAssertNil(WatchSyncPayload(applicationContext: context))

        XCTAssertNil(WatchSyncPayload(applicationContext: [:]))
    }

    private func sampleSnapshot() -> WidgetSnapshot {
        WidgetSnapshot(
            schemaVersion: WidgetSnapshot.currentSchemaVersion,
            updatedAt: now,
            accounts: [
                WidgetAccountSnapshot(
                    id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
                    name: "工作",
                    provider: .claude,
                    windows: [
                        WidgetQuotaWindow(
                            id: "session",
                            title: "5 小时窗口",
                            usedPercent: 82,
                            resetAt: now.addingTimeInterval(2 * 3600)
                        ),
                        WidgetQuotaWindow(
                            id: "weekly",
                            title: "每周窗口",
                            usedPercent: 41,
                            resetAt: now.addingTimeInterval(72 * 3600)
                        )
                    ],
                    balance: nil,
                    updatedAt: now
                ),
                WidgetAccountSnapshot(
                    id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
                    name: "按量账户",
                    provider: .deepseek,
                    windows: [],
                    balance: WidgetBalanceSnapshot(amount: Decimal(string: "42.60")!, currency: "CNY"),
                    updatedAt: now
                )
            ],
            displayMode: .remaining
        )
    }
}
