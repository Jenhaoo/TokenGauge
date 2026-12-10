import XCTest

/// Claude 浏览器登录入口与粘贴授权码弹层的 UI 验证。
/// 使用 `--oauth-ui-test` 跳过系统浏览器，只验证界面与弹层，不发起真实登录。
@MainActor
final class ClaudeOAuthUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testClaudeOAuthEntryAndPasteSheet() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-state", "--oauth-ui-test"]
        app.launch()

        let add = app.buttons["添加账号"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 8))
        add.tap()

        let claude = app.buttons["provider-claude"].firstMatch
        XCTAssertTrue(claude.waitForExistence(timeout: 5))
        claude.tap()

        let loginButton = app.buttons["claude-oauth-login-button"].firstMatch
        scroll(until: loginButton, in: app)
        XCTAssertTrue(loginButton.waitForExistence(timeout: 5))
        XCTAssertTrue(loginButton.isHittable)
        XCTAssertTrue(app.staticTexts["claude-oauth-note"].firstMatch.exists)
        XCTAssertTrue(
            app.staticTexts["claude-oauth-note"].firstMatch.label.contains("Claude Code"),
            "入口说明应明确这是复用 Claude Code 的授权"
        )
        saveScreenshot("oauth-claude-entry.png", app: app)
        attach("oauth-claude-entry", app: app)

        loginButton.tap()

        let pasteEditor = app.textViews["claude-oauth-paste-editor"].firstMatch
        XCTAssertTrue(pasteEditor.waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["粘贴授权码"].firstMatch.waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["claude-oauth-submit"].firstMatch.exists)
        saveScreenshot("oauth-claude-paste.png", app: app)
        attach("oauth-claude-paste", app: app)

        app.buttons["claude-oauth-cancel"].firstMatch.tap()
        XCTAssertTrue(loginButton.waitForExistence(timeout: 4))
        XCTAssertFalse(app.navigationBars["粘贴授权码"].firstMatch.exists)
        XCTAssertTrue(
            app.descendants(matching: .any)["claude-oauth-notice"].firstMatch.waitForExistence(timeout: 4),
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
