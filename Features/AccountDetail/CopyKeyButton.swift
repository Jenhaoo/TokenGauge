import SwiftUI

/// 账号详情工具栏里的“复制 Key”动作：先验证设备所有者，成功后回传提示文字。
struct CopyKeyButton: View {
    let account: Account
    var onResult: (String) -> Void

    @State private var service = CredentialCopyService()
    @State private var isAuthenticating = false

    private var kind: ProviderID.CredentialKind { account.provider.credentialKind }

    private var title: String {
        switch kind {
        case .apiKey: String(localized: "复制 API Key")
        case .oauthJSON: String(localized: "复制凭证")
        }
    }

    var body: some View {
        Button {
            copy()
        } label: {
            if isAuthenticating {
                ProgressView()
            } else {
                Label(title, systemImage: "doc.on.doc")
                    .labelStyle(.iconOnly)
            }
        }
        .disabled(isAuthenticating)
        .accessibilityLabel(title)
        .accessibilityIdentifier("copy-key")
    }

    private func copy() {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        Task {
            do {
                let kind = try await service.copySecret(for: account)
                onResult(copiedText(kind))
            } catch let error as CredentialCopyError {
                onResult(error.message)
            } catch {
                onResult(CredentialCopyError.failed.message)
            }
            isAuthenticating = false
        }
    }

    private func copiedText(_ kind: ProviderID.CredentialKind) -> String {
        switch kind {
        case .apiKey: String(localized: "已复制到剪贴板")
        case .oauthJSON: String(localized: "已复制凭证到剪贴板")
        }
    }
}
