import Foundation

struct ProviderSection: Identifiable, Hashable, Sendable {
    var provider: ProviderID
    var accounts: [Account]
    var urgency: Double

    var id: ProviderID { provider }
}

extension ProviderSection {
    /// 按紧迫度降序排列有额度数据的账号；空窗口账号不参与排序，
    /// 保持原有相对顺序排在最后，避免被当作 0% 插入紧迫度队列。
    static func rankedAccounts(
        _ accounts: [Account],
        urgency: (Account) -> Double,
        hasQuotaData: (Account) -> Bool
    ) -> [Account] {
        let measured = accounts.filter(hasQuotaData)
        let unmeasured = accounts.filter { !hasQuotaData($0) }
        let sorted = measured.sorted { lhs, rhs in
            let left = urgency(lhs)
            let right = urgency(rhs)
            if left != right { return left > right }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
        return sorted + unmeasured
    }
}
