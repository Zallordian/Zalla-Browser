import XCTest
@testable import Zalla

final class DefaultBrowserPromptTests: XCTestCase {
    func testFirstOpenShowsTheCard() {
        XCTAssertTrue(DefaultBrowserPrompt.shouldShow(record: .init(), alreadyDefault: false))
        XCTAssertTrue(DefaultBrowserPrompt.shouldShow(record: .init(), alreadyDefault: nil))
    }

    func testAlreadyDefaultNeverShows() {
        XCTAssertFalse(DefaultBrowserPrompt.shouldShow(record: .init(), alreadyDefault: true))
    }

    func testDismissalWaitsEightDaysAndStopsAfterThree() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var record = DefaultBrowserPrompt.dismiss(.init(), at: start)
        XCTAssertEqual(record.dismissals, 1)
        XCTAssertFalse(DefaultBrowserPrompt.shouldShow(record: record, alreadyDefault: false, now: start.addingTimeInterval(7 * 24 * 60 * 60)))
        XCTAssertTrue(DefaultBrowserPrompt.shouldShow(record: record, alreadyDefault: false, now: start.addingTimeInterval(8 * 24 * 60 * 60)))

        record = DefaultBrowserPrompt.dismiss(record, at: start)
        record = DefaultBrowserPrompt.dismiss(record, at: start)
        XCTAssertEqual(record.dismissals, 3)
        XCTAssertFalse(DefaultBrowserPrompt.shouldShow(record: record, alreadyDefault: false, now: start.addingTimeInterval(30 * 24 * 60 * 60)))
    }

    func testDontAskAgainStopsTheReminder() {
        let record = DefaultBrowserPrompt.neverAsk(.init())
        XCTAssertTrue(record.neverAsk)
        XCTAssertFalse(DefaultBrowserPrompt.shouldShow(record: record, alreadyDefault: false, now: Date().addingTimeInterval(40 * 24 * 60 * 60)))
    }

    func testCopyIsShortAndHasNoDashes() {
        let lines = [
            DefaultBrowserPrompt.Copy.title,
            DefaultBrowserPrompt.Copy.detail,
            DefaultBrowserPrompt.Copy.openSettings,
            DefaultBrowserPrompt.Copy.notNow,
            DefaultBrowserPrompt.Copy.never
        ]
        XCTAssertEqual(DefaultBrowserPrompt.Copy.title, "Make Zalla your default")
        for line in lines {
            XCTAssertFalse(line.contains("\u{2014}"))
            XCTAssertFalse(line.contains("\u{2013}"))
            XCTAssertFalse(line.lowercased().contains("no account"))
        }
    }
}
