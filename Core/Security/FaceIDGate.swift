import Foundation
import LocalAuthentication
import Observation

/// 启动锁。设备支持面容 ID 就用面容，Duo 上是侧边按钮的触控 ID；两者都不可用时退回设备密码。
@MainActor
@Observable
final class FaceIDGate {
    private(set) var isLocked = false
    private(set) var isAuthenticating = false
    private(set) var errorMessage: String?
    private(set) var canEvaluate = false
    private(set) var biometryLabel = String(localized: "设备密码")
    private(set) var symbolName = "lock.fill"

    init() {
        refreshAvailability()
    }

    func refreshAvailability() {
        let context = LAContext()
        var error: NSError?
        canEvaluate = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
        switch context.biometryType {
        case .faceID:
            biometryLabel = String(localized: "面容 ID")
            symbolName = "faceid"
        case .touchID:
            biometryLabel = String(localized: "触控 ID")
            symbolName = "touchid"
        case .opticID:
            biometryLabel = String(localized: "光学 ID")
            symbolName = "opticid"
        default:
            biometryLabel = String(localized: "设备密码")
            symbolName = "lock.fill"
        }
    }

    func lock() {
        errorMessage = nil
        isLocked = true
    }

    func unlock() async {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        errorMessage = nil
        defer { isAuthenticating = false }

        let context = LAContext()
        context.localizedCancelTitle = String(localized: "取消")
        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: String(localized: "解锁 TokenGauge 查看额度与账号")
            )
            if success {
                isLocked = false
            } else {
                errorMessage = String(localized: "验证未通过，请重试")
            }
        } catch let error as LAError {
            switch error.code {
            case .userCancel, .appCancel, .systemCancel:
                errorMessage = String(localized: "已取消验证")
            case .biometryNotAvailable, .biometryNotEnrolled, .passcodeNotSet:
                errorMessage = String(localized: "设备尚未设置生物识别或密码，无法解锁")
            default:
                errorMessage = String(localized: "验证失败，请重试")
            }
        } catch {
            errorMessage = String(localized: "验证失败，请重试")
        }
    }
}
