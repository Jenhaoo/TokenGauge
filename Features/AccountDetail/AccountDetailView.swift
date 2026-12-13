import SwiftUI
import UIKit

struct AccountDetailView: View {
    let store: UsageStore
    let accountID: UUID

    @State private var renameText = ""
    @State private var showingRename = false
    @State private var showingDelete = false
    @State private var errorMessage: String?
    @State private var toastMessage: String?
    @State private var toastTask: Task<Void, Never>?

    private var account: Account? { store.account(withID: accountID) }
    private var snapshot: UsageSnapshot? {
        account.flatMap { store.snapshot(for: $0) }
    }

    var body: some View {
        Group {
            if let account {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        header(account)
                        if store.isPendingSync(account) {
                            pendingSyncCard
                        } else {
                            if let issue = snapshot?.issue {
                                issueBanner(issue)
                            }
                            if let balance = snapshot?.usage.balance {
                                if account.provider == .newapi {
                                    NewAPIBalanceCardView(balance: balance)
                                } else {
                                    BalanceCardView(balance: balance)
                                }
                            }
                            if let usage = snapshot?.usage, !usage.windows.isEmpty {
                                QuotaSummaryCardView(usage: usage, mode: store.displayMode)
                            } else if snapshot == nil && account.provider != .custom {
                                loadingCard
                            } else if snapshot?.usage.balance == nil {
                                Text(account.provider == .custom
                                    ? AccountQuotaStatus.notProvided.title
                                    : String(localized: "暂无额度数据"))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .tokenCard()
                            }
                            historyEntry(account)
                            if let notes = snapshot?.usage.notes, !notes.isEmpty {
                                notesCard(notes)
                            }
                        }
                        metadata(account)
                    }
                    .frame(maxWidth: 700, alignment: .leading)
                    .padding(20)
                    .frame(maxWidth: .infinity)
                }
                .overlay(alignment: .top) {
                    toastOverlay
                }
                .background(Color(uiColor: .systemGroupedBackground))
                .navigationTitle(account.name)
                .toolbar { toolbar(account) }
                .refreshable { await store.refresh(account) }
                .alert(String(localized: "重命名账号"), isPresented: $showingRename) {
                    TextField(String(localized: "账号名称"), text: $renameText)
                    Button(String(localized: "保存")) { store.rename(account, to: renameText) }
                    Button(String(localized: "取消"), role: .cancel) {}
                }
                .confirmationDialog(String(localized: "删除账号？"), isPresented: $showingDelete) {
                    Button(String(localized: "删除 \(account.name)"), role: .destructive) {
                        do {
                            try store.delete(account)
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                    Button(String(localized: "取消"), role: .cancel) {}
                } message: {
                    Text(String(localized: "该账号在钥匙串中的凭证也会一并删除。"))
                }
                .alert(String(localized: "操作失败"), isPresented: errorBinding) {
                    Button(String(localized: "好")) { errorMessage = nil }
                } message: {
                    Text(errorMessage ?? String(localized: "请稍后重试"))
                }
            } else {
                ContentUnavailableView(String(localized: "账号已删除"), systemImage: "person.crop.circle.badge.xmark")
            }
        }
    }

    // MARK: - 区块

    private func header(_ account: Account) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                ProviderBadgeView(provider: account.provider, size: 54)
                VStack(alignment: .leading, spacing: 4) {
                    Text(account.name)
                        .font(.title2.bold())
                    Text(account.provider.displayName)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                statusChip
            }

            HStack(spacing: 6) {
                badge(account.provider.summary, color: Theme.muted)
                if let plan = snapshot?.usage.plan {
                    badge(plan, color: Theme.providerTint(account.provider))
                }
                if let region = account.configuration.regionTitle {
                    badge(region, color: Theme.muted)
                }
            }

            Label(String(localized: "最近刷新 \(Format.relative(snapshot?.fetchedAt))"), systemImage: "clock.arrow.circlepath")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .tokenCard()
    }

    private var statusChip: some View {
        let hasIssue = snapshot?.issue != nil
        return Label(
            hasIssue ? (snapshot?.issue?.kind.title ?? String(localized: "异常")) : String(localized: "正常"),
            systemImage: hasIssue ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"
        )
        .font(.caption.weight(.semibold))
        .foregroundStyle(hasIssue ? Color.orange : Color.green)
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(
            Capsule().fill((hasIssue ? Color.orange : Color.green).opacity(0.12))
        )
    }

    private func issueBanner(_ issue: UsageIssue) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .font(.title3)
            VStack(alignment: .leading, spacing: 4) {
                Text(issue.kind.title)
                    .font(.subheadline.weight(.semibold))
                Text(issue.displayMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(String(localized: "\(Format.relative(issue.occurredAt))尝试刷新；下方保留上一次成功数据。"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button(String(localized: "重试")) {
                if let account { Task { await store.refresh(account) } }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.orange.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.25), lineWidth: 1)
        )
    }

    private var pendingSyncCard: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "icloud.and.arrow.down")
                .font(.title3)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: "等待 iCloud 同步"))
                    .font(.subheadline.weight(.semibold))
                Text(String(localized: "账号元数据已收到，但凭证尚未通过 iCloud 钥匙串送达。请确认两台设备使用相同签名身份安装，并在系统设置中开启 iCloud 钥匙串。"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.secondary.opacity(0.08))
        )
        .accessibilityIdentifier("pending-sync-card")
    }

    private var loadingCard: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text(String(localized: "正在读取额度…"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .tokenCard()
    }

    private func historyEntry(_ account: Account) -> some View {
        NavigationLink {
            HistoryView(store: store, accountID: account.id)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "chart.xyaxis.line")
                    .font(.title3)
                    .foregroundStyle(Theme.providerTint(account.provider))
                    .frame(width: 36, height: 36)
                    .background(
                        Circle().fill(Theme.providerTint(account.provider).opacity(0.12))
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "使用趋势"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(String(localized: "查看额度消耗曲线与耗尽预测"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .tokenCard()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("history-entry")
    }

    private func notesCard(_ notes: [UsageNote]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "附加信息"))
                .font(.headline)
            ForEach(notes) { note in
                HStack {
                    Text(note.displayLabel)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(note.displayValue)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                }
                .font(.subheadline)
            }
        }
        .tokenCard()
    }

    @ToolbarContentBuilder
    private func toolbar(_ account: Account) -> some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                Task { await store.refresh(account) }
            } label: {
                Label(String(localized: "刷新额度"), systemImage: "arrow.clockwise")
            }
            .disabled(store.refreshingAccountIDs.contains(account.id) || store.isPendingSync(account))
            .accessibilityLabel(String(localized: "刷新额度"))
            .accessibilityIdentifier("detail-refresh-toolbar")

            if !store.isPendingSync(account) {
                CopyKeyButton(account: account, onResult: showToast)
            }

            Menu {
                Button {
                    renameText = account.name
                    showingRename = true
                } label: {
                    Label(String(localized: "重命名"), systemImage: "pencil")
                }
                Button(role: .destructive) {
                    showingDelete = true
                } label: {
                    Label(String(localized: "删除账号"), systemImage: "trash")
                }
            } label: {
                Label(String(localized: "更多"), systemImage: "ellipsis")
            }
            .accessibilityLabel(String(localized: "更多"))
            .accessibilityIdentifier("detail-more")
        }
    }

    @ViewBuilder
    private var toastOverlay: some View {
        if let toastMessage {
            Text(toastMessage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    Capsule().fill(Color(uiColor: .secondarySystemGroupedBackground))
                )
                .overlay(
                    Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                .padding(.top, 8)
                .allowsHitTesting(false)
                .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    private func showToast(_ message: String) {
        toastTask?.cancel()
        withAnimation(.easeInOut(duration: 0.18)) {
            toastMessage = message
        }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.18)) {
                toastMessage = nil
            }
        }
    }

    private func metadata(_ account: Account) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "账号信息"))
                .font(.headline)
            metaRow(String(localized: "凭证"), value: credentialSummary(account))
            metaRow(String(localized: "数据来源"), value: dataSourceName(account))
            if account.provider == .newapi, let baseURL = account.configuration.baseURL {
                metaRow(String(localized: "实例"), value: baseURL)
            } else if account.provider == .custom, let baseURL = account.configuration.baseURL {
                metaRow(String(localized: "站点"), value: baseURL)
                metaRow(
                    String(localized: "模型列表"),
                    value: CustomSite.modelListPath(for: account.configuration)
                )
            } else if account.provider.supportsBaseURLOverride, let baseURL = account.configuration.baseURL {
                metaRow(String(localized: "接入地址"), value: baseURL)
            }
            metaRow(String(localized: "添加时间"), value: account.createdAt.formatted(.dateTime.year().month().day().hour().minute()))
            metaRow(String(localized: "存储位置"), value: store.iCloud.isEnabled
                ? String(localized: "iCloud 钥匙串（端到端加密）")
                : String(localized: "本机 Keychain（不同步 iCloud）"))
        }
        .tokenCard()
    }

    private func metaRow(_ title: String, value: String) -> some View {
        HStack(alignment: .top) {
            Text(title)
                .foregroundStyle(.secondary)
                .frame(width: 92, alignment: .leading)
            Text(value)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.subheadline)
    }

    private func credentialSummary(_ account: Account) -> String {
        switch account.provider.credentialKind {
        case .oauthJSON:
            String(localized: "OAuth 凭证（过期自动刷新）")
        case .apiKey:
            "API Key"
        }
    }

    private func dataSourceName(_ account: Account) -> String {
        account.provider == .custom
            ? String(localized: "自定义站点 OpenAI 兼容接口")
            : String(localized: "\(account.provider.displayName) 官方接口")
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.12)))
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }
}
