import XCTest

/// Brave Search's metrics notice stays hidden by default, and the Settings switch can show it again.
final class BraveNoticeTests: ZallaUITestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        executionTimeAllowance = 90
    }

    func testDefaultHidesTheBraveMetricsNotice() {
        session.launch(appearance: "dark", url: "https://search.brave.com/search?q=zalla")
        guard session.waitForWeb(timeout: 16) else {
            XCTFail("Brave Search did not load")
            return
        }
        session.pause(3)
        session.shot("fixes", "brave-notice-hidden")
        let notice = metricsNotice()
        XCTAssertFalse(notice.waitForExistence(timeout: 4), "The Brave Search metrics notice should stay hidden")
    }

    func testSettingsSwitchShowsTheBraveMetricsNotice() {
        session.launch(appearance: "dark")
        guard session.openSettings(), session.tap("Search", timeout: 4) else {
            XCTFail("Search settings did not open")
            return
        }
        let toggle = session.app.switches["Show Brave Search usage notice"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 4), "The Brave Search usage notice switch is missing")
        XCTAssertEqual(toggle.value as? String, "0")
        toggle.tap()
        session.pause(0.4)
        XCTAssertEqual(toggle.value as? String, "1")

        session.launch(appearance: "dark", url: "https://search.brave.com/search?q=zalla", reset: false)
        guard session.waitForWeb(timeout: 16) else {
            XCTFail("Brave Search did not load after the switch")
            return
        }
        session.pause(3)
        session.shot("fixes", "brave-notice-shown")
        XCTAssertTrue(metricsNotice().waitForExistence(timeout: 6), "The Brave Search metrics notice did not show")
    }

    private func metricsNotice() -> XCUIElement {
        session.app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "usage metrics")
        ).firstMatch
    }
}
