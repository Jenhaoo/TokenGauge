import Foundation
import LocalAuthentication
import UIKit
import UniformTypeIdentifiers

/// 复制凭证前的验证结果，界面据此显示提示文字。
enum CredentialCopyError: Error, Equatable {
    case cancelled
    case failed
    case unavailable
    case missingCredential

    var message: String {
        switch self {
        case .cancelled: String(localized: "已取消验证")
        case .failed: String(localized: "验证失败，请重试")
        case .unavailable: String(localized: "设备尚未设置生物识别或密码")
        case .missingCredential: String(localized: "该账号没有可复制的密钥")
        }
    }
}

/// 包一层 LAContext，测试可以注入成功、取消与失败。
@MainActor
protocol Authenticating {
    func authenticate(reason: String) async throws
}

@MainActor
final class DeviceOwnerAuthenticator: Authenticating {
    func authenticate(reason: String) async throws {
        let context = LAContext()
        context.localizedCancelTitle = String(localized: "取消")
        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: reason
            )
            guard success else { throw CredentialCopyError.failed }
        } catch let error as LAError {
            switch error.code {
            case .userCancel, .appCancel, .systemCancel:
                throw CredentialCopyError.cancelled
            case .biometryNotAvailable, .biometryNotEnrolled, .passcodeNotSet:
                throw CredentialCopyError.unavailable
            default:
                throw CredentialCopyError.failed
            }
        } catch let error as CredentialCopyError {
            throw error
        } catch {
            throw CredentialCopyError.failed
        }
    }
}

/// 包一层 UIPasteboard，测试可以记录写入与清除。
@MainActor
protocol CredentialCopying {
    var changeCount: Int { get }
    func write(_ string: String)
    func clear()
}

@MainActor
final class SystemClipboard: CredentialCopying {
    var changeCount: Int { UIPasteboard.general.changeCount }

    func write(_ string: String) {
        UIPasteboard.general.setItems(
            [[UTType.utf8PlainText.identifier: string]],
            options: [.localOnly: true]
        )
    }

    func clear() {
        UIPasteboard.general.items = []
    }
}

/// 验证设备所有者后，把账号在 Keychain 中的秘密写入剪贴板，并在 60 秒后尽力清除。
@MainActor
final class CredentialCopyService {
    static let authenticationReason = String(localized: "验证后复制该账号的密钥")

    private let authenticator: Authenticating
    private let clipboard: CredentialCopying
    private let autoClearDelay: Duration
    private var clearTask: Task<Void, Never>?

    init(
        authenticator: Authenticating = DeviceOwnerAuthenticator(),
        clipboard: CredentialCopying = SystemClipboard(),
        autoClearDelay: Duration = .seconds(60)
    ) {
        self.authenticator = authenticator
        self.clipboard = clipboard
        self.autoClearDelay = autoClearDelay
    }

    /// 先验证，再读取 Keychain 并写入剪贴板；返回实际复制的凭证类型。
    @discardableResult
    func copySecret(for account: Account) async throws -> ProviderID.CredentialKind {
        try await authenticator.authenticate(reason: Self.authenticationReason)

        guard let credential = try KeychainStore.credential(for: account.id) else {
            throw CredentialCopyError.missingCredential
        }
        let secret = try secretText(from: credential)
        clipboard.write(secret)
        scheduleAutoClear(after: clipboard.changeCount)
        return credential.kind
    }

    private func secretText(from credential: CredentialRecord) throws -> String {
        switch credential.kind {
        case .apiKey:
            guard let apiKey = credential.apiKey, !apiKey.isEmpty else {
                throw CredentialCopyError.missingCredential
            }
            return apiKey
        case .oauthJSON:
            guard let data = try? JSONEncoder().encode(credential),
                  let json = String(data: data, encoding: .utf8) else {
                throw CredentialCopyError.missingCredential
            }
            return json
        }
    }

    /// 只在剪贴板仍保留本次写入时清除；被其他内容覆盖则静默跳过。
    private func scheduleAutoClear(after changeCount: Int) {
        clearTask?.cancel()
        let clipboard = clipboard
        let delay = autoClearDelay
        clearTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            if clipboard.changeCount == changeCount {
                clipboard.clear()
            }
            self?.clearTask = nil
        }
    }
}
