import XCTest

/// A bottom-fixed notice, like Brave Search's metrics banner, must sit above Zalla's toolbar and stay tappable.
/// The page is a local fixture so CI does not wait on the live network.
final class BottomOverlayTests: ZallaUITestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        executionTimeAllowance = 45
    }

    func testBottomNoticeClearsTheToolbar() {
        session.launch(appearance: "dark", url: Shots.fixtureBase + "/bottom-notice.html")

        let notice = session.app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "BOTTOM NOTICE")
        ).firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 10), "The bottom notice never appeared")
        session.shot("fixes", "bottom-notice")

        guard let toolbarTop = bottomToolbarTop() else {
            XCTFail("The bottom toolbar was not on screen")
            return
        }
        XCTAssertLessThanOrEqual(
            notice.frame.maxY,
            toolbarTop + 1,
            "The notice still overlaps the bottom toolbar"
        )

        let dismiss = session.app.buttons["Dismiss notice"]
        XCTAssertTrue(dismiss.waitForExistence(timeout: 3), "The notice dismiss button is missing")
        XCTAssertLessThanOrEqual(
            dismiss.frame.maxY,
            toolbarTop + 1,
            "The dismiss button still overlaps the bottom toolbar"
        )
        dismiss.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 3), "Tapping the notice did not dismiss it")
    }

    /// Only controls in the bottom third count. A page can also expose a "More" button near the top.
    private func bottomToolbarTop() -> CGFloat? {
        let window = session.app.windows.firstMatch.frame
        guard window.height > 0 else { return nil }
        let cutoff = window.minY + window.height * 0.65
        var top: CGFloat?
        let tabs = session.app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Tabs,")).firstMatch
        let candidates = [
            tabs,
            session.app.buttons["Browser menu"],
            session.app.buttons["Menu"],
            session.app.buttons["More"]
        ]
        for button in candidates {
            guard button.waitForExistence(timeout: 1) else { continue }
            let frame = button.frame
            guard frame.minY >= cutoff, frame.height > 0 else { continue }
            top = min(top ?? frame.minY, frame.minY)
        }
        return top
    }
}
