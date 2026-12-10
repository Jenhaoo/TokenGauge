import XCTest
@testable import TokenGauge

final class ExhaustionPredictorTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func samples(_ values: [Double], everyHours: Double = 1) -> [ExhaustionPredictor.Sample] {
        values.enumerated().map { index, value in
            ExhaustionPredictor.Sample(
                date: start.addingTimeInterval(Double(index) * everyHours * 3_600),
                usedPercent: value
            )
        }
    }

    func testRisingTrendProjectsExhaustion() throws {
        let prediction = try XCTUnwrap(ExhaustionPredictor.predict(samples: samples([20, 40, 60])))

        XCTAssertEqual(prediction.trend, .rising)
        XCTAssertEqual(prediction.slopePerHour, 20, accuracy: 0.0001)
        // 最后一点 60%，还差 40%，每小时 20%，即 2 小时后。
        let exhaustAt = try XCTUnwrap(prediction.exhaustAt)
        XCTAssertEqual(exhaustAt.timeIntervalSince1970, start.timeIntervalSince1970 + 4 * 3_600, accuracy: 1)
        XCTAssertEqual(
            ExhaustionPredictor.statusText(prediction, now: start.addingTimeInterval(2 * 3_600)),
            "预计 2 小时 0 分后用尽"
        )
    }

    func testFlatTrendIsReportedAsStable() throws {
        let prediction = try XCTUnwrap(ExhaustionPredictor.predict(samples: samples([50, 50, 50])))

        XCTAssertEqual(prediction.trend, .flat)
        XCTAssertNil(prediction.exhaustAt)
        XCTAssertEqual(ExhaustionPredictor.statusText(prediction, now: start), "消耗平稳")
    }

    func testDecliningTrendIsReportedAsStable() throws {
        let prediction = try XCTUnwrap(ExhaustionPredictor.predict(samples: samples([70, 60, 50])))

        XCTAssertEqual(prediction.trend, .flat)
        XCTAssertNil(prediction.exhaustAt)
        XCTAssertEqual(ExhaustionPredictor.statusText(prediction, now: start), "消耗平稳")
    }

    func testInsufficientSamplesHasNoPrediction() {
        XCTAssertNil(ExhaustionPredictor.predict(samples: []))
        XCTAssertNil(ExhaustionPredictor.predict(samples: samples([42])))
        XCTAssertEqual(
            ExhaustionPredictor.statusText(nil, now: start),
            "采样不足，再刷新几次即可预测"
        )
    }

    func testAlreadyExhausted() throws {
        let prediction = try XCTUnwrap(ExhaustionPredictor.predict(samples: samples([80, 100])))
        let last = start.addingTimeInterval(3_600)

        XCTAssertEqual(prediction.trend, .rising)
        XCTAssertEqual(ExhaustionPredictor.statusText(prediction, now: last), "额度已用尽")
    }

    func testUsesOnlyMostRecentSamples() throws {
        // 前 5 个采样平稳在 5%，后 20 个每小时上升 3%，应只按最近 20 个拟合。
        let stale = Array(repeating: 5.0, count: 5)
        let rising = (0..<20).map { 10.0 + Double($0) * 3 }
        let prediction = try XCTUnwrap(
            ExhaustionPredictor.predict(samples: samples(stale + rising, everyHours: 1))
        )

        XCTAssertEqual(prediction.trend, .rising)
        XCTAssertEqual(prediction.slopePerHour, 3, accuracy: 0.0001)
        // 最后一点 67%，还差 33%，每小时 3%，即 11 小时后。
        let lastDate = start.addingTimeInterval(24 * 3_600)
        let exhaustAt = try XCTUnwrap(prediction.exhaustAt)
        XCTAssertEqual(
            exhaustAt.timeIntervalSince1970,
            lastDate.addingTimeInterval(11 * 3_600).timeIntervalSince1970,
            accuracy: 1
        )
        XCTAssertEqual(ExhaustionPredictor.maxSamples, 20)
    }
}
