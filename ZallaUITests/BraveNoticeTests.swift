import XCTest

/// Brave Search's metrics notice stays hidden by default, and the Settings switch can show it again.
final class BraveNoticeTests: ZallaUITestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        executionTimeAllowance = 150
    }

    func testDefaultHidesTheBraveMetricsNotice() {
        session.launch(appearance: "dark", url: "https://search.brave.com/search?q=zalla")
        guard session.waitForWeb(timeout: 16) else {
            XCTFail("Brave Search did not load")
            return
        }
        session.pause(4)
        session.shot("fixes", "brave-notice-hidden")
        let notice = metricsNotice()
        XCTAssertFalse(notice.waitForExistence(timeout: 4), "The Brave Search metrics notice should stay hidden")
    }

    func testSettingsSwitchShowsTheBraveMetricsNotice() {
        session.launch(appearance: "dark")
        guard openSearchSettings() else {
            XCTFail("Search settings did not open")
            return
        }
        session.shot("fixes", "brave-notice-settings")
        let toggle = noticeSwitch()
        XCTAssertTrue(toggle.waitForExistence(timeout: 4), "The Brave Search usage notice switch is missing")
        XCTAssertEqual(toggle.value as? String, "0")
        // The row label is wide. Tap the switch itself, on the trailing edge.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        session.pause(0.5)
        XCTAssertEqual(toggle.value as? String, "1")

        // The first visit already showed the toast, even though Zalla hid it. Clear Brave's
        // website data so this visit can offer the notice again with the setting on.
        session.launch(
            appearance: "dark",
            url: "https://search.brave.com/search?q=zalla",
            reset: false,
            clearWebsiteData: true
        )
        guard session.waitForWeb(timeout: 16) else {
            XCTFail("Brave Search did not load after the switch")
            return
        }
        session.pause(4)
        session.shot("fixes", "brave-notice-shown")
        XCTAssertTrue(metricsNotice().waitForExistence(timeout: 8), "The Brave Search metrics notice did not show")
    }

    /// The Search page sits below the first Settings screen, and its row label includes the lines under the title.
    private func openSearchSettings() -> Bool {
        guard session.openSettings() else { return false }
        let row = session.app.buttons.matching(
            NSPredicate(format: "label == %@ OR label BEGINSWITH %@", "Search", "Search,")
        ).firstMatch
        for _ in 0..<6 {
            if row.exists, row.isHittable {
                row.tap()
                session.pause(0.4)
                return session.app.navigationBars["Search"].waitForExistence(timeout: 4)
            }
            session.app.swipeUp()
            session.pause(0.3)
        }
        return false
    }

    private func noticeSwitch() -> XCUIElement {
        session.app.switches.matching(
            NSPredicate(format: "label CONTAINS %@", "Show Brave Search usage notice")
        ).firstMatch
    }

    private func metricsNotice() -> XCUIElement {
        session.app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "usage metrics")
        ).firstMatch
    }
}
