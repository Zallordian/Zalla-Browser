import XCTest
@testable import Zalla

final class BraveSearchNoticeTests: XCTestCase {
    func testNoticeIsHiddenByDefault() {
        let defaults = UserDefaults(suiteName: "BraveSearchNoticeTests")!
        defaults.removePersistentDomain(forName: "BraveSearchNoticeTests")
        XCTAssertFalse(BraveSearchNotice.showsNotice(in: defaults))
        XCTAssertTrue(BraveSearchNotice.hidesNotice(for: URL(string: "https://search.brave.com/search?q=zalla"), in: defaults))
        XCTAssertFalse(BraveSearchNotice.hidesNotice(for: URL(string: "https://www.bing.com"), in: defaults))
    }

    func testToggleShowsTheNoticeAgain() {
        let defaults = UserDefaults(suiteName: "BraveSearchNoticeShownTests")!
        defaults.removePersistentDomain(forName: "BraveSearchNoticeShownTests")
        defaults.set(true, forKey: BraveSearchNotice.storageKey)
        XCTAssertTrue(BraveSearchNotice.showsNotice(in: defaults))
        XCTAssertFalse(BraveSearchNotice.hidesNotice(for: URL(string: "https://search.brave.com"), in: defaults))
    }

    func testHideScriptTargetsTheMetricsNoticeOnly() {
        XCTAssertTrue(BraveSearchNotice.hideScript.contains("usage-metrics-notice"))
        XCTAssertTrue(BraveSearchNotice.hideScript.contains("usage metrics"))
        XCTAssertTrue(BraveSearchNotice.hideScript.contains("shadowRoot"))
        XCTAssertTrue(BraveSearchNotice.hideScript.contains("search.brave.com") == false)
        XCTAssertFalse(BraveSearchNotice.hideScript.contains("querySelectorAll('*')"))
        XCTAssertFalse(BraveSearchNotice.hideScript.contains("querySelectorAll(\"*\")"))
        XCTAssertFalse(BraveSearchNotice.hideScript.contains("innerText"))
        XCTAssertTrue(BraveSearchNotice.hideScript.contains("setTimeout(hide, 300)"))
        XCTAssertTrue(BraveSearchNotice.hideScript.contains("__zallaHideBraveNoticeInstalled"))
        XCTAssertFalse(BraveSearchNotice.hideScript.contains("\u{2014}"))
        XCTAssertEqual(SettingsRowID.braveSearchNotice.page, .search)
        XCTAssertEqual(SettingsRowID.braveSearchNotice.title, "Show Brave Search usage notice")
        XCTAssertFalse(BraveSearchNotice.defaultShow)
    }
}
