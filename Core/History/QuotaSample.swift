import Foundation
import SwiftData

/// 一次额度窗口的采样。只在本机保存，不参与 iCloud 同步，也不上传。
@Model
final class QuotaSample {
    var accountID: UUID
    var provider: String
    var windowTitle: String
    var resetAt: Date?
    /// 已用百分比，0...100。与显示口径无关。
    var usedPercent: Double
    var capturedAt: Date

    init(
        accountID: UUID,
        provider: String,
        windowTitle: String,
        resetAt: Date?,
        usedPercent: Double,
        capturedAt: Date
    ) {
        self.accountID = accountID
        self.provider = provider
        self.windowTitle = windowTitle
        self.resetAt = resetAt
        self.usedPercent = min(100, max(0, usedPercent))
        self.capturedAt = capturedAt
    }
}
