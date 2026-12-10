import AuthenticationServices
import UIKit

/// 用系统浏览器打开 OAuth 授权页。Claude 与 Codex 的设备码流程都不依赖
/// App 回调：授权页停在官方页面，这里只等待用户关闭会话，不在回调里读取 code。
@MainActor
final class OAuthBrowser: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    /// 打开授权页，直到用户关闭浏览器会话后返回。`start()` 失败时抛出中文错误。
    func open(_ url: URL) async throws {
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        let session = ASWebAuthenticationSession(
            url: url,
            callbackURLScheme: "tokengauge"
        ) { _, _ in
            continuation.yield(())
            continuation.finish()
        }
        session.presentationContextProvider = self
        session.prefersEphemeralWebBrowserSession = false
        self.session = session

        guard session.start() else {
            self.session = nil
            throw UsageError(.unavailable, String(localized: "无法打开登录页，请稍后重试"))
        }

        for await _ in stream {
            break
        }
        self.session = nil
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            if let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) {
                return window
            }
            if let window = scenes.flatMap(\.windows).first {
                return window
            }
            guard let scene = scenes.first else {
                preconditionFailure("ASWebAuthenticationSession 需要活动的窗口场景")
            }
            return ASPresentationAnchor(windowScene: scene)
        }
    }
}
