import XCTest
@testable import Zalla

final class ApprovedFixesTests: XCTestCase {
    func testPrivateDownloadsAreSplitOut() {
        let keep = DownloadRecord(filename: "notes.txt", sourceURL: URL(string: "https://example.com/notes.txt")!, isPrivate: false)
        let drop = DownloadRecord(filename: "secret.txt", sourceURL: URL(string: "https://example.com/secret.txt")!, isPrivate: true)
        let split = DownloadsStore.separatingPrivate([keep, drop])
        XCTAssertEqual(split.keep, [keep])
        XCTAssertEqual(split.drop, [drop])
    }

    func testSuggestionParserReadsTheCommonShapes() {
        let openSearch = Data("[\"zalla\", [\"zalla browser\", \"zalla\"]]".utf8)
        XCTAssertEqual(SearchSuggestions.parse(openSearch), ["zalla browser", "zalla"])
        let phrases = Data("[{\"phrase\":\"zalla browser\"},{\"phrase\":\"zalla\"}]".utf8)
        XCTAssertEqual(SearchSuggestions.parse(phrases), ["zalla browser", "zalla"])
        let wrapped = Data("{\"suggestions\":[\"one\",\"two\"]}".utf8)
        XCTAssertEqual(SearchSuggestions.parse(wrapped), ["one", "two"])
        XCTAssertEqual(SearchSuggestions.parse(Data("nope".utf8)), [])
    }

    func testSuggestionEndpointsStayOnTheEngine() {
        let brave = SearchSuggestions.endpoint(engine: .brave, query: "zalla browser")
        XCTAssertEqual(brave?.host, "search.brave.com")
        XCTAssertTrue(brave?.absoluteString.contains("q=zalla") == true)
        XCTAssertNil(SearchSuggestions.endpoint(engine: .kagi, query: "zalla"))
        XCTAssertNil(SearchSuggestions.endpoint(engine: .brave, query: " "))
    }

    func testSuggestionsDefaultOn() {
        XCTAssertTrue(SearchSuggestions.isEnabled(nil))
        XCTAssertFalse(SearchSuggestions.isEnabled(false))
    }

    func testReaderScriptIgnoresOverlaysAndDoesNotUseAnEmDash() {
        XCTAssertTrue(ReaderMode.extractScript.contains("aria-modal"))
        XCTAssertTrue(ReaderMode.extractScript.contains("centralNotice"))
        XCTAssertTrue(ReaderMode.extractScript.contains("textContent"))
        XCTAssertFalse(ReaderMode.extractScript.contains("\u{2014}"))
    }

    func testNewTabPillShowsTheSearchPrompt() {
        XCTAssertEqual(
            CompactAddressChrome.pillTitle(hasPage: false, pageTitle: "New tab", isReaderActive: false),
            "Search or enter a website"
        )
    }

    func testBackdropPrefersTheSampledPageColor() {
        let page = PageRGB(red: 0.14, green: 0.15, blue: 0.18)
        XCTAssertEqual(PageColor.backdrop(sample: page, theme: .white), page)
        XCTAssertNil(PageColor.backdrop(sample: nil, theme: PageRGB(red: 0, green: 0, blue: 0, alpha: 0.2)))
    }

    func testBlockTotalAddsRealEventsOnly() {
        var counts = PrivacyReport.Counts()
        counts.linkCleaned = 2
        counts.httpsUpgrade = 1
        counts.cookieBannerDismissed = 4
        XCTAssertEqual(counts.blocks, 7)
        counts.trackerBlocked = 3
        XCTAssertEqual(counts.blocks, 10)
    }
}
