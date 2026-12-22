import XCTest

/// Bing's homepage changes color as it scrolls. The screenshots are the contrast check.
final class BingStatusBarTests: ZallaUITestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        executionTimeAllowance = 60
    }

    func testBingHomepageTopAndScrolled() {
        session.launch(appearance: "dark", url: "https://www.bing.com")
        guard session.waitForWeb(timeout: 16) else {
            XCTFail("Bing did not load")
            return
        }
        session.pause(2)
        session.shot("fixes", "bing-top")
        session.swipePage(up: true, times: 2)
        session.pause(1.5)
        session.shot("fixes", "bing-scrolled")
        XCTAssertTrue(session.app.webViews.firstMatch.exists)
    }
}
