import SwiftUI
import UIKit

struct DashboardView: View {
    @Bindable var store: UsageStore
    let orderStore: OrderStore
    let gate: FaceIDGate
    @Binding var pendingImport: CredentialImporter.Draft?

    /// 新增账号弹窗的请求。携带供应商与导入草稿，避免弹窗读到旧的 @State。
    private struct AddAccountRequest: Identifiable {
        let id = UUID()
        var provider: ProviderID?
        var draft: CredentialImporter.Draft?
    }

    @State private var addRequest: AddAccountRequest?
    @State private var showingSettings = false
    @State private var renameTarget: Account?
    @State private var renameText = ""
    @State private var deleteTarget: Account?
    @State private var errorMessage: String?
    @State private var editMode: EditMode = .inactive
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var isEditing: Bool { editMode.isEditing }

    /// 仪表盘与模型页共用同一份顺序；默认是供应商注册顺序与账号添加顺序。
    private var sections: [ProviderSection] {
        let present = ProviderID.allCases.filter { provider in
            store.accounts.contains { $0.provider == provider }
        }
        return orderStore.orderedProviders(from: present).compactMap { provider in
            let accounts = orderStore.orderedAccounts(store.accounts, provider: provider)
            guard !accounts.isEmpty else { return nil }
            let topUrgency = accounts.map { store.urgency(for: $0) }.max() ?? 0
            return ProviderSection(provider: provider, accounts: accounts, urgency: topUrgency)
        }
    }

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationTitle("TokenGauge")
                .toolbar { toolbarContent }
                .refreshable { await store.refreshAll() }
                // 目的地与账号行同处侧栏导航栈。挂在 List 上时，进出详情会
                // 反复重建列表并丢失注册，这里上移到稳定的侧栏容器。
                .navigationDestination(for: UUID.self) { id in
                    AccountDetailView(store: store, accountID: id)
                }
        } detail: {
            Group {
                if let account = store.selectedAccount {
                    AccountDetailView(store: store, accountID: account.id)
                } else {
                    DetailPlaceholderView(store: store) {
                        addRequest = AddAccountRequest()
                    }
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .tint(.accentColor)
        .sheet(item: $addRequest, onDismiss: {
            pendingImport = nil
        }) { request in
            AddAccountView(store: store, initialProvider: request.provider, initialDraft: request.draft)
        }
        .onChange(of: pendingImport) { _, draft in
            guard let draft else { return }
            addRequest = AddAccountRequest(provider: draft.provider, draft: draft)
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView(store: store, orderStore: orderStore, gate: gate)
        }
        .alert(String(localized: "重命名账号"), isPresented: renameBinding) {
            TextField(String(localized: "账号名称"), text: $renameText)
            Button(String(localized: "保存")) {
                if let target = renameTarget {
                    store.rename(target, to: renameText)
                }
                renameTarget = nil
            }
            Button(String(localized: "取消"), role: .cancel) { renameTarget = nil }
        } message: {
            Text(String(localized: "仅修改本机显示名称，不会影响供应商账户。"))
        }
        .confirmationDialog(
            String(localized: "删除账号？"),
            isPresented: deleteBinding,
            presenting: deleteTarget
        ) { account in
            Button(String(localized: "删除 \(account.name)"), role: .destructive) {
                do {
                    try store.delete(account)
                } catch {
                    errorMessage = error.localizedDescription
                }
                deleteTarget = nil
            }
            Button(String(localized: "取消"), role: .cancel) { deleteTarget = nil }
        } message: { _ in
            Text(String(localized: "该账号在钥匙串中的凭证也会一并删除。"))
        }
        .alert(String(localized: "操作失败"), isPresented: errorBinding) {
            Button(String(localized: "好")) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? String(localized: "请稍后重试"))
        }
    }

    // MARK: - 侧栏

    @ViewBuilder
    private var sidebar: some View {
        if store.accounts.isEmpty {
            ContentUnavailableView {
                Label(String(localized: "还没有账号"), systemImage: "chart.bar.doc.horizontal")
            } description: {
                Text(String(localized: "添加供应商账号后，这里会按供应商分组显示。"))
            } actions: {
                Button(String(localized: "添加账号")) {
                    addRequest = AddAccountRequest()
                }
                .buttonStyle(.borderedProminent)
            }
        } else if isEditing {
            editList
        } else {
            accountList
        }
    }

    /// 单栏（compact）不绑定 selection：导航完全交给行内的 NavigationLink，
    /// 避免点击被 List 的选中逻辑吞掉只移动高亮。展开姿态仍由 selection 驱动右侧详情。
    @ViewBuilder
    private var accountList: some View {
        if horizontalSizeClass == .compact {
            List {
                accountListContent
            }
            .listStyle(.insetGrouped)
        } else {
            List(selection: $store.selectedAccountID) {
                accountListContent
            }
            .listStyle(.insetGrouped)
        }
    }

    @ViewBuilder
    private var accountListContent: some View {
        ForEach(sections) { section in
            ProviderSectionView(
                section: section,
                store: store,
                onAdd: { provider in
                    addRequest = AddAccountRequest(provider: provider)
                },
                onRename: { account in
                    renameTarget = account
                    renameText = account.name
                },
                onDelete: { account in
                    deleteTarget = account
                }
            )
        }

        Section {
        } footer: {
            HStack {
                Label(String(localized: "最近刷新 \(Format.relative(store.lastRefreshed))"), systemImage: "clock.arrow.circlepath")
                Spacer()
                Text(String(localized: "\(store.accounts.count) 个账号"))
                    .monospacedDigit()
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .padding(.top, 6)
        }
    }

    // MARK: - 排序

    private var editEntries: [OrderStore.Entry] {
        sections.flatMap { section in
            [.provider(section.provider)] + section.accounts.map { .account($0) }
        }
    }

    private var editList: some View {
        List {
            ForEach(editEntries) { entry in
                switch entry {
                case .provider(let provider):
                    providerEditHeader(provider)
                case .account(let account):
                    accountRow(account)
                        .tag(account.id)
                        .accessibilityHint(String(localized: "拖动右侧手柄调整账号顺序"))
                }
            }
            .onMove { source, destination in
                withAnimation(.snappy) {
                    _ = orderStore.move(in: editEntries, fromOffsets: source, toOffset: destination)
                }
            }
        }
        .listStyle(.insetGrouped)
        .environment(\.editMode, $editMode)
    }

    private func providerEditHeader(_ provider: ProviderID) -> some View {
        let count = sections.first { $0.provider == provider }?.accounts.count ?? 0
        return HStack(spacing: 8) {
            ProviderBadgeView(provider: provider, size: 22)
            Text(provider.displayName)
                .font(.subheadline.weight(.semibold))
            Text("\(count)")
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(Capsule().fill(Color.primary.opacity(0.07)))
            Spacer()
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityHint(String(localized: "拖动右侧手柄调整供应商顺序"))
    }

    private func accountRow(_ account: Account) -> some View {
        AccountRowView(
            account: account,
            snapshot: store.snapshot(for: account),
            mode: store.displayMode,
            isRefreshing: store.refreshingAccountIDs.contains(account.id),
            isPendingSync: store.isPendingSync(account)
        )
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if horizontalSizeClass == .compact {
                orderButton
                refreshButton
            } else {
                // 展开姿态侧栏较窄，四个按钮会被系统折进「更多」。
                // 低频的排序与刷新并入显式菜单，保证「添加账号」「设置」直接可见。
                Menu {
                    orderMenuItem
                    refreshButton
                } label: {
                    Label(String(localized: "更多操作"), systemImage: "ellipsis.circle")
                }
                .accessibilityLabel(String(localized: "更多操作"))
                .accessibilityIdentifier("dashboard-more")
            }

            addButton
            settingsButton
        }
    }

    private var orderButton: some View {
        Button {
            toggleEditing()
        } label: {
            Image(systemName: isEditing ? "checkmark" : "arrow.up.arrow.down")
        }
        .disabled(store.accounts.isEmpty)
        .accessibilityLabel(isEditing ? String(localized: "完成排序") : String(localized: "排序"))
        .accessibilityHint(isEditing ? String(localized: "退出排序并保存") : String(localized: "进入排序模式，可拖动供应商与账号"))
        .accessibilityIdentifier("dashboard-order-toggle")
    }

    private var orderMenuItem: some View {
        Button {
            toggleEditing()
        } label: {
            Label(
                isEditing ? String(localized: "完成排序") : String(localized: "排序"),
                systemImage: isEditing ? "checkmark" : "arrow.up.arrow.down"
            )
        }
        .disabled(store.accounts.isEmpty)
        .accessibilityIdentifier("dashboard-order-toggle")
    }

    private var refreshButton: some View {
        Button {
            Task { await store.refreshAll() }
        } label: {
            Label(String(localized: "刷新"), systemImage: "arrow.clockwise")
        }
        .disabled(store.isRefreshing || isEditing)
    }

    private var addButton: some View {
        Button {
            addRequest = AddAccountRequest()
        } label: {
            Label(String(localized: "添加账号"), systemImage: "plus")
        }
        .disabled(isEditing)
    }

    private var settingsButton: some View {
        Button {
            showingSettings = true
        } label: {
            Label(String(localized: "设置"), systemImage: "gearshape")
        }
        .disabled(isEditing)
    }

    private func toggleEditing() {
        withAnimation(.snappy) {
            editMode = isEditing ? .inactive : .active
        }
    }

    // MARK: - 绑定

    private var renameBinding: Binding<Bool> {
        Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )
    }

    private var deleteBinding: Binding<Bool> {
        Binding(
            get: { deleteTarget != nil },
            set: { if !$0 { deleteTarget = nil } }
        )
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }
}
