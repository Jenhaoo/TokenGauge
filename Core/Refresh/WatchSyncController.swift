import Foundation
import Synchronization
import WatchConnectivity

/// iPhone 侧 WatchConnectivity 通道：刷新后推送最新快照，并响应手表的刷新请求。
@MainActor
final class WatchSyncController: NSObject {
    static let shared = WatchSyncController()

    /// 手表请求刷新时调用；由 App 入口注入现有的刷新流程。
    var onRefreshRequested: (@MainActor () async -> Void)?

    /// 最近一次快照，供手表 sendMessage 立即回复；Mutex 保证可从 WCSession 后台回调读取。
    private let latest = Mutex<WatchSyncPayload?>(nil)

    private override init() {
        super.init()
    }

    func activate() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    /// 仅在已配对且装有手表 App 时推送最新快照；不推送任何凭证，失败静默。
    func push(_ snapshot: WidgetSnapshot) {
        latest.withLock { $0 = WatchSyncPayload(snapshot: snapshot) }
        sendLatest()
    }

    /// 发送最近一次快照。App 启动阶段在 WCSession 激活前写入的快照也会在激活后补发。
    private func sendLatest() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated,
              session.isPaired,
              session.isWatchAppInstalled,
              let payload = latest.withLock({ $0 }) else { return }
        try? session.updateApplicationContext(payload.applicationContext)
    }
}

extension WatchSyncController: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: (any Error)?
    ) {
        guard activationState == .activated else { return }
        Task { @MainActor [weak self] in
            self?.sendLatest()
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }

    /// 手表请求刷新：立即用当前最新快照回复，并以 best effort 触发一次现有刷新流程。
    nonisolated func session(
        _ session: WCSession,
        didReceiveMessage message: [String: Any],
        replyHandler: @escaping ([String: Any]) -> Void
    ) {
        guard message[WatchSyncPayload.requestKey] as? String == WatchSyncPayload.refreshRequest else {
            replyHandler([:])
            return
        }
        if let payload = latest.withLock({ $0 }) {
            replyHandler(payload.applicationContext)
        } else {
            replyHandler([:])
        }
        Task { @MainActor [weak self] in
            await self?.onRefreshRequested?()
        }
    }
}
