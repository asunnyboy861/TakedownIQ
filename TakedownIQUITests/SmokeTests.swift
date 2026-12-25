import XCTest

final class SmokeTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testOnboardingToDemoAndTabs() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTest"]
        app.launch()

        XCTAssertTrue(app.buttons["GET STARTED"].waitForExistence(timeout: 15), "Onboarding value page missing")
        app.buttons["GET STARTED"].tap()

        XCTAssertTrue(app.buttons["BUILD MY PLAN"].waitForExistence(timeout: 10), "Quiz page missing")
        app.buttons["BUILD MY PLAN"].tap()

        allowNotificationsIfNeeded()

        if !app.buttons["Film it"].waitForExistence(timeout: 40) {
            print("UITEST_AFTER_ONBOARD_TREE_BEGIN\n\(app.debugDescription)\nUITEST_AFTER_ONBOARD_TREE_END")
        }
        XCTAssertTrue(app.buttons["Film it"].exists, "Home did not appear after onboarding")

        app.buttons["See a sample breakdown"].tap()
        XCTAssertTrue(app.staticTexts["SAMPLE MATCH · 2:05 · demo data, not your film"].waitForExistence(timeout: 10), "Demo breakdown did not open")
        app.buttons["Close"].tap()

        app.tabBars.buttons["Film Room"].tap()
        XCTAssertTrue(app.staticTexts["No film yet"].waitForExistence(timeout: 10), "Film Room empty state missing")

        app.tabBars.buttons["Safe Cut"].tap()
        XCTAssertTrue(app.staticTexts["TARGET WEIGHT CLASS"].waitForExistence(timeout: 10), "Safe Cut target class card missing")

        app.tabBars.buttons["Me"].tap()
        XCTAssertTrue(app.staticTexts["Training"].waitForExistence(timeout: 10), "Training section missing in Me tab")
        XCTAssertTrue(app.buttons["Ask Coach TD"].waitForExistence(timeout: 10), "Coach chat entry missing in Me tab")

        app.tabBars.buttons["Plan"].tap()
        XCTAssertTrue(app.staticTexts["TODAY"].waitForExistence(timeout: 10), "Plan tab missing")
    }

    /// 付费用户回归：季票生效时，任何页面都不得再出现"购买"入口。
    func testPaidSeasonPassUserNeverSeesPaywall() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTest", "-uiTestPro"]
        app.launch()

        XCTAssertTrue(app.buttons["GET STARTED"].waitForExistence(timeout: 15), "Onboarding value page missing")
        app.buttons["GET STARTED"].tap()
        XCTAssertTrue(app.buttons["BUILD MY PLAN"].waitForExistence(timeout: 10), "Quiz page missing")
        app.buttons["BUILD MY PLAN"].tap()
        allowNotificationsIfNeeded()

        XCTAssertTrue(app.buttons["Film it"].waitForExistence(timeout: 40), "Home did not appear")
        XCTAssertTrue(app.staticTexts["AI breakdown"].exists, "Paid user should see the AI breakdown label")
        XCTAssertFalse(app.staticTexts["Pro · AI breakdown"].exists, "Paid user must not be treated as unpaid")

        app.buttons["Film it"].tap()
        XCTAssertTrue(app.buttons["FILM A MATCH"].waitForExistence(timeout: 10),
                      "Paid user must reach the capture screen instead of the paywall")
        XCTAssertFalse(app.staticTexts["SEE PLANS"].exists, "Paywall CTA leaked to a paid user")
        app.buttons["Done"].tap()

        app.tabBars.buttons["Me"].tap()
        let diagnostics = app.buttons["Diagnostics"]
        for _ in 0..<4 where !diagnostics.exists {
            app.swipeUp()
        }
        XCTAssertTrue(diagnostics.waitForExistence(timeout: 10), "Diagnostics entry missing")
        diagnostics.tap()
        let seasonRow = app.staticTexts
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "Season Pass"))
            .firstMatch
        XCTAssertTrue(seasonRow.waitForExistence(timeout: 10),
                      "Diagnostics should report the active Season Pass entitlement")
    }

    /// 未付费用户：付费墙必须提供 Restore 出口，而不是只有"继续付款"。
    func testPaywallOffersRestoreForUnpaidUser() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTest"]
        app.launch()

        XCTAssertTrue(app.buttons["GET STARTED"].waitForExistence(timeout: 15), "Onboarding value page missing")
        app.buttons["GET STARTED"].tap()
        XCTAssertTrue(app.buttons["BUILD MY PLAN"].waitForExistence(timeout: 10), "Quiz page missing")
        app.buttons["BUILD MY PLAN"].tap()
        allowNotificationsIfNeeded()

        XCTAssertTrue(app.buttons["See Pro plans"].waitForExistence(timeout: 40), "Pro entry missing on Home")
        app.buttons["See Pro plans"].tap()
        XCTAssertTrue(app.buttons["Restore Purchases"].waitForExistence(timeout: 10),
                      "Paywall must offer Restore Purchases")
        app.buttons["Close"].tap()
    }

    private func allowNotificationsIfNeeded() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in ["Allow", "允许", "好"] {
            let button = springboard.buttons[label]
            if button.waitForExistence(timeout: 4) {
                button.tap()
                return
            }
        }
        let alert = springboard.alerts.firstMatch
        if alert.exists {
            let buttons = alert.buttons
            if buttons.count > 1 {
                buttons.element(boundBy: buttons.count - 1).tap()
            }
        }
    }
}
