import XCTest
import UIKit
@testable import Zalla

/// Build 48: site icons. Later builds keep fetching a site's own high-resolution icon for new shortcuts.
final class FaviconTests: XCTestCase {
    let page = URL(string: "https://www.wps.com/office/")!

    func testSizesParsing() {
        XCTAssertEqual(FaviconPicker.largestSide("16x16 32x32"), 32)
        XCTAssertEqual(FaviconPicker.largestSide("180X180"), 180)
        XCTAssertEqual(FaviconPicker.largestSide("any"), 0)
        XCTAssertEqual(FaviconPicker.largestSide(nil), 0)
    }

    func testOrderPrefersSquarePNGNear180ThenRootIconsThenSVG() {
        let links = [
            ["href": "/icon.svg", "rel": "icon", "type": "image/svg+xml"],
            ["href": "/fav-16.png", "rel": "icon", "sizes": "16x16"],
            ["href": "/apple-touch-icon.png", "rel": "apple-touch-icon"],
            ["href": "https://cdn.wps.com/i/192.webp", "rel": "icon", "sizes": "192x192"],
            ["href": "/icon-180.png", "rel": "icon", "sizes": "180x180", "type": "image/png"]
        ]
        let order = FaviconPicker.ordered(FaviconPicker.candidates(from: links, pageURL: page), pageURL: page)
        XCTAssertEqual(order.first?.absoluteString, "https://www.wps.com/apple-touch-icon.png")
        XCTAssertTrue(order.map(\.absoluteString).contains("https://www.wps.com/icon-180.png"))
        XCTAssertLessThan(
            order.firstIndex(of: URL(string: "https://www.wps.com/icon-180.png")!)!,
            order.firstIndex(of: URL(string: "https://www.wps.com/fav-16.png")!)!
        )
        XCTAssertTrue(order.map(\.absoluteString).contains("https://www.wps.com/favicon.ico"))
        XCTAssertEqual(order.last?.absoluteString, "https://www.wps.com/icon.svg")
        XCTAssertFalse(order.contains { $0.host?.contains("google.com") == true && $0.path.contains("s2") })
        XCTAssertFalse(order.contains { $0.host?.contains("duckduckgo") == true })
    }

    func testNoLinksFallsBackToTouchIconThenRootFavicon() {
        let order = FaviconPicker.ordered([], pageURL: page).map(\.absoluteString)
        XCTAssertEqual(order.first, "https://www.wps.com/apple-touch-icon.png")
        XCTAssertTrue(order.contains("https://www.wps.com/favicon.ico"))
        XCTAssertTrue(order.contains("https://wps.com/apple-touch-icon.png"))
    }

    func testHTMLLinkTagsAreReadWithoutAThirdPartyService() {
        let html = """
        <html><head>
        <link rel="icon" href="/fav-32.png" sizes="32x32" type="image/png">
        <link rel="apple-touch-icon" href="/touch.png" sizes="180x180">
        <link rel="stylesheet" href="/app.css">
        </head></html>
        """
        let links = FaviconPicker.links(fromHTML: html)
        XCTAssertEqual(links.count, 2)
        let order = FaviconPicker.ordered(FaviconPicker.candidates(from: links, pageURL: page), pageURL: page)
        XCTAssertEqual(order.first?.absoluteString, "https://www.wps.com/touch.png")
        XCTAssertFalse(order.contains { $0.host?.contains("google") == true || $0.host?.contains("duckduckgo") == true })
    }

    func testProtonMarkupPrefersTheTouchIcon() {
        let html = """
        <html><head>
        <link rel="apple-touch-icon" sizes="180x180" href="/favicons/apple-touch-icon.png">
        <link rel="icon" type="image/png" sizes="32x32" href="/favicons/favicon-32x32.png">
        <link rel="icon" type="image/png" sizes="16x16" href="/favicons/favicon-16x16.png">
        <link rel="mask-icon" href="/favicons/safari-pinned-tab.svg" color="#6d4aff">
        <link rel="shortcut icon" href="/favicons/favicon.ico">
        <link rel="manifest" href="/site.webmanifest">
        </head></html>
        """
        let proton = URL(string: "https://proton.me")!
        let links = FaviconPicker.links(fromHTML: html)
        XCTAssertEqual(links.count, 6)
        let order = FaviconPicker.ordered(FaviconPicker.candidates(from: links.filter { $0["rel"] != "manifest" }, pageURL: proton), pageURL: proton)
        XCTAssertEqual(order.first?.absoluteString, "https://proton.me/favicons/apple-touch-icon.png")
        XCTAssertTrue(order.map(\.absoluteString).contains("https://proton.me/favicon.ico"))
    }

    func testGoogleProtocolRelativeAndTouchIcons() {
        let html = """
        <link href="//www.gstatic.com/images/branding/searchlogo/ico/favicon.ico" rel="icon">
        <link href="/images/branding/product_ios/3x/googleg_60dp.png" rel="apple-touch-icon" sizes="180x180">
        """
        let google = URL(string: "https://www.google.com")!
        let links = FaviconPicker.links(fromHTML: html)
        let candidates = FaviconPicker.candidates(from: links, pageURL: google)
        XCTAssertEqual(candidates.map(\.url.host), ["www.gstatic.com", "www.google.com"])
        let order = FaviconPicker.ordered(candidates, pageURL: google)
        XCTAssertEqual(order.first?.absoluteString, "https://www.google.com/images/branding/product_ios/3x/googleg_60dp.png")
        XCTAssertEqual(FaviconPicker.resolvedURL("//www.gstatic.com/favicon.ico", pageURL: google)?.absoluteString, "https://www.gstatic.com/favicon.ico")
    }

    func testMailProtonFallsBackToTheParentHost() {
        let mail = URL(string: "https://mail.proton.me")!
        let hosts = FaviconPicker.lookupPageURLs(for: mail).map(\.host)
        XCTAssertEqual(hosts, ["mail.proton.me", "proton.me"])
        let known = FaviconPicker.wellKnownIcons(for: mail).map(\.absoluteString)
        XCTAssertTrue(known.contains("https://mail.proton.me/apple-touch-icon.png"))
        XCTAssertTrue(known.contains("https://proton.me/favicons/apple-touch-icon.png"))
        XCTAssertTrue(known.contains("https://proton.me/favicon.ico"))
    }

    func testBaseHrefAndRedirectedDocumentResolveRelativeIcons() {
        let html = #"<html><head><base href="https://proton.me/mail"><link rel="apple-touch-icon" href="/favicons/apple-touch-icon.png" sizes="180x180"></head></html>"#
        let redirected = URL(string: "https://proton.me/mail")!
        let document = FaviconPicker.documentURL(fromHTML: html, pageURL: URL(string: "https://protonmail.com")!)
        XCTAssertEqual(document.absoluteString, "https://proton.me/mail")
        let links = FaviconPicker.links(fromHTML: html)
        let order = FaviconPicker.ordered(FaviconPicker.candidates(from: links, pageURL: document), pageURL: redirected)
        XCTAssertEqual(order.first?.absoluteString, "https://proton.me/favicons/apple-touch-icon.png")
    }

    func testGzipHTMLIsUnpackedBeforeIconLinksAreRead() {
        let packed = Data([
            31, 139, 8, 0, 0, 0, 0, 0, 2, 3, 179, 201, 40, 201, 205, 177, 179, 201, 72, 77, 76, 177, 179, 201, 201, 204, 203, 86, 40, 74, 205, 177, 85, 74, 44, 40, 200, 73, 213, 45, 201, 47, 77, 206, 208, 205, 76, 206, 207, 83, 82, 200, 40, 74, 77, 179, 85, 210, 7, 11, 233, 21, 228, 165, 43, 41, 20, 103, 86, 165, 22, 219, 42, 25, 90, 24, 84, 0, 177, 146, 157, 141, 62, 196, 20, 125, 176, 145, 0, 185, 220, 218, 88, 89, 0, 0, 0
        ])
        let html = String(data: FaviconPicker.uncompressed(packed), encoding: .utf8) ?? ""
        XCTAssertTrue(html.contains("apple-touch-icon"))
        XCTAssertEqual(FaviconPicker.links(fromHTML: html).first?["href"], "/touch.png")
        XCTAssertFalse(FaviconPicker.looksLikeHTML(packed) && html.isEmpty)
    }

    func testHTMLIsNotTreatedAsAnIcon() {
        let html = Data("<!doctype html><html><body>Proton Mail</body></html>".utf8)
        XCTAssertTrue(FaviconPicker.looksLikeHTML(html))
        XCTAssertFalse(FaviconPicker.looksLikeImage(html))
    }

    func testFetchOnlyForSitesThePersonAddedOrVisited() {
        let allowed = FaviconPicker.allowedHosts(
            shortcuts: [HomeShortcut(title: "Google", urlString: "https://www.google.com", symbolName: "magnifyingglass")],
            bookmarks: [SavedPage(title: "WPS", url: URL(string: "https://www.wps.com")!)],
            history: []
        )
        XCTAssertTrue(FaviconPicker.mayFetch(host: "google.com", allowedHosts: allowed))
        XCTAssertTrue(FaviconPicker.mayFetch(host: "www.wps.com", allowedHosts: allowed))
        XCTAssertFalse(FaviconPicker.mayFetch(host: "tracker.example", allowedHosts: allowed))
        XCTAssertFalse(FaviconSettings.storageKey.isEmpty)
        XCTAssertTrue(FaviconSettings.defaultEnabled)
    }

    func testHttpIconOnHttpsPageIsUpgradedAndJunkIgnored() {
        let links = [["href": "http://www.wps.com/a.png", "rel": "icon"], ["href": "javascript:alert(1)", "rel": "icon"], ["rel": "icon"]]
        let candidates = FaviconPicker.candidates(from: links, pageURL: page)
        XCTAssertEqual(candidates.map(\.url.absoluteString), ["https://www.wps.com/a.png"])
        XCTAssertEqual(FaviconPicker.httpsURL(for: URL(string: "http://protonmail.com")!).absoluteString, "https://protonmail.com")
    }

    func testManifestIcons() {
        let json = #"{"icons":[{"src":"/m-512.png","sizes":"512x512","type":"image/png"},{"nope":1}]}"#
        let links = FaviconPicker.manifestLinks(Data(json.utf8))
        XCTAssertEqual(links.count, 1)
        XCTAssertEqual(links.first?["sizes"], "512x512")
        XCTAssertTrue(FaviconPicker.manifestLinks(Data("junk".utf8)).isEmpty)
    }

    func testKeysAndLetters() {
        XCTAssertEqual(FaviconPicker.key(for: "WWW.WPS.com"), "wps.com")
        XCTAssertNil(FaviconPicker.key(for: nil))
        XCTAssertEqual(FaviconPicker.letter(for: "www.wps.com"), "W")
        XCTAssertEqual(FaviconPicker.letter(for: "9gag.com"), "9")
        XCTAssertEqual(FaviconPicker.letter(for: nil), "?")
    }

    @MainActor
    func testCacheStoresAndBurnClears() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = FaviconStore(directory: folder)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 16, height: 16)).image { ctx in
            UIColor.red.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 16, height: 16))
        }
        store.store(image, for: "wps.com", sourceSide: 16)
        XCTAssertNotNil(store.image(for: "www.wps.com"))
        XCTAssertEqual(store.cachedSide(for: "wps.com"), 16)
        XCTAssertFalse(store.hasCrispIcon(for: "wps.com"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.fileURL(for: "wps.com").path))
        store.removeAll()
        XCTAssertNil(store.image(for: "wps.com"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
    }

    // FaviconStore is main actor isolated, so its static decode is too.
    @MainActor
    func testDecodeRejectsNonImages() {
        XCTAssertNil(FaviconStore.decode(Data("<svg></svg>".utf8)))
        XCTAssertNil(FaviconStore.decode(Data("<!doctype html><html></html>".utf8)))
        let decoded = FaviconStore.decode(png(side: 32, color: .blue))
        XCTAssertEqual(decoded?.image.size, CGSize(width: 32, height: 32))
        XCTAssertEqual(decoded?.sourceSide, 32)
    }

    @MainActor
    func testDecodeKeepsTheLargestICOFrame() {
        let small = png(side: 16, color: .red)
        let large = png(side: 32, color: .blue)
        let decoded = FaviconStore.decode(ico(frames: [(16, small), (32, large)]))
        XCTAssertEqual(decoded?.sourceSide, 32)
        XCTAssertEqual(decoded?.image.size, CGSize(width: 32, height: 32))
    }

    @MainActor
    func testNewShortcutFetchStoresTheSiteIconAndRefreshes() async throws {
        FaviconMockProtocol.reset()
        let pageHTML = """
        <html><head>
        <link rel="icon" href="/tiny.ico" sizes="16x16">
        <link rel="apple-touch-icon" href="/touch.png" sizes="180x180">
        </head></html>
        """
        let touch = png(side: 180, color: .purple)
        let tiny = ico(frames: [(16, png(side: 16, color: .gray))])
        FaviconMockProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path == "/" || path.isEmpty {
                return (200, "text/html", Data(pageHTML.utf8))
            }
            if path == "/touch.png" {
                return (200, "image/png", touch)
            }
            if path == "/tiny.ico" {
                return (200, "image/x-icon", tiny)
            }
            return (404, "text/plain", Data())
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = FaviconStore(directory: folder, session: FaviconMockProtocol.session())
        let url = URL(string: "https://newly-added.example")!
        XCTAssertFalse(store.isAllowed(url))
        store.fetchAddedSite(url)
        XCTAssertTrue(store.isAllowed(url), "Adding a shortcut must allow that host before the icon lookup starts")
        for _ in 0..<100 where store.image(for: "newly-added.example") == nil || store.revision == 0 {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertNotNil(store.image(for: "newly-added.example"))
        XCTAssertGreaterThanOrEqual(store.cachedSide(for: "newly-added.example"), 180)
        XCTAssertTrue(store.hasCrispIcon(for: "newly-added.example"))
        XCTAssertGreaterThan(store.revision, 0, "A newly added shortcut must bump revision so the icon UI refreshes")
        store.removeAll()
    }

    @MainActor
    func testFailedLookupIsNotCachedAsAPermanentMiss() async {
        FaviconMockProtocol.reset()
        FaviconMockProtocol.handler = { _ in (503, "text/plain", Data("down".utf8)) }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = FaviconStore(directory: folder, session: FaviconMockProtocol.session())
        let url = URL(string: "https://temporarily-down.example")!
        store.allow(url: url)
        await store.fetchFromSite(url, force: true)
        XCTAssertNil(store.image(for: "temporarily-down.example"))

        let touch = png(side: 180, color: .green)
        FaviconMockProtocol.handler = { request in
            if request.url?.path == "/touch.png" { return (200, "image/png", touch) }
            if request.url?.path == "/" || request.url?.path.isEmpty == true {
                return (200, "text/html", Data(#"<link rel="apple-touch-icon" href="/touch.png" sizes="180x180">"#.utf8))
            }
            return (404, "text/plain", Data())
        }
        await store.fetchFromSite(url, force: true)
        XCTAssertNotNil(store.image(for: "temporarily-down.example"))
        store.removeAll()
    }

    func testFallbackLetterUsesTheDomain() {
        XCTAssertEqual(FaviconPicker.letter(for: "www.google.com"), "G")
        XCTAssertEqual(FaviconPicker.letter(for: "proton.me"), "P")
        XCTAssertEqual(FaviconPicker.letter(for: nil), "?")
    }

    func testPrefetchConcurrencyIsCapped() {
        XCTAssertEqual(FaviconStore.prefetchConcurrency, 4)
        XCTAssertGreaterThanOrEqual(FaviconStore.prefetchConcurrency, 3)
        XCTAssertLessThanOrEqual(FaviconStore.prefetchConcurrency, 4)
    }

    @MainActor
    func testSmallIconLookupIsRememberedAcrossStoreRestarts() async {
        FaviconMockProtocol.reset()
        let tiny = png(side: 32, color: .orange)
        FaviconMockProtocol.handler = { request in
            if request.url?.path == "/favicon.ico" || request.url?.path == "/favicon.png" {
                return (200, "image/png", tiny)
            }
            if request.url?.path == "/" || request.url?.path.isEmpty == true {
                return (200, "text/html", Data(#"<link rel="icon" href="/favicon.png" sizes="32x32">"#.utf8))
            }
            return (404, "text/plain", Data())
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = FaviconStore(directory: folder, session: FaviconMockProtocol.session())
        let url = URL(string: "https://small-icon.example")!
        store.allow(url: url)
        await store.fetchFromSite(url, force: true)
        XCTAssertNotNil(store.image(for: "small-icon.example"))
        XCTAssertLessThan(store.cachedSide(for: "small-icon.example"), FaviconPicker.crispSide)
        XCTAssertTrue(store.hasFreshLookup(for: "small-icon.example"))

        let relaunched = FaviconStore(directory: folder, session: FaviconMockProtocol.session())
        XCTAssertTrue(relaunched.hasFreshLookup(for: "small-icon.example"))
        store.removeAll()
    }

    @MainActor
    func testDeferredRestoreTabDoesNotCreateAWebViewUntilNeeded() {
        let tab = BrowserTab(isPrivate: false, deferWebView: true)
        XCTAssertFalse(tab.hasWebView)
        _ = tab.webView
        XCTAssertTrue(tab.hasWebView)
        XCTAssertTrue(tab.webView.configuration.websiteDataStore.isPersistent)
    }

    private func png(side: Int, color: UIColor) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { ctx in
            color.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: side, height: side))
        }.pngData()!
    }

    private func ico(frames: [(Int, Data)]) -> Data {
        var data = Data()
        func append16(_ value: UInt16) {
            var v = value.littleEndian
            withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
        }
        func append32(_ value: UInt32) {
            var v = value.littleEndian
            withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
        }
        append16(0)
        append16(1)
        append16(UInt16(frames.count))
        var offset = 6 + 16 * frames.count
        for (side, png) in frames {
            data.append(UInt8(side >= 256 ? 0 : side))
            data.append(UInt8(side >= 256 ? 0 : side))
            data.append(0)
            data.append(0)
            append16(1)
            append16(32)
            append32(UInt32(png.count))
            append32(UInt32(offset))
            offset += png.count
        }
        for (_, png) in frames { data.append(png) }
        return data
    }
}

/// Serves canned site responses so icon lookup tests never leave the device or call a favicon proxy.
final class FaviconMockProtocol: URLProtocol {
    static var handler: ((URLRequest) -> (Int, String, Data))?

    static func reset() { handler = nil }

    static func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FaviconMockProtocol.self]
        return URLSession(configuration: config)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let result = Self.handler?(request) ?? (404, "text/plain", Data())
        let response = HTTPURLResponse(
            url: request.url ?? URL(string: "https://example.invalid")!,
            statusCode: result.0,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": result.1]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: result.2)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
