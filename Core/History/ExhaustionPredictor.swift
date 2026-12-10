import Foundation

/// 用最近若干个采样做最小二乘线性拟合，预测额度何时用尽。
enum ExhaustionPredictor {
    struct Sample: Equatable {
        var date: Date
        var usedPercent: Double
    }

    struct Prediction: Equatable {
        enum Trend: Equatable {
            case rising
            case flat
        }

        var trend: Trend
        /// 拟合斜率，单位：已用百分比 / 小时。
        var slopePerHour: Double
        /// 预计用尽时间；趋势平稳时为 nil。
        var exhaustAt: Date?
    }

    /// 少于两个采样无法拟合。
    static let minimumSamples = 2
    /// 只使用最近这么多个采样，避免旧数据稀释当前趋势。
    static let maxSamples = 20
    /// 低于该斜率视为「没有上升趋势」。
    static let minimumSlopePerHour = 0.01

    static func predict(samples: [Sample]) -> Prediction? {
        let recent = samples.sorted { $0.date < $1.date }.suffix(maxSamples)
        guard recent.count >= minimumSamples,
              let first = recent.first,
              let last = recent.last else { return nil }

        let xs = recent.map { $0.date.timeIntervalSince(first.date) / 3_600 }
        let ys = recent.map(\.usedPercent)
        let count = Double(recent.count)
        let meanX = xs.reduce(0, +) / count
        let meanY = ys.reduce(0, +) / count
        let denominator = xs.reduce(0) { $0 + ($1 - meanX) * ($1 - meanX) }
        guard denominator > 0 else { return nil }

        let numerator = xs.indices.reduce(0.0) { partial, index in
            partial + (xs[index] - meanX) * (ys[index] - meanY)
        }
        let slope = numerator / denominator

        guard slope > minimumSlopePerHour else {
            return Prediction(trend: .flat, slopePerHour: slope, exhaustAt: nil)
        }

        let remaining = max(0, 100 - last.usedPercent)
        let exhaustAt = last.date.addingTimeInterval(remaining / slope * 3_600)
        return Prediction(trend: .rising, slopePerHour: slope, exhaustAt: exhaustAt)
    }

    /// 面向界面的文案。
    static func statusText(_ prediction: Prediction?, now: Date = .now) -> String {
        guard let prediction else {
            return String(localized: "采样不足，再刷新几次即可预测")
        }
        guard prediction.trend == .rising, let exhaustAt = prediction.exhaustAt else {
            return String(localized: "消耗平稳")
        }
        let seconds = exhaustAt.timeIntervalSince(now)
        guard seconds > 0 else { return String(localized: "额度已用尽") }
        let minutes = max(1, Int(seconds / 60))
        let hours = minutes / 60
        let rest = minutes % 60
        if hours > 0 {
            return String(localized: "预计 \(hours) 小时 \(rest) 分后用尽")
        }
        return String(localized: "预计 \(rest) 分后用尽")
    }
}
