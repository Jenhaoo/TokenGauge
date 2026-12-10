import XCTest

@MainActor
final class TokenGaugeUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - 交互验证

    func testLockScreenAppearsWhenEnabled() throws {
        let app = launch()
        app.buttons["设置"].firstMatch.tap()
        let lockToggle = app.switches["lock-toggle"].firstMatch
        XCTAssertTrue(lockToggle.waitForExistence(timeout: 4))
        lockToggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        XCTAssertEqual(lockToggle.value as? String, "1")
        app.buttons["完成"].firstMatch.tap()
        sleep(1)

        app.terminate()
        let relaunched = XCUIApplication()
        relaunched.launchArguments = []
        relaunched.launch()
        XCTAssertTrue(relaunched.staticTexts["额度仪表盘已锁定"].waitForExistence(timeout: 8))
        attach("lock-screen", app: relaunched)
        relaunched.terminate()
    }

    // MARK: - 供应商分组

    func testProviderCategoryGroups() throws {
        let app = launch()
        app.buttons["添加账号"].firstMatch.tap()
        XCTAssertTrue(app.buttons["provider-claude"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["订阅"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["API Key"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["聚合网关"].firstMatch.exists)
        saveScreenshot("add-provider-groups.png", app: app)
        app.terminate()
    }

    func testImportFileEntryScreenshot() throws {
        let app = launch()
        app.buttons["添加账号"].firstMatch.tap()
        XCTAssertTrue(app.buttons["import-file-button"].waitForExistence(timeout: 5))
        saveScreenshot("import-file-entry.png", app: app)
        app.terminate()
    }

    // MARK: - 工具

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--reset-state"]
        app.launch()
        return app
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
