import XCTest

@MainActor
final class StillUITests: XCTestCase {
    private func launch(empty: Bool = false, chinese: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", chinese ? "(zh-Hans)" : "(en)", "-AppleLocale", chinese ? "zh_CN" : "en_US"]
        app.launchEnvironment["STILL_TEST_LANGUAGE"] = chinese ? "chinese" : "english"
        if empty { app.launchArguments.append("--empty-vault") }
        app.launch()
        XCTAssertTrue(app.buttons["addAccountButton"].waitForExistence(timeout: 10))
        return app
    }

    func testEnglishPortraitAndLandscapePreserveAccount() {
        XCUIDevice.shared.orientation = .portrait
        let app = launch()
        XCTAssertTrue(app.staticTexts["Google"].firstMatch.exists)
        screenshot("english-portrait", app: app)
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.staticTexts["Google"].firstMatch.waitForExistence(timeout: 5))
        screenshot("english-landscape", app: app)
        XCUIDevice.shared.orientation = .portrait
    }

    func testChineseAndLanguagePicker() {
        let app = launch(chinese: true)
        XCTAssertTrue(app.staticTexts["安心，随身。"].exists)
        app.buttons["设置"].tap()
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 5))
        screenshot("chinese-settings", app: app)
        app.buttons["languagePicker"].tap()
        app.buttons["English"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
    }

    func testManualAddAccount() {
        let app = launch(empty: true)
        app.buttons["addAccountButton"].tap()
        let service = app.textFields["Service name"], account = app.textFields["Account"]
        XCTAssertTrue(service.waitForExistence(timeout: 5))
        service.tap(); service.typeText("GitHub")
        account.tap(); account.typeText("test@example.com")
        let secret = app.secureTextFields["secretField"]
        secret.tap(); secret.typeText("JBSWY3DPEHPK3PXP")
        app.buttons["saveAccountButton"].tap()
        XCTAssertTrue(app.staticTexts["GitHub"].firstMatch.waitForExistence(timeout: 5))
        screenshot("new-account", app: app)
    }

    func testMigrationAndBackupRecoveryKey() {
        let app = launch()
        app.buttons["New iPhone"].tap()
        XCTAssertTrue(app.navigationBars["Transfer & restore"].waitForExistence(timeout: 5))
        screenshot("transfer", app: app)
        app.buttons["Done"].tap()
        app.buttons["Settings"].tap()
        app.buttons["Encrypted backup"].tap()
        app.buttons["Create encrypted backup"].tap()
        XCTAssertTrue(app.switches["I saved the recovery key in a separate, safe place"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Save encrypted backup"].isEnabled)
        screenshot("encrypted-backup", app: app)
    }

    private func screenshot(_ name: String, app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
