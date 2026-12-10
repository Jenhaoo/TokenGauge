import XCTest

/// Codex 设备码登录入口与用户码弹层的 UI 验证。
/// 使用 `--oauth-ui-test` 跳过真实设备码请求与轮询，只验证界面，不发起真实登录。
@MainActor
final class CodexOAuthUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testCodexDeviceEntryAndUserCodeSheet() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-state", "--oauth-ui-test"]
        app.launch()

        let add = app.buttons["添加账号"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 8))
        add.tap()

        let codex = app.buttons["provider-codex"].firstMatch
        XCTAssertTrue(codex.waitForExistence(timeout: 5))
        codex.tap()

        let loginButton = app.buttons["codex-oauth-login-button"].firstMatch
        scroll(until: loginButton, in: app)
        XCTAssertTrue(loginButton.waitForExistence(timeout: 5))
        XCTAssertTrue(loginButton.isHittable)
        XCTAssertTrue(app.staticTexts["codex-oauth-note"].firstMatch.exists)
        XCTAssertTrue(
            app.staticTexts["codex-oauth-note"].firstMatch.label.contains("Codex"),
            "入口说明应明确这是复用 Codex CLI 的授权"
        )
        saveScreenshot("oauth-codex-entry.png", app: app)
        attach("oauth-codex-entry", app: app)

        loginButton.tap()

        let userCode = app.staticTexts["codex-oauth-user-code"].firstMatch
        XCTAssertTrue(userCode.waitForExistence(timeout: 5))
        XCTAssertEqual(userCode.label, "TEST-CODE1")
        XCTAssertTrue(app.navigationBars["使用 ChatGPT 账号登录"].firstMatch.waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["codex-oauth-open-verification"].firstMatch.exists)
        XCTAssertTrue(app.buttons["codex-oauth-cancel"].firstMatch.exists)
        saveScreenshot("oauth-codex-code.png", app: app)
        attach("oauth-codex-code", app: app)

        app.buttons["codex-oauth-cancel"].firstMatch.tap()
        XCTAssertTrue(loginButton.waitForExistence(timeout: 4))
        XCTAssertFalse(app.navigationBars["使用 ChatGPT 账号登录"].firstMatch.exists)
        XCTAssertTrue(
            app.descendants(matching: .any)["codex-oauth-notice"].firstMatch.waitForExistence(timeout: 4),
            "取消登录后应显示中文提示"
        )

        app.terminate()
    }

    // MARK: - 工具

    private func scroll(until element: XCUIElement, in app: XCUIApplication) {
        if element.exists && element.isHittable { return }
        let list = app.collectionViews.firstMatch
        for i in 0..<20 {
            if element.exists && element.isHittable { return }
            if list.exists {
                if i < 10 { list.swipeUp() } else { list.swipeDown() }
            } else {
                if i < 10 { app.swipeUp() } else { app.swipeDown() }
            }
        }
    }

    private func attach(_ name: String, app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// 把截图直接写入仓库的 .verify/shots，便于对照查看。
    private func saveScreenshot(_ name: String, app: XCUIApplication) {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(".verify/shots")
            .appendingPathComponent(name)
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try app.screenshot().pngRepresentation.write(to: url)
        } catch {
            XCTFail("无法写入截图 \(name)：\(error)")
        }
    }
}
