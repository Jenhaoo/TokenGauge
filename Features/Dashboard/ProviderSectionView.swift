import SwiftUI
import UIKit

struct ProviderSectionView: View {
    let section: ProviderSection
    let store: UsageStore
    var onAdd: (ProviderID) -> Void
    var onRename: (Account) -> Void
    var onDelete: (Account) -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        Section {
            ForEach(section.accounts) { account in
                row(for: account)
                    .tag(account.id)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        // 凭证尚未送达的账号不在滑动菜单里提供删除，避免误删。
                        if !store.isPendingSync(account) {
                            Button(role: .destructive) {
                                onDelete(account)
                            } label: {
                                Label(String(localized: "删除"), systemImage: "trash")
                            }
                        }
                        Button {
                            onRename(account)
                        } label: {
                            Label(String(localized: "重命名"), systemImage: "pencil")
                        }
                        .tint(.blue)
                    }
            }
        } header: {
            HStack(spacing: 8) {
                ProviderBadgeView(provider: section.provider, size: 22)
                Text(section.provider.displayName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("\(section.accounts.count)")
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.primary.opacity(0.07)))
                Spacer()
                Button {
                    onAdd(section.provider)
                } label: {
                    Image(systemName: "plus")
                        .font(.footnote.weight(.semibold))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.providerTint(section.provider))
                .accessibilityLabel(String(localized: "添加 \(section.provider.displayName) 账号"))
            }
            .textCase(nil)
            .padding(.vertical, 2)
        }
    }

    /// 单栏（iPhone 折叠）布局用显式 NavigationLink 推入详情：
    /// 每次点击都是一次新的导航，不依赖 selection 值是否变化；
    /// 展开布局仍由 List 的 selection 驱动，保留侧栏选中高亮。
    @ViewBuilder
    private func row(for account: Account) -> some View {
        let content = AccountRowView(
            account: account,
            snapshot: store.snapshot(for: account),
            mode: store.displayMode,
            isRefreshing: store.refreshingAccountIDs.contains(account.id),
            isPendingSync: store.isPendingSync(account)
        )
        if horizontalSizeClass == .compact {
            NavigationLink(value: account.id) { content }
                .accessibilityIdentifier("account-row-\(account.name)")
        } else {
            content
        }
    }
}
