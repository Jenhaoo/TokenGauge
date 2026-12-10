import SwiftUI

/// 手表首页：按紧迫度列出账号；空态与过期时引导回到 iPhone 刷新，绝不显示 0%。
struct WatchRootView: View {
    @Bindable var session: WatchSessionController

    @Environment(\.scenePhase) private var scenePhase
    @State private var path: [UUID] = []
    @State private var pendingAccountID: UUID?

    var body: some View {
        NavigationStack(path: $path) {
            content
                .navigationTitle("TokenGauge")
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            session.requestRefresh()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .disabled(session.isRequestingRefresh)
                        .accessibilityLabel(String(localized: "请求 iPhone 刷新"))
                    }
                }
                .navigationDestination(for: UUID.self) { id in
                    if let account = account(withID: id) {
                        WatchAccountDetailView(
                            account: account,
                            displayMode: displayMode,
                            lastSyncedAt: session.snapshot?.updatedAt
                        )
                    }
                }
        }
        .onOpenURL { url in
            guard let id = WatchShared.DeepLink.accountID(from: url) else { return }
            pendingAccountID = id
            openPendingAccountIfPossible()
        }
        .onChange(of: session.snapshot) { _, _ in
            openPendingAccountIfPossible()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            session.reloadFromStore()
            session.requestRefresh()
            openPendingAccountIfPossible()
        }
        .task {
            session.activate()
            openPendingAccountIfPossible()
        }
    }

    @ViewBuilder
    private var content: some View {
        if let snapshot = session.snapshot, !snapshot.accounts.isEmpty {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                List {
                    if snapshot.isStale(now: context.date) {
                        Section {
                            WatchStaleBanner(lastSyncedAt: snapshot.updatedAt, now: context.date)
                        }
                    }
                    Section {
                        ForEach(snapshot.rankedAccounts) { account in
                            NavigationLink(value: account.id) {
                                WatchAccountRow(
                                    account: account,
                                    displayMode: snapshot.effectiveDisplayMode,
                                    now: context.date
                                )
                            }
                        }
                    }
                }
            }
        } else {
            WatchEmptyState(isRequesting: session.isRequestingRefresh) {
                session.requestRefresh()
            }
        }
    }

    private var displayMode: QuotaDisplayMode {
        session.snapshot?.effectiveDisplayMode ?? .used
    }

    private func account(withID id: UUID) -> WidgetAccountSnapshot? {
        session.snapshot?.accounts.first { $0.id == id }
    }

    private func openPendingAccountIfPossible() {
        guard let pendingAccountID, account(withID: pendingAccountID) != nil else { return }
        path = [pendingAccountID]
        self.pendingAccountID = nil
    }
}

private struct WatchAccountRow: View {
    let account: WidgetAccountSnapshot
    let displayMode: QuotaDisplayMode
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(account.name)
                    .font(.headline)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(QuotaDisplayFormatter(mode: displayMode).percentText(forUsed: account.worstWindow?.usedPercent))
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(account.urgencyColor)
            }
            Text(account.windowTitleDisplay ?? String(localized: "额度"))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if let countdown = account.countdownText(now: now) {
                Text(countdown)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(account.accessibilityDescription(now: now, mode: displayMode))
    }
}

private struct WatchStaleBanner: View {
    let lastSyncedAt: Date
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(String(localized: "请在 iPhone 上刷新"), systemImage: "iphone")
                .font(.caption2)
                .foregroundStyle(.orange)
            Text(String(localized: "上次同步 \(Format.relative(lastSyncedAt, now: now))"))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct WatchEmptyState: View {
    let isRequesting: Bool
    let onRequest: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "iphone")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text(String(localized: "在 iPhone 上打开 TokenGauge 刷新"))
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button(action: onRequest) {
                Label(String(localized: "请求 iPhone 刷新"), systemImage: "arrow.clockwise")
            }
            .disabled(isRequesting)
        }
        .padding()
    }
}
