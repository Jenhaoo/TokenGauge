import Foundation

struct PersistedState: Codable, Sendable {
    /// 2：账号索引可写入 iCloud 钥匙串；账号字段保持向后兼容。
    static let currentSchemaVersion = 2

    var accounts: [Account]
    var snapshots: [UsageSnapshot]
    var selectedAccountID: UUID?
    var schemaVersion: Int

    static let empty = PersistedState(
        accounts: [],
        snapshots: [],
        selectedAccountID: nil,
        schemaVersion: PersistedState.currentSchemaVersion
    )
}

/// 账号与最近一次成功快照的本地存储。凭证永远不在这里。
struct Persistence {
    private let fileURL: URL

    init(fileManager: FileManager = .default) {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let folder = base.appendingPathComponent("TokenGauge", isDirectory: true)
        try? fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        fileURL = folder.appendingPathComponent("state.json")
    }

    /// 指定文件位置的初始化器，供单元测试隔离状态。
    init(fileURL: URL) {
        self.fileURL = fileURL
    }

    func load() -> PersistedState {
        guard let data = try? Data(contentsOf: fileURL) else { return .empty }
        do {
            return try JSONDecoder().decode(PersistedState.self, from: data)
        } catch {
            return .empty
        }
    }

    func save(_ state: PersistedState) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? data.write(to: fileURL, options: [.atomic])
    }

    func reset() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}
