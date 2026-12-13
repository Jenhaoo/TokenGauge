import SwiftUI
import UIKit

struct ModelsView: View {
    let store: UsageStore
    let modelStore: ModelCatalogStore
    let orderStore: OrderStore

    @State private var searchText = ""
    @State private var selectedProvider: ProviderID?
    @State private var selection: ModelSelection?
    @State private var collapse = CollapseStateStore()
    @State private var editMode: EditMode = .inactive

    private var isEditing: Bool { editMode.isEditing }

    private var providers: [ProviderID] {
        let present = ProviderID.allCases.filter { provider in
            store.accounts.contains { $0.provider == provider }
        }
        return orderStore.orderedProviders(from: present)
    }

    /// 仪表盘与模型页共用同一份顺序。
    private var accounts: [Account] {
        providers.flatMap { orderStore.orderedAccounts(store.accounts, provider: $0) }
    }

    private var query: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// 搜索或供应商筛选期间忽略保存的折叠状态，自动展开可浏览的分组。
    private var isBrowsing: Bool {
        !query.isEmpty || selectedProvider != nil
    }

    private var allExpanded: Bool {
        collapse.areAllExpanded(providers: providers, accounts: accounts.map(\.id))
    }

    private var refreshTargets: [Account] {
        accounts.filter { selectedProvider == nil || $0.provider == selectedProvider }
    }

    private var resultCount: Int {
        refreshTargets.reduce(0) { count, account in
            count + visibleModels(for: account).count
        }
    }

    private var groups: [ProviderGroup] {
        providers.compactMap { provider in
            guard selectedProvider == nil || selectedProvider == provider else { return nil }
            let matching = orderStore.orderedAccounts(store.accounts, provider: provider)
            if !query.isEmpty {
                let withResults = matching.filter { !visibleModels(for: $0).isEmpty }
                return withResults.isEmpty ? nil : ProviderGroup(provider: provider, accounts: withResults)
            }
            return matching.isEmpty ? nil : ProviderGroup(provider: provider, accounts: matching)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.accounts.isEmpty {
                    ContentUnavailableView {
                        Label(String(localized: "还没有账号"), systemImage: "square.stack.3d.up.slash")
                    } description: {
                        Text(String(localized: "先在仪表盘添加供应商账号，模型目录会按账号列出可用模型。"))
                    }
                } else if isEditing {
                    editContent
                } else {
                    content
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(String(localized: "模型"))
            .toolbar { toolbar }
            .sheet(item: $selection) { selection in
                ModelDetailView(account: selection.account, model: selection.model)
            }
            .onChange(of: searchText) { _, _ in endEditingForBrowsing() }
            .onChange(of: selectedProvider) { _, _ in endEditingForBrowsing() }
        }
        .onAppear(perform: handleAppear)
    }

    // MARK: - 内容

    private var content: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    ModelFilterBar(
                        searchText: $searchText,
                        providers: providers,
                        selectedProvider: $selectedProvider,
                        resultCount: resultCount
                    )
                    if isBrowsing {
                        Label(String(localized: "清除搜索后可排序"), systemImage: "hand.draw")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("model-order-hint")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 4)

                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: 0) {
                        providerHeader(group)
                        CollapsibleContent(isExpanded: isProviderExpanded(group.provider)) {
                            VStack(spacing: 10) {
                                ForEach(group.accounts) { account in
                                    accountSection(
                                        account,
                                        expanded: isAccountExpanded(account.id),
                                        onToggle: isBrowsing ? nil : { collapse.toggle(.account(account.id)) }
                                    )
                                }
                            }
                            .padding(.top, 10)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 18)
                }

                if groups.isEmpty {
                    emptyResults
                        .padding(.horizontal, 16)
                }
            }
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .refreshable {
            await modelStore.refresh(store.accounts)
        }
    }

    // MARK: - 排序

    private var editEntries: [OrderStore.Entry] {
        groups.flatMap { group in
            [.provider(group.provider)] + group.accounts.map { .account($0) }
        }
    }

    private var editContent: some View {
        List {
            Section {
                Label(String(localized: "拖动右侧手柄调整供应商与账号顺序"), systemImage: "hand.draw")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 4, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }

            ForEach(editEntries) { entry in
                switch entry {
                case .provider(let provider):
                    if let group = groups.first(where: { $0.provider == provider }) {
                        providerEditHeader(group)
                            .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 2, trailing: 16))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                case .account(let account):
                    accountSection(account, expanded: true, onToggle: nil)
                        .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .accessibilityHint(String(localized: "拖动右侧手柄调整账号顺序"))
                }
            }
            .onMove { source, destination in
                withAnimation(.snappy) {
                    _ = orderStore.move(in: editEntries, fromOffsets: source, toOffset: destination)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.editMode, $editMode)
    }

    private func providerEditHeader(_ group: ProviderGroup) -> some View {
        HStack(spacing: 8) {
            ProviderBadgeView(provider: group.provider, size: 22)
            Text(group.provider.displayName)
                .font(.subheadline.weight(.semibold))
            Text(accountModelSummary(for: group))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Spacer()
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityHint(String(localized: "拖动右侧手柄调整供应商顺序"))
    }

    private func accountModelSummary(for group: ProviderGroup) -> String {
        let accounts = String(localized: "\(group.accounts.count) 个账号")
        let models = String(localized: "\(modelCount(for: group)) 个模型")
        return "· \(accounts) · \(models)"
    }

    private func accountSection(_ account: Account, expanded: Bool, onToggle: (() -> Void)?) -> some View {
        AccountModelSection(
            account: account,
            catalog: modelStore.catalog(for: account),
            models: visibleModels(for: account),
            isRefreshing: modelStore.refreshingAccountIDs.contains(account.id),
            isExpanded: expanded,
            onToggle: onToggle,
            onRefresh: {
                Task { await modelStore.refresh(account) }
            },
            onSelect: { model in
                selection = ModelSelection(account: account, model: model)
            }
        )
    }

    private func isProviderExpanded(_ provider: ProviderID) -> Bool {
        isBrowsing || collapse.isExpanded(.provider(provider))
    }

    private func isAccountExpanded(_ id: UUID) -> Bool {
        isBrowsing || collapse.isExpanded(.account(id))
    }

    private func providerHeader(_ group: ProviderGroup) -> some View {
        Button {
            guard !isBrowsing else { return }
            withAnimation(.sectionCollapse) { collapse.toggle(.provider(group.provider)) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isProviderExpanded(group.provider) ? 90 : 0))
                    .accessibilityHidden(true)
                ProviderBadgeView(provider: group.provider, size: 22)
                Text(group.provider.displayName)
                    .font(.subheadline.weight(.semibold))
                Text(accountModelSummary(for: group))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                Spacer()
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .textCase(nil)
        .accessibilityIdentifier("model-provider-\(group.provider.rawValue)")
        .accessibilityValue(isProviderExpanded(group.provider) ? String(localized: "已展开") : String(localized: "已收起"))
        .accessibilityHint(String(localized: "双击展开或收起"))
    }

    private func modelCount(for group: ProviderGroup) -> Int {
        group.accounts.reduce(0) { count, account in
            count + visibleModels(for: account).count
        }
    }

    @ViewBuilder
    private var emptyResults: some View {
        if !query.isEmpty {
            ContentUnavailableView.search(text: searchText)
                .frame(maxWidth: .infinity)
                .padding(.top, 40)
        } else {
            ContentUnavailableView {
                Label(String(localized: "没有可显示的模型"), systemImage: "square.stack.3d.up.slash")
            } description: {
                Text(String(localized: "当前供应商筛选下没有账号。"))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 40)
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                withAnimation(.snappy) {
                    editMode = isEditing ? .inactive : .active
                }
            } label: {
                Image(systemName: isEditing ? "checkmark" : "arrow.up.arrow.down")
            }
            .disabled(store.accounts.isEmpty || isBrowsing)
            .accessibilityLabel(isEditing ? String(localized: "完成排序") : String(localized: "排序"))
            .accessibilityHint(isBrowsing ? String(localized: "清除搜索后可排序") : (isEditing ? String(localized: "退出排序并保存") : String(localized: "进入排序模式")))
            .accessibilityIdentifier("model-order-toggle")

            Button {
                let expanded = !allExpanded
                withAnimation(.sectionCollapse) {
                    collapse.setAll(
                        expanded: expanded,
                        providers: providers,
                        accounts: accounts.map(\.id)
                    )
                }
            } label: {
                Image(systemName: allExpanded ? "rectangle.compress.vertical" : "rectangle.expand.vertical")
            }
            .disabled(store.accounts.isEmpty || isEditing)
            .accessibilityLabel(allExpanded ? String(localized: "全部收起") : String(localized: "全部展开"))
            .accessibilityIdentifier("model-collapse-all")

            Button {
                let targets = refreshTargets
                Task { await modelStore.refresh(targets) }
            } label: {
                Label(String(localized: "刷新模型"), systemImage: "arrow.clockwise")
            }
            .disabled(modelStore.isRefreshing || store.accounts.isEmpty || isEditing)
            .accessibilityIdentifier("model-refresh-all")
        }
    }

    // MARK: - 数据

    private func visibleModels(for account: Account) -> [ModelInfo] {
        let models = modelStore.catalog(for: account)?.models ?? []
        guard !query.isEmpty else { return models }
        return models.filter { $0.matchesSearch(query) }
    }

    private func endEditingForBrowsing() {
        guard isBrowsing, isEditing else { return }
        // 搜索或筛选时退出排序不做动画，避免过滤过程中整段列表跟着动画跳动。
        editMode = .inactive
    }

    private func handleAppear() {
        modelStore.prune(keeping: Set(store.accounts.map(\.id)))
        if let selectedProvider, !providers.contains(selectedProvider) {
            self.selectedProvider = nil
        }
        Task { await modelStore.refreshStale(store.accounts) }
    }
}

// MARK: - 子视图

private struct ProviderGroup: Identifiable {
    var provider: ProviderID
    var accounts: [Account]

    var id: ProviderID { provider }
}

private struct ModelSelection: Identifiable {
    var account: Account
    var model: ModelInfo

    var id: String { "\(account.id.uuidString)/\(model.modelID)" }
}

private struct AccountModelSection: View {
    let account: Account
    let catalog: AccountModelCatalog?
    let models: [ModelInfo]
    let isRefreshing: Bool
    let isExpanded: Bool
    var onToggle: (() -> Void)?
    var onRefresh: () -> Void
    var onSelect: (ModelInfo) -> Void

    var body: some View {
        CollapsibleSectionView(
            isExpanded: isExpanded,
            onToggle: onToggle,
            identifier: "model-account-\(account.name)"
        ) {
            header
        } trailing: {
            trailing
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                if let issue = catalog?.issue {
                    issueBanner(issue)
                }
                content
            }
        }
        .tokenCard(padding: 14)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(account.name)
                .font(.headline)
                .lineLimit(1)
            Text(String(localized: "\(models.count) 个模型"))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            if catalog?.issue != nil {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .accessibilityLabel(String(localized: "加载失败"))
            }
            if isRefreshing {
                ProgressView()
                    .controlSize(.mini)
            }
            Spacer(minLength: 4)
        }
    }

    private var trailing: some View {
        HStack(spacing: 8) {
            if let fetchedAt = catalog?.fetchedAt {
                Text(Format.relative(fetchedAt))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Button(action: onRefresh) {
                Image(systemName: "arrow.clockwise")
                    .font(.footnote.weight(.semibold))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isRefreshing)
            .accessibilityLabel(String(localized: "刷新 \(account.name) 的模型列表"))
        }
    }

    @ViewBuilder
    private var content: some View {
        if models.isEmpty {
            if isRefreshing {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(String(localized: "正在加载模型…"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            } else if catalog?.issue != nil {
                Text(String(localized: "暂无缓存数据"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 2)
            } else if catalog == nil {
                Text(String(localized: "尚未加载，点击刷新获取模型列表。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 2)
            } else {
                Text(String(localized: "该账号没有返回模型。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 2)
            }
        } else {
            VStack(spacing: 0) {
                ForEach(Array(models.enumerated()), id: \.offset) { index, model in
                    Button {
                        onSelect(model)
                    } label: {
                        ModelRowView(model: model)
                    }
                    .buttonStyle(.plain)
                    if index < models.count - 1 {
                        Divider()
                    }
                }
            }
        }
    }

    private func issueBanner(_ issue: UsageIssue) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.orange)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(issue.kind.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
                Text(issue.displayMessage)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.orange.opacity(0.10))
        )
    }
}
