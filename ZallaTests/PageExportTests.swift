import XCTest
@testable import Zalla

final class PageExportTests: XCTestCase {
    func testFilenameUsesTheTitleAndFormatExtension() {
        XCTAssertEqual(PageExport.filename(title: "Brave Search", host: "search.brave.com", format: .pdf), "Brave Search.pdf")
        XCTAssertEqual(PageExport.filename(title: "Brave Search", host: "search.brave.com", format: .html), "Brave Search.html")
        XCTAssertEqual(PageExport.filename(title: "Brave Search", host: "search.brave.com", format: .webArchive), "Brave Search.webarchive")
    }

    func testFilenameStripsCharactersFilesCannotUse() {
        XCTAssertEqual(
            PageExport.filename(title: "News/Today: \"Top\"?", host: nil, format: .pdf),
            "News-Today- -Top--.pdf"
        )
        XCTAssertEqual(PageExport.filename(title: "   ", host: "example.com", format: .pdf), "example.com.pdf")
        XCTAssertEqual(PageExport.filename(title: "", host: nil, format: .html), "Page.html")
        XCTAssertFalse(PageExport.filename(title: "A/B", host: nil, format: .pdf).contains("/"))
        XCTAssertFalse(PageExport.filename(title: "A/B", host: nil, format: .pdf).contains("\u{2014}"))
    }

    func testFormatSelectionKeepsTheThreeSaveChoices() {
        XCTAssertEqual(PageSaveFormat.allCases.map(\.menuTitle), ["PDF", "Web Archive", "HTML"])
        XCTAssertEqual(PageSaveFormat.pdf.fileExtension, "pdf")
        XCTAssertEqual(PageSaveFormat.webArchive.fileExtension, "webarchive")
        XCTAssertEqual(PageSaveFormat.html.fileExtension, "html")
    }

    func testPrivateTabsDoNotKeepADownloadsCopy() {
        XCTAssertTrue(PageExport.keepsCopyInDownloads(isPrivate: false))
        XCTAssertFalse(PageExport.keepsCopyInDownloads(isPrivate: true))
    }

    func testHTMLGetsABaseAddress() {
        let html = PageExport.htmlDocument(outerHTML: "<html><head><title>Hi</title></head><body></body></html>", pageURL: URL(string: "https://example.com/a"))
        XCTAssertTrue(html.contains("<base href=\"https://example.com/a\">"))
        XCTAssertTrue(html.contains("<title>Hi</title>"))
    }
}
