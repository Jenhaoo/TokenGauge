import Charts
import SwiftUI

/// 已用百分比随时间变化的折线与面积图。口径固定为「已用 %」，与显示设置无关。
struct QuotaTrendChartView: View {
    let samples: [QuotaSample]
    let tint: Color
    let rangeStart: Date
    let rangeEnd: Date
    let timeRange: HistoryTimeRange

    var body: some View {
        Chart {
            ForEach(samples) { sample in
                AreaMark(
                    x: .value(String(localized: "时间"), sample.capturedAt),
                    y: .value(String(localized: "已用"), sample.usedPercent)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [tint.opacity(0.32), tint.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .interpolationMethod(.monotone)

                LineMark(
                    x: .value(String(localized: "时间"), sample.capturedAt),
                    y: .value(String(localized: "已用"), sample.usedPercent)
                )
                .foregroundStyle(tint)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.monotone)
            }

            if samples.count == 1, let sample = samples.first {
                PointMark(
                    x: .value(String(localized: "时间"), sample.capturedAt),
                    y: .value(String(localized: "已用"), sample.usedPercent)
                )
                .foregroundStyle(tint)
                .symbolSize(64)
            }
        }
        .chartXScale(domain: rangeStart...rangeEnd)
        .chartYScale(domain: 0...100)
        .chartXAxis {
            AxisMarks(preset: .aligned, values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine()
                AxisTick()
                AxisValueLabel(format: timeRange.axisFormat)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: [0, 25, 50, 75, 100]) { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel {
                    if let percent = value.as(Int.self) {
                        Text("\(percent)%")
                    }
                }
            }
        }
        .chartXAxisLabel(String(localized: "时间"))
        .chartYAxisLabel(String(localized: "已用 %"))
        .frame(height: 220)
        .accessibilityIdentifier("history-chart")
    }
}
