import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct AddAccountView: View {
    private enum GeminiAuthMode: String, CaseIterable, Identifiable {
        case oauth
        case apiKey

        var id: String { rawValue }
        var title: String { self == .oauth ? String(localized: "OAuth 凭证") : "API Key" }
    }

    @Environment(\.dismiss) private var dismiss

    let store: UsageStore
    let initialProvider: ProviderID?

    @State private var provider: ProviderID
    @State private var name = ""
    @State private var credentialText: String
    @State private var newAPIBaseURL = ""
    @State private var providerBaseURL = ""
    @State private var customBaseURL = ""
    @State private var customModelsPath = ""
    @State private var geminiAuthMode: GeminiAuthMode = .oauth
    @State private var kimiRegion = "china"
    @State private var zaiPlatform = "zai"
    @State private var alibabaRegion = "intl"
    @State private var errorMessage: String?
    @State private var importNotice: String?
    @State private var showingFileImporter = false
    @State private var isSaving = false
    @State private var oauthBrowser = OAuthBrowser()
    @State private var claudeOAuthPending: ClaudeOAuthLogin.Pending?
    @State private var claudeOAuthCode = ""
    @State private var claudeOAuthError: String?
    @State private var claudeOAuthNotice: String?
    @State private var claudeOAuthSubmitting = false
    @State private var showingClaudeOAuthPaste = false
    @State private var codexDevicePending: CodexDeviceLogin.Pending?
    @State private var codexDeviceError: String?
    @State private var codexDeviceNotice: String?
    @State private var codexDevicePolling = false
    @State private var codexDeviceSaving = false
    @State private var showingCodexDevice = false
    @State private var codexPollTask: Task<Void, Never>?

    init(store: UsageStore, initialProvider: ProviderID?, initialDraft: CredentialImporter.Draft? = nil) {
        self.store = store
        self.initialProvider = initialProvider
        _provider = State(initialValue: initialDraft?.provider ?? initialProvider ?? .claude)
        _credentialText = State(initialValue: initialDraft?.credentialText ?? "")
        _importNotice = State(
            initialValue: initialDraft.map { String(localized: "已从文件导入 \($0.provider.shortName) 凭证，确认后点保存。") }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                importSection
                providerSection
                accountSection
                credentialSection
                configurationSection
                securitySection
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(String(localized: "添加账号"))
            .fileImporter(
                isPresented: $showingFileImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    importCredential(from: url)
                case .failure(let error):
                    if (error as NSError).code != NSUserCancelledError {
                        errorMessage = error.localizedDescription
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "取消")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "保存")) { save() }
                        .disabled(!canSave || isSaving)
                        .accessibilityIdentifier("save-account")
                }
            }
            .sheet(isPresented: $showingClaudeOAuthPaste) {
                claudeOAuthPasteSheet
            }
            .sheet(isPresented: $showingCodexDevice) {
                codexDeviceSheet
            }
        }
    }

    // MARK: - 供应商

    private var providerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(ProviderCategory.allCases) { category in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(category.displayName)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 148), spacing: 10)],
                            spacing: 10
                        ) {
                            ForEach(ProviderID.allCases.filter { $0.category == category }) { item in
                                providerButton(item)
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 4)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            .listRowBackground(Color.clear)
        }
    }

    private func providerButton(_ item: ProviderID) -> some View {
        let selected = provider == item
        return Button {
            if provider != item {
                providerBaseURL = ""
            }
            provider = item
            errorMessage = nil
        } label: {
            HStack(spacing: 10) {
                ProviderBadgeView(provider: item, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.shortName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(item.summary)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(selected ? Theme.providerTint(item).opacity(0.12) : Color.primary.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        selected ? Theme.providerTint(item).opacity(0.7) : Color.primary.opacity(0.06),
                        lineWidth: selected ? 1.5 : 1
                    )
            )
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.providerTint(item))
                        .padding(8)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("provider-\(item.rawValue)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: - 账号

    private var accountSection: some View {
        Section {
            TextField(provider == .custom ? String(localized: "账号名称") : String(localized: "账号名称（可选）"), text: $name)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("account-name-field")
        } header: {
            Text(String(localized: "账号"))
        } footer: {
            if provider == .custom {
                Text(String(localized: "自定义站点需要填写账号名称与 Base URL；同一站点可添加多个账号，各自独立配置。"))
            } else {
                Text(String(localized: "同一供应商可以添加多个账号，每个账号独立刷新与显示。"))
            }
        }
    }

    // MARK: - 凭证

    private var importSection: some View {
        Section {
            Button {
                showingFileImporter = true
            } label: {
                Label(String(localized: "从文件导入"), systemImage: "doc.badge.plus")
            }
            .accessibilityIdentifier("import-file-button")

            if let importNotice {
                Label(importNotice, systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
            }
        } footer: {
            Text(String(localized: "从「文件」选择 auth.json、.credentials.json 或 oauth_creds.json，TokenGauge 会自动识别供应商并预填。"))
                .font(.caption2)
        }
    }

    private var credentialSection: some View {
        Section {
            if provider == .custom {
                TextField("Base URL", text: $customBaseURL, prompt: Text("https://relay.example.com/v1"))
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("custom-base-url-field")

                TextField(
                    String(localized: "模型列表路径（可选）"),
                    text: $customModelsPath,
                    prompt: Text(CustomSite.defaultModelListPath)
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("custom-models-path-field")
            }

            if provider == .newapi {
                TextField("Base URL", text: $newAPIBaseURL, prompt: Text("https://api.example.com"))
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("newapi-base-url-field")
            }

            if provider.supportsBaseURLOverride {
                TextField(String(localized: "Base URL（可选）"), text: $providerBaseURL, prompt: Text(providerBaseURLDefault))
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("base-url-field")
            }

            if provider == .gemini {
                Picker(String(localized: "凭证类型"), selection: $geminiAuthMode) {
                    ForEach(GeminiAuthMode.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)
            }

            if provider == .claude {
                Button {
                    beginClaudeOAuthLogin()
                } label: {
                    Label(String(localized: "使用 Claude 账号登录"), systemImage: "key.fill")
                }
                .accessibilityIdentifier("claude-oauth-login-button")

                Text(String(localized: "浏览器登录复用 Claude Code 的授权（第三方客户端），登录页可能显示 Claude Code。"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("claude-oauth-note")

                if let claudeOAuthError, !showingClaudeOAuthPaste {
                    Label(claudeOAuthError, systemImage: "exclamationmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("claude-oauth-error")
                }

                if let claudeOAuthNotice, !showingClaudeOAuthPaste {
                    Label(claudeOAuthNotice, systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("claude-oauth-notice")
                }
            }

            if provider == .codex {
                Button {
                    beginCodexOAuthLogin()
                } label: {
                    Label(String(localized: "使用 ChatGPT 账号登录"), systemImage: "key.fill")
                }
                .disabled(codexDevicePolling || codexDeviceSaving)
                .accessibilityIdentifier("codex-oauth-login-button")

                Text(String(localized: "浏览器登录复用 Codex CLI 的授权（第三方客户端），登录页可能显示 ChatGPT/Codex，并需要通过人机校验。"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("codex-oauth-note")

                if codexDevicePolling && !showingCodexDevice {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text(String(localized: "正在获取登录码…"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if let codexDeviceError, !showingCodexDevice {
                    Label(codexDeviceError, systemImage: "exclamationmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("codex-oauth-error")
                }

                if let codexDeviceNotice, !showingCodexDevice {
                    Label(codexDeviceNotice, systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("codex-oauth-notice")
                }
            }

            if provider.credentialKind == .oauthJSON && !(provider == .gemini && geminiAuthMode == .apiKey) {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $credentialText)
                        .font(.system(.caption, design: .monospaced))
                        .frame(minHeight: 110)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("credential-editor")

                    if credentialText.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(credentialPlaceholderLines, id: \.self) { line in
                                Text(line)
                            }
                        }
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 5)
                        .padding(.top, 8)
                        .allowsHitTesting(false)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("credential-editor-placeholder")
                    }
                }
            } else {
                SecureField(secureFieldPlaceholder, text: $credentialText)
                    .textContentType(.password)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("credential-editor")
            }

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        } header: {
            Text(String(localized: "凭证"))
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text(credentialHint)
                if provider == .custom {
                    Text(String(localized: "OpenAI 兼容站点：模型列表请求 GET <Base URL><模型列表路径>，默认 /models。Base URL 可带 /v1，例如 https://relay.example.com/v1。本版不读取余额或额度。"))
                }
                if provider.supportsBaseURLOverride {
                    Text(String(localized: "Base URL 留空使用官方默认地址；填写自建镜像或代理后会替换该供应商的固定接入地址，用量与模型列表都会使用。Kimi 与订阅类账号不支持覆盖。"))
                }
            }
            .font(.caption2)
        }
    }

    private var claudeOAuthPasteSheet: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $claudeOAuthCode)
                        .font(.system(.caption, design: .monospaced))
                        .frame(minHeight: 120)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("claude-oauth-paste-editor")

                    if claudeOAuthSubmitting {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text(String(localized: "正在换取登录凭证…"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if let claudeOAuthError {
                        Label(claudeOAuthError, systemImage: "exclamationmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("claude-oauth-sheet-error")
                    }
                } header: {
                    Text(String(localized: "粘贴授权码"))
                } footer: {
                    Text(String(localized: "复制浏览器页面上显示的完整内容，包含 # 和后面的 state。凭证只写入本机 Keychain，不会显示或记录 token。"))
                        .font(.caption2)
                }
            }
            .navigationTitle(String(localized: "粘贴授权码"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "取消")) { cancelClaudeOAuth() }
                        .disabled(claudeOAuthSubmitting)
                        .accessibilityIdentifier("claude-oauth-cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "完成")) { submitClaudeOAuthCode() }
                        .disabled(
                            claudeOAuthCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || claudeOAuthSubmitting
                        )
                        .accessibilityIdentifier("claude-oauth-submit")
                }
            }
            .interactiveDismissDisabled(claudeOAuthSubmitting)
        }
    }

    private var codexDeviceSheet: some View {
        NavigationStack {
            Form {
                Section {
                    if let pending = codexDevicePending {
                        Text(pending.userCode)
                            .font(.system(size: 34, weight: .semibold, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .center)
                            .textSelection(.enabled)
                            .accessibilityIdentifier("codex-oauth-user-code")

                        Button {
                            openCodexVerificationPage()
                        } label: {
                            Label(String(localized: "打开验证页"), systemImage: "safari")
                        }
                        .accessibilityIdentifier("codex-oauth-open-verification")
                    } else if let codexDeviceError {
                        Label(codexDeviceError, systemImage: "exclamationmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("codex-oauth-sheet-error")

                        Button(String(localized: "重试")) { retryCodexOAuth() }
                            .accessibilityIdentifier("codex-oauth-retry")
                    } else {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text(String(localized: "正在获取登录码…"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text(String(localized: "在浏览器中输入此代码"))
                } footer: {
                    Text(String(localized: "验证页 15 分钟内有效。登录复用 Codex CLI 的授权（第三方客户端），页面可能显示 ChatGPT/Codex，并需要通过人机校验。凭证只写入本机 Keychain，不会显示或记录 token。"))
                        .font(.caption2)
                }

                if codexDevicePending != nil {
                    Section {
                        if codexDeviceSaving {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text(String(localized: "正在保存登录凭证…"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } else if codexDevicePolling {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text(String(localized: "等待你在浏览器中确认…"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .accessibilityIdentifier("codex-oauth-waiting")
                        }

                        if let codexDeviceError {
                            Label(codexDeviceError, systemImage: "exclamationmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.red)
                                .accessibilityIdentifier("codex-oauth-sheet-error")

                            Button(String(localized: "重新获取登录码")) { retryCodexOAuth() }
                                .accessibilityIdentifier("codex-oauth-retry")
                        }
                    }
                }
            }
            .navigationTitle(String(localized: "使用 ChatGPT 账号登录"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "取消")) { cancelCodexOAuth() }
                        .disabled(codexDeviceSaving)
                        .accessibilityIdentifier("codex-oauth-cancel")
                }
            }
            .interactiveDismissDisabled()
        }
    }

    /// 覆盖输入框里展示的官方默认地址。
    private var providerBaseURLDefault: String {
        switch provider {
        case .deepseek: DeepSeekBaseURL.defaultBaseURL.absoluteString
        case .deepinfra: DeepInfraBaseURL.defaultBaseURL.absoluteString
        case .openrouter: OpenRouterBaseURL.defaultBaseURL.absoluteString
        case .zai: ZAIBaseURL.defaultBaseURL(region: zaiPlatform).absoluteString
        case .alibaba: AlibabaBaseURL.defaultModelsBaseURL(region: alibabaRegion).absoluteString
        default: ""
        }
    }

    @ViewBuilder
    private var configurationSection: some View {
        if provider == .kimi {
            Section(String(localized: "区域")) {
                Picker(String(localized: "登录站点"), selection: $kimiRegion) {
                    Text(String(localized: "中国站（kimi.com）")).tag("china")
                    Text(String(localized: "国际站（kimi.ai）")).tag("international")
                }
            }
        } else if provider == .zai {
            Section(String(localized: "平台")) {
                Picker(String(localized: "API 平台"), selection: $zaiPlatform) {
                    Text("Z.ai（api.z.ai）").tag("zai")
                    Text(String(localized: "智谱（open.bigmodel.cn）")).tag("zhipu")
                    Text(String(localized: "智谱 Dev（dev.bigmodel.cn）")).tag("dev")
                }
            }
        } else if provider == .alibaba {
            Section(String(localized: "区域")) {
                Picker(String(localized: "控制台区域"), selection: $alibabaRegion) {
                    Text(String(localized: "国际站（alibabacloud.com）")).tag("intl")
                    Text(String(localized: "中国内地（aliyun.com）")).tag("cn")
                }
            }
        }
    }

    private var credentialPlaceholderLines: [String] {
        [String(localized: "在此粘贴 JSON 凭证")]
    }

    private var secureFieldPlaceholder: String {
        switch provider {
        case .deepseek: "sk-…"
        case .deepinfra: "DeepInfra API Key"
        case .openrouter: "OpenRouter Management Key"
        case .kimi: String(localized: "kimi-auth 会话令牌")
        case .zai: "Z.ai API Key"
        case .alibaba: "DashScope API Key"
        case .opencodeGo: "OpenCode Zen API Key"
        case .newapi: "sk-…"
        case .custom: "sk-…"
        case .gemini: "Google AI API Key"
        case .claude, .codex: String(localized: "访问令牌")
        }
    }

    private var credentialHint: String {
        switch provider {
        case .claude:
            String(localized: "在 Mac 上执行 cat ~/.claude/.credentials.json，把整份 JSON 粘贴到这里；过期时自动刷新。")
        case .codex:
            String(localized: "粘贴 ~/.codex/auth.json 的完整内容；令牌失效时自动刷新。")
        case .gemini:
            geminiAuthMode == .oauth
                ? String(localized: "粘贴 ~/.gemini/oauth_creds.json 的完整内容。Code Assist 配额需要 Google 登录凭证；API Key 仅用于尝试读取。")
                : String(localized: "输入 Google AI Studio API Key。注意：Code Assist 配额通常需要 OAuth 登录凭证，API Key 可能被拒绝。")
        case .deepseek:
            String(localized: "在 platform.deepseek.com/api_keys 创建密钥。余额会按充值余额与赠送余额分开展示。")
        case .deepinfra:
            String(localized: "在 deepinfra.com 控制台创建 API Key，并确保它具有 account:read 权限。余额以美元展示。")
        case .openrouter:
            String(localized: "需要 Management Key（openrouter.ai/settings/management-keys）。普通 API Key 会被 403 拒绝，且 Management Key 不应长期存放。")
        case .kimi:
            String(localized: "从浏览器 Cookie 中复制 kimi-auth 的值，并选择账号所在区域。区域不匹配会返回 401/403。")
        case .zai:
            String(localized: "在所选平台的 GLM Coding Plan 控制台创建 API Key，并确保平台与密钥一致。")
        case .alibaba:
            String(localized: "在阿里云百炼控制台订阅 Coding Plan 后创建 DashScope API Key，并选择对应区域。")
        case .opencodeGo:
            String(localized: "运行 opencode auth login 并选择 OpenCode Zen，或从 ~/.local/share/opencode/auth.json 取出 API Key。")
        case .newapi:
            String(localized: "填写自建 new-api 实例的站点根地址（可带或不带 /v1，App 会自动规范化）与 sk- 开头的 API Key。额度来自该实例的 billing 接口。")
        case .custom:
            String(localized: "填写 OpenAI 兼容站点的 Base URL 与 API Key。TokenGauge 会用 Bearer API Key 读取模型列表。")
        }
    }

    // MARK: - 安全

    private var securitySection: some View {
        Section {
        } footer: {
            Label(
                String(localized: "凭证只保存在 Keychain（每个账号一项）；开启 iCloud 同步后由 iCloud 钥匙串端到端加密同步，否则仅本机可读。TokenGauge 不会记录任何 token。"),
                systemImage: "lock.shield"
            )
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }

    // MARK: - Claude 浏览器登录

    private func beginClaudeOAuthLogin() {
        guard !claudeOAuthSubmitting else { return }
        claudeOAuthError = nil
        claudeOAuthNotice = nil
        do {
            let pending = try ClaudeOAuthLogin().start()
            claudeOAuthPending = pending
            claudeOAuthCode = ""

            #if DEBUG
            // UI 测试只验证入口与弹层，不打开系统浏览器，也不发起真实登录。
            if ProcessInfo.processInfo.arguments.contains("--oauth-ui-test") {
                showingClaudeOAuthPaste = true
                return
            }
            #endif

            Task {
                do {
                    try await oauthBrowser.open(pending.authorizationURL)
                } catch {
                    claudeOAuthError = error.localizedDescription
                    return
                }
                showingClaudeOAuthPaste = true
            }
        } catch {
            claudeOAuthError = error.localizedDescription
        }
    }

    private func cancelClaudeOAuth() {
        guard !claudeOAuthSubmitting else { return }
        showingClaudeOAuthPaste = false
        claudeOAuthPending = nil
        claudeOAuthCode = ""
        claudeOAuthError = nil
        claudeOAuthNotice = String(localized: "已取消 Claude 登录")
    }

    private func submitClaudeOAuthCode() {
        guard !claudeOAuthSubmitting, let pending = claudeOAuthPending else { return }
        let pasted = claudeOAuthCode
        claudeOAuthSubmitting = true
        claudeOAuthError = nil
        claudeOAuthNotice = nil
        Task {
            do {
                let credential = try await ClaudeOAuthLogin().exchange(
                    pastedCode: pasted,
                    pending: pending
                )
                saveClaudeOAuthCredential(credential)
            } catch {
                claudeOAuthError = error.localizedDescription
                claudeOAuthSubmitting = false
            }
        }
    }

    private func saveClaudeOAuthCredential(_ credential: CredentialRecord) {
        do {
            let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedName = trimmedName.isEmpty ? String(localized: "\(ProviderID.claude.shortName) 账号") : trimmedName
            let account = try store.addAccount(
                provider: .claude,
                name: resolvedName,
                credential: credential,
                configuration: .empty
            )
            claudeOAuthSubmitting = false
            claudeOAuthPending = nil
            claudeOAuthCode = ""
            claudeOAuthError = nil
            claudeOAuthNotice = nil
            showingClaudeOAuthPaste = false
            dismiss()
            Task { await store.refresh(account) }
        } catch {
            claudeOAuthError = error.localizedDescription
            claudeOAuthSubmitting = false
        }
    }

    // MARK: - Codex 设备码登录

    private func beginCodexOAuthLogin() {
        guard !codexDevicePolling, !codexDeviceSaving else { return }
        codexDeviceError = nil
        codexDeviceNotice = nil
        codexDevicePending = nil
        codexDevicePolling = true

        #if DEBUG
        // UI 测试只验证入口与用户码弹层，不请求真实设备码，也不轮询。
        if ProcessInfo.processInfo.arguments.contains("--oauth-ui-test") {
            codexDevicePending = CodexDeviceLogin.Pending(
                deviceAuthID: "ui-test",
                userCode: "TEST-CODE1",
                interval: 5,
                expiresAt: .now.addingTimeInterval(CodexDeviceLogin.defaultPollingLimit)
            )
            showingCodexDevice = true
            return
        }
        #endif

        showingCodexDevice = true
        Task {
            do {
                let pending = try await CodexDeviceLogin().start()
                codexDevicePending = pending
                startCodexPolling(pending)
            } catch {
                guard !Task.isCancelled else { return }
                codexDevicePolling = false
                codexDeviceError = error.localizedDescription
            }
        }
    }

    private func startCodexPolling(_ pending: CodexDeviceLogin.Pending) {
        codexPollTask?.cancel()
        codexDevicePolling = true
        codexDeviceError = nil
        codexPollTask = Task {
            do {
                let authorization = try await CodexDeviceLogin().poll(pending: pending)
                let credential = try await CodexDeviceLogin().exchange(authorization)
                try Task.checkCancellation()
                saveCodexOAuthCredential(credential)
            } catch {
                guard !Task.isCancelled else { return }
                codexDevicePolling = false
                codexDeviceError = error.localizedDescription
            }
        }
    }

    private func openCodexVerificationPage() {
        Task {
            do {
                try await oauthBrowser.open(CodexDeviceLogin.defaultVerificationURL)
            } catch {
                guard !Task.isCancelled else { return }
                codexDeviceError = error.localizedDescription
            }
        }
    }

    private func cancelCodexOAuth() {
        guard !codexDeviceSaving else { return }
        codexPollTask?.cancel()
        codexPollTask = nil
        codexDevicePolling = false
        showingCodexDevice = false
        codexDevicePending = nil
        codexDeviceError = nil
        codexDeviceNotice = String(localized: "已取消 ChatGPT 登录")
    }

    private func retryCodexOAuth() {
        guard !codexDeviceSaving else { return }
        codexPollTask?.cancel()
        codexPollTask = nil
        codexDevicePolling = false
        beginCodexOAuthLogin()
    }

    private func saveCodexOAuthCredential(_ credential: CredentialRecord) {
        codexDeviceSaving = true
        do {
            let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedName = trimmedName.isEmpty ? String(localized: "\(ProviderID.codex.shortName) 账号") : trimmedName
            let account = try store.addAccount(
                provider: .codex,
                name: resolvedName,
                credential: credential,
                configuration: .empty
            )
            codexPollTask = nil
            codexDeviceSaving = false
            codexDevicePolling = false
            codexDevicePending = nil
            codexDeviceError = nil
            codexDeviceNotice = nil
            showingCodexDevice = false
            dismiss()
            Task { await store.refresh(account) }
        } catch {
            codexDeviceSaving = false
            codexDevicePolling = false
            codexDeviceError = error.localizedDescription
        }
    }

    // MARK: - 保存

    private var canSave: Bool {
        if provider == .custom {
            guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
            guard !customBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
            return !credentialText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        if provider == .newapi && newAPIBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return false
        }
        return !credentialText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func save() {
        guard !isSaving else { return }
        isSaving = true
        errorMessage = nil
        do {
            let configuration = AccountConfiguration(
                region: resolvedRegion,
                authMode: nil,
                baseURL: try resolvedBaseURL(),
                modelListPath: resolvedModelListPath
            )
            let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedName = trimmedName.isEmpty ? String(localized: "\(provider.shortName) 账号") : trimmedName

            let credential = try parseCredential()
            let account = try store.addAccount(
                provider: provider,
                name: resolvedName,
                credential: credential,
                configuration: configuration
            )

            dismiss()
            Task { await store.refresh(account) }
        } catch {
            errorMessage = error.localizedDescription
            isSaving = false
        }
    }

    private var resolvedRegion: String? {
        switch provider {
        case .kimi: kimiRegion
        case .zai: zaiPlatform
        case .alibaba: alibabaRegion
        default: nil
        }
    }

    /// New API 实例地址规范化为站点根地址后写入账号配置，凭证里只保留 API Key。
    /// 自定义站点保留 `/v1` 等路径；其余可覆盖供应商留空即使用官方默认，填写后同样规范化再写入。
    private func resolvedBaseURL() throws -> String? {
        if provider == .custom {
            let trimmed = customBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            return try ProviderBaseURL.normalize(trimmed).absoluteString
        }
        if provider == .newapi {
            return try NewAPIBaseURL.normalize(newAPIBaseURL).absoluteString
        }
        guard provider.supportsBaseURLOverride else { return nil }
        let trimmed = providerBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return try ProviderBaseURL.normalize(trimmed).absoluteString
    }

    /// 自定义站点的模型列表路径；留空交给适配器使用默认 `/models`。
    private var resolvedModelListPath: String? {
        guard provider == .custom else { return nil }
        let trimmed = customModelsPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return CustomSite.normalizedModelListPath(trimmed)
    }

    private func parseCredential() throws -> CredentialRecord {
        try CredentialImporter.parse(
            credentialText,
            provider: provider,
            geminiUsesAPIKey: provider == .gemini && geminiAuthMode == .apiKey
        )
    }

    private func importCredential(from url: URL) {
        do {
            apply(try CredentialImporter.detect(contentsOf: url))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func apply(_ draft: CredentialImporter.Draft) {
        provider = draft.provider
        credentialText = draft.credentialText
        if draft.provider == .gemini {
            geminiAuthMode = draft.credential.kind == .apiKey ? .apiKey : .oauth
        }
        errorMessage = nil
        importNotice = String(localized: "已从文件导入 \(draft.provider.shortName) 凭证，确认后点保存。")
    }
}
