import XCTest

/// A bottom-fixed notice, like Brave Search's metrics banner, must sit above Zalla's toolbar and stay tappable.
final class BottomOverlayTests: ZallaUITestCase {
    func testBottomNoticeClearsTheToolbar() {
        session.launch(appearance: "dark", url: Shots.fixtureBase + "/bottom-notice.html")
        XCTAssertTrue(session.waitForWeb(timeout: 12), "The bottom notice fixture did not load")
        session.pause(1.5)
        session.shot("fixes", "bottom-notice")

        let notice = session.app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "BOTTOM NOTICE")
        ).firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 8), "The bottom notice never appeared")
        XCTAssertTrue(notice.isHittable, "The bottom notice is covered and cannot be tapped")

        let dismiss = session.app.buttons["Dismiss notice"]
        XCTAssertTrue(dismiss.waitForExistence(timeout: 4), "The notice dismiss button is missing")
        XCTAssertTrue(dismiss.isHittable, "The notice dismiss button is behind the toolbar")

        if let toolbar = toolbarControl() {
            XCTAssertLessThanOrEqual(
                notice.frame.maxY,
                toolbar.frame.minY + 1,
                "The notice still overlaps the bottom toolbar"
            )
            XCTAssertLessThanOrEqual(
                dismiss.frame.maxY,
                toolbar.frame.minY + 1,
                "The dismiss button still overlaps the bottom toolbar"
            )
        }

        dismiss.tap()
        session.pause(0.6)
        XCTAssertFalse(notice.exists, "Tapping the notice did not dismiss it")
    }

    /// Brave Search in a private tab, which is where the metrics notice keeps coming back.
    func testBraveSearchMetricsNoticeIfPresent() {
        session.launch(
            appearance: "dark",
            url: "https://search.brave.com/search?q=zalla",
            privateTab: true
        )
        guard session.waitForWeb(timeout: 16) else {
            session.notes.line("brave metrics: page did not load")
            return
        }
        session.pause(4)
        session.shot("fixes", "brave-metrics-notice")
        let notice = session.app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "usage metrics")
        ).firstMatch
        guard notice.waitForExistence(timeout: 6) else {
            session.notes.line("brave metrics: notice not shown")
            return
        }
        XCTAssertTrue(notice.isHittable, "Brave Search's metrics notice is covered by the toolbar")
        if let toolbar = toolbarControl() {
            XCTAssertLessThanOrEqual(
                notice.frame.maxY,
                toolbar.frame.minY + 1,
                "Brave Search's metrics notice still overlaps the bottom toolbar"
            )
        }
        let learnMore = session.app.links.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "Learn more")
        ).firstMatch
        if learnMore.exists {
            XCTAssertTrue(learnMore.isHittable, "Brave Search's Learn more link is not tappable")
        }
    }

    private func toolbarControl() -> XCUIElement? {
        for label in ["Tabs", "More", "Menu"] {
            let button = session.app.buttons[label]
            if button.exists, button.frame.minY > 0 { return button }
        }
        return nil
    }
}
