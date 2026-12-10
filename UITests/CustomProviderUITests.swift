import XCTest

/// 自定义站点供应商的闭合姿态回归：表单必填校验与表单截图。
@MainActor
final class CustomProviderUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testCustomProviderFormValidation() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-state"]
        app.launch()

        let add = app.buttons["添加账号"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 8))
        add.tap()

        let custom = app.buttons["provider-custom"].firstMatch
        XCTAssertTrue(custom.waitForExistence(timeout: 5))
        custom.tap()

        let baseURL = app.textFields["custom-base-url-field"].firstMatch
        scroll(until: baseURL, in: app)
        XCTAssertTrue(baseURL.waitForExistence(timeout: 4))
        XCTAssertTrue(app.textFields["custom-models-path-field"].firstMatch.exists)
        saveScreenshot("custom-provider.png", app: app)

        let nameField = app.textFields["account-name-field"].firstMatch
        scroll(until: nameField, in: app)
        XCTAssertTrue(nameField.waitForExistence(timeout: 4))
        nameField.tap()
        nameField.typeText("自定义站点")
        if app.keyboards.firstMatch.exists {
            nameField.typeText("\n")
        }
        _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 3)

        // 列表名称、Base URL 与 API Key 都必填，缺少后两项时保存应禁用。
        let save = app.buttons["save-account"].firstMatch
        revealNavigationBar(in: app)
        XCTAssertTrue(save.waitForExistence(timeout: 4))
        XCTAssertFalse(save.isEnabled, "缺少 Base URL 与 API Key 时不应允许保存")

        app.terminate()
    }

    // MARK: - 工具

    /// 滚动后导航栏会从 AX 树里消失；向下滚一下让「取消 / 保存」重新出现。
    private func revealNavigationBar(in app: XCUIApplication) {
        let save = app.buttons["save-account"].firstMatch
        guard !(save.exists && save.isHittable) else { return }
        let form = app.collectionViews.firstMatch
        for _ in 0..<3 where !(save.exists && save.isHittable) {
            if form.exists {
                form.swipeDown()
            } else {
                app.swipeDown()
            }
        }
    }

    private func scroll(until element: XCUIElement, in app: XCUIApplication) {
        if element.exists && element.isHittable { return }
        let list = app.collectionViews.firstMatch
        for i in 0..<24 {
            if element.exists && element.isHittable { return }
            if list.exists {
                if i < 12 { list.swipeUp() } else { list.swipeDown() }
            } else {
                if i < 12 { app.swipeUp() } else { app.swipeDown() }
            }
        }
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
