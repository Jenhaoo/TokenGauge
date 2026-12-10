import SwiftUI

struct RootView: View {
    @Bindable var store: UsageStore
    @Bindable var gate: FaceIDGate
    let modelStore: ModelCatalogStore
    let orderStore: OrderStore

    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab = 0
    @State private var pendingImport: CredentialImporter.Draft?
    @State private var importErrorMessage: String?

    var body: some View {
        ZStack {
            TabView(selection: $selectedTab) {
                DashboardView(
                    store: store,
                    orderStore: orderStore,
                    gate: gate,
                    pendingImport: $pendingImport
                )
                    .tabItem {
                        Label(String(localized: "仪表盘"), systemImage: "gauge.with.dots.needle.50percent")
                    }
                    .tag(0)

                ModelsView(store: store, modelStore: modelStore, orderStore: orderStore)
                    .tabItem {
                        Label(String(localized: "模型"), systemImage: "square.stack.3d.up")
                    }
                    .tag(1)
            }
            .blur(radius: gate.isLocked ? 18 : 0)
            .allowsHitTesting(!gate.isLocked)
            .accessibilityHidden(gate.isLocked)

            if gate.isLocked {
                LockScreenView(gate: gate)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: gate.isLocked)
        .onOpenURL { url in
            if url.isFileURL {
                importCredential(from: url)
                return
            }
            guard let accountID = WidgetShared.DeepLink.accountID(from: url),
                  store.account(withID: accountID) != nil else { return }
            selectedTab = 0
            store.selectedAccountID = accountID
        }
        .alert(String(localized: "无法导入凭证"), isPresented: importErrorBinding) {
            Button(String(localized: "好")) { importErrorMessage = nil }
        } message: {
            Text(importErrorMessage ?? String(localized: "请稍后重试"))
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.handleBecameActive()
            } else if phase == .background {
                BackgroundRefreshController.shared.scheduleIfEnabled()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .quotaIntentDidRefresh)) { _ in
            store.reloadFromPersistence()
        }
        .onAppear {
            orderStore.prune(accounts: store.accounts)
        }
        .onChange(of: store.accounts) { _, accounts in
            orderStore.prune(accounts: accounts)
        }
    }

    private var importErrorBinding: Binding<Bool> {
        Binding(
            get: { importErrorMessage != nil },
            set: { if !$0 { importErrorMessage = nil } }
        )
    }

    /// 文件 App / 分享菜单以文档 URL 打开 App：只读解析，成功后交给仪表盘预填添加账号。
    private func importCredential(from url: URL) {
        do {
            pendingImport = try CredentialImporter.detect(contentsOf: url)
            selectedTab = 0
        } catch {
            importErrorMessage = error.localizedDescription
        }
    }
}
