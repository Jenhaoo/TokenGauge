import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: UsageStore
    let orderStore: OrderStore
    let gate: FaceIDGate

    @AppStorage(SettingsKeys.lockOnLaunch) private var lockOnLaunch = false
    @AppStorage(SettingsKeys.quotaAlertThreshold) private var quotaAlertThreshold = 80
    @AppStorage(SettingsKeys.quotaLiveActivityEnabled) private var liveActivityEnabled = true
    @AppStorage(SettingsKeys.backgroundRefreshEnabled) private var backgroundRefreshEnabled = true
    @AppStorage(SettingsKeys.backgroundRefreshInterval) private var backgroundRefreshInterval = 60
    @State private var notificationSettings = QuotaNotificationSettings()
    @State private var didAppear = false
    @State private var showingResetOrder = false

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        guard let short = info?["CFBundleShortVersionString"] as? String,
              let build = info?["CFBundleVersion"] as? String else {
            return "—"
        }
        return "\(short) (\(build))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(isOn: iCloudSyncBinding) {
                        Label(String(localized: "通过 iCloud 同步"), systemImage: "icloud")
                    }
                    .disabled(!store.iCloud.availability.isAvailable)
                    .accessibilityIdentifier("icloud-sync-toggle")

                    if !store.iCloud.availability.isAvailable {
                        Label(ICloudSyncError.unavailableMessage, systemImage: "exclamationmark.icloud")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }

                    if let message = store.syncErrorMessage {
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                } header: {
                    Text(String(localized: "iCloud 同步"))
                } footer: {
                    Text(String(localized: "凭证与账号元数据以端到端加密的 Keychain 条目通过 iCloud 钥匙串同步，不需要 iCloud Drive 或 CloudKit 权限。只有使用相同签名身份（同一钥匙串访问组）安装的设备才能互相看到；换证书或团队签名后不会同步。折叠状态等界面偏好仍只保存在本机。"))
                }

                Section {
                    Toggle(isOn: $lockOnLaunch) {
                        Label(String(localized: "启动时锁定"), systemImage: gate.symbolName)
                    }
                    .accessibilityIdentifier("lock-toggle")

                    if lockOnLaunch {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: gate.canEvaluate ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                                .foregroundStyle(gate.canEvaluate ? Color.green : Color.orange)
                            Text(
                                gate.canEvaluate
                                    ? String(localized: "下次启动时使用\(gate.biometryLabel)解锁；不可用时回退设备密码。")
                                    : String(localized: "当前设备尚未设置生物识别或密码，启用后可能无法解锁。请先在系统设置中完成设置。")
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text(String(localized: "安全"))
                } footer: {
                    Text(String(localized: "凭证保存在 Keychain；开启 iCloud 同步后由 iCloud 钥匙串端到端加密同步，未开启时仅本机可读（AfterFirstUnlockThisDeviceOnly）。不写日志。"))
                }

                Section {
                    Toggle(isOn: quotaAlertsBinding) {
                        Label(String(localized: "额度预警"), systemImage: "bell.badge")
                    }
                    .accessibilityIdentifier("quota-alert-toggle")

                    Picker(String(localized: "预警阈值"), selection: $quotaAlertThreshold) {
                        ForEach(QuotaAlertEvaluator.allowedThresholds, id: \.self) { value in
                            Text("\(value)%").tag(value)
                        }
                    }
                    .accessibilityIdentifier("quota-alert-threshold")

                    Toggle(isOn: $liveActivityEnabled) {
                        Label(String(localized: "实时活动"), systemImage: "livephoto")
                    }
                    .disabled(!notificationSettings.isEnabled)
                    .accessibilityIdentifier("quota-live-activity-toggle")

                    if let message = notificationSettings.permissionMessage {
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("quota-alert-permission-message")
                    }
                } header: {
                    Text(String(localized: "额度预警"))
                } footer: {
                    Text(String(localized: "额度达到阈值时发送本地通知，同一个窗口周期只提醒一次；超过 100% 时提醒已超额。实时活动会在锁屏与灵动岛显示剩余额度与重置倒计时，需要先开启额度预警；iOS 对单次实时活动有时长限制，到期后会自动结束。"))
                }

                Section {
                    Toggle(isOn: $backgroundRefreshEnabled) {
                        Label(String(localized: "后台刷新"), systemImage: "arrow.clockwise")
                    }
                    .accessibilityIdentifier("bg-refresh-toggle")

                    if backgroundRefreshEnabled {
                        Picker(String(localized: "刷新间隔"), selection: $backgroundRefreshInterval) {
                            ForEach(BackgroundRefreshController.allowedIntervals, id: \.self) { minutes in
                                Text(intervalTitle(minutes)).tag(minutes)
                            }
                        }
                        .accessibilityIdentifier("bg-refresh-interval")
                    }
                } header: {
                    Text(String(localized: "后台刷新"))
                } footer: {
                    Text(String(localized: "iOS 会根据电量与使用习惯决定实际运行时间，可能晚于所选间隔；后台刷新用于更新额度、历史与小组件快照。"))
                }

                Section {
                    Button(role: .destructive) {
                        showingResetOrder = true
                    } label: {
                        Label(String(localized: "恢复默认排序"), systemImage: "arrow.counterclockwise")
                    }
                    .accessibilityIdentifier("reset-order-button")
                } header: {
                    Text(String(localized: "显示顺序"))
                } footer: {
                    Text(String(localized: "供应商与账号顺序由仪表盘和模型页的「排序」共同设置，只保存在本机。恢复默认后按供应商注册顺序与账号添加顺序显示。"))
                }

                Section {
                    Picker(String(localized: "额度显示"), selection: displayModeBinding) {
                        ForEach(QuotaDisplayMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("quota-display-mode")
                } header: {
                    Text(String(localized: "额度显示"))
                } footer: {
                    Text(String(localized: "「已用」显示已消耗比例；「剩余」显示还能使用的比例，进度条同步反向填充。颜色与额度预警始终按已用比例判断，不受此处选择影响。"))
                }

                Section {
                    infoRow(String(localized: "版本"), value: appVersion)
                    infoRow(String(localized: "供应商"), value: String(localized: "\(ProviderID.allCases.count) 家"))
                    infoRow(String(localized: "最低系统"), value: "iOS 27.2")
                    infoRow(String(localized: "账号数"), value: "\(store.accounts.count)")
                    infoRow(String(localized: "最近刷新"), value: Format.relative(store.lastRefreshed))
                } header: {
                    Text(String(localized: "关于"))
                } footer: {
                    Text(String(localized: "TokenGauge 只在本机读取额度；可选通过 iCloud 钥匙串同步账号与凭证。"))
                }

                Section {
                } header: {
                    Text(String(localized: "小组件"))
                } footer: {
                    Text(String(localized: "主屏与锁屏小组件通过 App Group（group.com.aiciz.tokengauge）读取最近一次刷新的额度快照，不读取凭证、不联网。自签名安装通常无法获得 App Group 授权，此时小组件只显示「打开 TokenGauge 刷新数据」；只有签名保留该 App Group 时才会显示数据。"))
                }
            }
            .accessibilityIdentifier("settings-form")
            .navigationTitle(String(localized: "设置"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "完成")) { dismiss() }
                }
            }
            .onAppear {
                store.iCloud.refreshAvailability()
                if !didAppear {
                    didAppear = true
                    gate.refreshAvailability()
                }
            }
            .onChange(of: liveActivityEnabled) { _, enabled in
                guard !enabled else { return }
                Task { await QuotaLiveActivityController.shared.endAll() }
            }
            .onChange(of: backgroundRefreshEnabled) { _, _ in
                BackgroundRefreshController.shared.scheduleIfEnabled()
            }
            .onChange(of: backgroundRefreshInterval) { _, _ in
                BackgroundRefreshController.shared.scheduleIfEnabled()
            }
            .confirmationDialog(
                String(localized: "恢复默认排序？"),
                isPresented: $showingResetOrder,
                titleVisibility: .visible
            ) {
                Button(String(localized: "恢复默认排序"), role: .destructive) {
                    withAnimation(.snappy) {
                        orderStore.resetToDefault()
                    }
                }
                .accessibilityIdentifier("confirm-reset-order")
                Button(String(localized: "取消"), role: .cancel) {}
            } message: {
                Text(String(localized: "仪表盘与模型页的供应商、账号顺序都会恢复为默认。"))
            }
        }
    }

    private var displayModeBinding: Binding<QuotaDisplayMode> {
        Binding(
            get: { store.displayMode },
            set: { store.setDisplayMode($0) }
        )
    }

    private var quotaAlertsBinding: Binding<Bool> {
        Binding(
            get: { notificationSettings.isEnabled },
            set: { enabled in
                Task {
                    await notificationSettings.setEnabled(enabled)
                    if !enabled {
                        await QuotaLiveActivityController.shared.endAll()
                    }
                }
            }
        )
    }

    private func intervalTitle(_ minutes: Int) -> String {
        switch minutes {
        case 60: String(localized: "1 小时")
        case 120: String(localized: "2 小时")
        case 240: String(localized: "4 小时")
        default: String(localized: "\(minutes) 分钟")
        }
    }

    private var iCloudSyncBinding: Binding<Bool> {
        Binding(
            get: { store.iCloud.isEnabled },
            set: { store.setICloudSyncEnabled($0) }
        )
    }

    private func infoRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }
}
