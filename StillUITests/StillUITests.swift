import XCTest
import StoreKitTest

@MainActor
final class StillUITests: XCTestCase {
    private func launch(empty: Bool = false, chinese: Bool = false, subscribedFixture: Bool = true, expiredTrial: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", chinese ? "(zh-Hans)" : "(en)", "-AppleLocale", chinese ? "zh_CN" : "en_US"]
        app.launchEnvironment["STILL_TEST_LANGUAGE"] = chinese ? "chinese" : "english"
        if empty { app.launchArguments.append("--empty-vault") }
        if subscribedFixture { app.launchArguments.append("--fixture-membership") }
        if expiredTrial { app.launchArguments.append("--expired-trial") }
        app.launch()
        if subscribedFixture { XCTAssertTrue(app.buttons["addAccountButton"].waitForExistence(timeout: 10)) }
        return app
    }

    func testCaptureStoreScreens() {
        XCUIDevice.shared.orientation = .portrait
        for chinese in [true, false] {
            let app = launch(chinese: chinese)
            let prefix = chinese ? "zh-Hans" : "en-US"
            screenshot(prefix + "-01-home", app: app)
            app.buttons[chinese ? "换手机" : "New iPhone"].tap()
            XCTAssertTrue(app.navigationBars[chinese ? "换手机与恢复" : "Transfer & restore"].waitForExistence(timeout: 10))
            screenshot(prefix + "-02-transfer", app: app)
            app.buttons[chinese ? "完成" : "Done"].tap()
            app.buttons["addAccountButton"].tap()
            XCTAssertTrue(app.textFields[chinese ? "服务名称" : "Service name"].waitForExistence(timeout: 10))
            screenshot(prefix + "-03-add", app: app)
            app.terminate()
        }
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

    func testScannedAccountNeedsExplicitConfirmation() {
        let app = launch(empty: true)
        app.buttons["addAccountButton"].tap()
        let save = app.buttons["saveAccountButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(save.isEnabled)
        XCTAssertLessThan(save.frame.midY, app.buttons["Scan QR code"].firstMatch.frame.midY)
        XCTAssertGreaterThan(save.frame.midX, app.buttons["Cancel"].frame.midX)
        let scan = app.buttons["Scan QR code"].firstMatch
        scan.tap()
        XCTAssertTrue(app.buttons["Scan again"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.textFields["Service name"].value as? String, "Example")
        app.buttons["Cancel"].tap()
        XCTAssertFalse(app.staticTexts["Example"].exists)
        app.buttons["addAccountButton"].tap()
        scan.tap()
        XCTAssertTrue(app.buttons["Scan again"].waitForExistence(timeout: 10))
        save.tap()
        XCTAssertTrue(app.staticTexts["Example"].firstMatch.waitForExistence(timeout: 5))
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
        let save = app.buttons["saveAccountButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        XCTAssertTrue(save.wait(for: \.isEnabled, toEqual: true, timeout: 10))
        XCTAssertTrue(save.isHittable)
        save.tap()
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

    func testFirstLaunchOpensAccountsWithoutAStorePurchase() {
        let app = launch(empty: true, subscribedFixture: false)
        XCTAssertTrue(app.buttons["addAccountButton"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["View monthly plan"].exists)
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.staticTexts["Free trial until"].exists)
        XCTAssertTrue(app.buttons["Sync to iCloud now"].exists)
    }

    func testExpiredTrialPurchaseAndExpiryKeepRecoveryAvailable() async throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Still", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: url)
        session.disableDialogs = true
        session.storefront = "CHN"
        session.clearTransactions()
        defer { session.clearTransactions() }

        let app = launch(subscribedFixture: false, expiredTrial: true)
        let plan = app.buttons["View monthly plan"]
        XCTAssertTrue(plan.waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["addAccountButton"].exists)
        plan.tap()
        XCTAssertTrue(app.buttons["Restore purchases"].waitForExistence(timeout: 10))
        let id = "design.still.authenticator.monthly"
        let price = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "9.9")
        ).firstMatch
        XCTAssertTrue(price.waitForExistence(timeout: 20), app.debugDescription)
        screenshot("monthly-price-after-trial", app: app)
        let purchase = try await session.buyProduct(identifier: id)
        XCTAssertNotEqual(purchase.offerType, .introductory)
        XCTAssertTrue(app.buttons["addAccountButton"].waitForExistence(timeout: 40))
        try session.forceRenewalOfSubscription(productIdentifier: id)
        try session.expireSubscription(productIdentifier: id)
        XCTAssertTrue(plan.waitForExistence(timeout: 45))
        app.buttons["Encrypted backup"].tap()
        XCTAssertTrue(app.buttons["Create encrypted backup"].exists)
    }

    private func screenshot(_ name: String, app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
