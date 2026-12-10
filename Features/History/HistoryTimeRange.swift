import Foundation

/// 趋势页的时间范围。
enum HistoryTimeRange: String, CaseIterable, Identifiable, Sendable {
    case day
    case week
    case month

    var id: String { rawValue }

    var title: String {
        switch self {
        case .day: String(localized: "24 小时")
        case .week: String(localized: "7 天")
        case .month: String(localized: "30 天")
        }
    }

    var seconds: TimeInterval {
        switch self {
        case .day: 86_400
        case .week: 7 * 86_400
        case .month: 30 * 86_400
        }
    }

    var axisFormat: Date.FormatStyle {
        switch self {
        case .day: .dateTime.hour().minute()
        case .week, .month: .dateTime.month().day()
        }
    }
}
