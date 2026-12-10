import SwiftUI

@main
@MainActor
struct TokenGaugeApp: App {
    @State private var store: UsageStore
    @State private var gate: FaceIDGate
    @State private var modelStore: ModelCatalogStore
    @State private var orderStore: OrderStore

    init() {
        let store = UsageStore()
        let gate = FaceIDGate()
        if UserDefaults.standard.bool(forKey: SettingsKeys.lockOnLaunch) {
            gate.lock()
        }
        _store = State(initialValue: store)
        _gate = State(initialValue: gate)
        _modelStore = State(initialValue: ModelCatalogStore())
        _orderStore = State(initialValue: OrderStore())
        WatchSyncController.shared.onRefreshRequested = { await store.refreshAll() }
        WatchSyncController.shared.activate()
        QuotaNotificationService.shared.start()
        BackgroundRefreshController.shared.start(store: store)
    }

    var body: some Scene {
        WindowGroup {
            RootView(store: store, gate: gate, modelStore: modelStore, orderStore: orderStore)
        }
    }
}
