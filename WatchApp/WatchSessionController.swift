import Foundation
import WatchConnectivity
import WidgetKit

/// 手表侧 WatchConnectivity：接收 iPhone 推送的快照、写入本地缓存并刷新复杂功能。
@MainActor
@Observable
final class WatchSessionController: NSObject {
    private(set) var snapshot: WidgetSnapshot?
    private(set) var isReachable = false
    private(set) var isRequestingRefresh = false

    override init() {
        super.init()
    }

    func activate() {
        guard WCSession.isSupported() else { return }
        snapshot = WatchSnapshotStore.load()
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    func reloadFromStore() {
        snapshot = WatchSnapshotStore.load()
    }

    /// 前台请求 iPhone 立即用最新快照回复；不可达或失败时静默。
    func requestRefresh() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable, !isRequestingRefresh else { return }
        isRequestingRefresh = true
        session.sendMessage(
            [WatchSyncPayload.requestKey: WatchSyncPayload.refreshRequest],
            replyHandler: { [weak self] reply in
                let payload = WatchSyncPayload(applicationContext: reply)
                Task { @MainActor in
                    self?.isRequestingRefresh = false
                    self?.apply(payload)
                }
            },
            errorHandler: { [weak self] _ in
                Task { @MainActor in
                    self?.isRequestingRefresh = false
                }
            }
        )
    }

    private func apply(_ payload: WatchSyncPayload?) {
        guard let payload else { return }
        WatchSnapshotStore.save(payload.snapshot)
        snapshot = payload.snapshot
        WidgetCenter.shared.reloadAllTimelines()
    }
}

extension WatchSessionController: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: (any Error)?
    ) {
        let payload = WatchSyncPayload(applicationContext: session.receivedApplicationContext)
        let reachable = session.isReachable
        Task { @MainActor [weak self] in
            guard let self else { return }
            isReachable = reachable
            if let payload {
                apply(payload)
            } else {
                reloadFromStore()
            }
            requestRefresh()
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        Task { @MainActor [weak self] in
            self?.isReachable = reachable
            if reachable { self?.requestRefresh() }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        let payload = WatchSyncPayload(applicationContext: applicationContext)
        Task { @MainActor [weak self] in
            self?.apply(payload)
        }
    }
}
