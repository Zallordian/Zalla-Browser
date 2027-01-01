import XCTest
@testable import Zalla

final class TrackerBlockMatcherTests: XCTestCase {
    func testEscapedDomainFiltersPopulateHosts() {
        XCTAssertEqual(
            TrackerBlockMatcher.host(fromDomainFilter: #"^[a-z-]+://([^/]+\.)?00px\.net[/:]"#),
            "00px.net"
        )
        XCTAssertEqual(
            TrackerBlockMatcher.host(fromDomainFilter: #"^[a-z-]+://([^/]+\.)?google\-analytics\.com[/:]"#),
            "google-analytics.com"
        )
        XCTAssertEqual(
            TrackerBlockMatcher.host(fromDomainFilter: #"^https?://([^/]+\.)?example\.com"#),
            "example.com"
        )
        XCTAssertEqual(
            TrackerBlockMatcher.host(fromDomainFilter: ContentBlockingSettings.hostFilter("ads.example.com")),
            "ads.example.com"
        )
        XCTAssertNil(TrackerBlockMatcher.host(fromDomainFilter: #"ads\.example/pixel"#))
    }

    func testBundledListsPopulateThousandsOfHostsAndMatchRealAdsAndTrackers() throws {
        var matcher = TrackerBlockMatcher.empty
        for resource in ["blocklist-privacy", "blocklist-ads-basic"] {
            matcher.add(rules: TrackerBlockMatcher.parse(json: try inflate(resource)))
        }
        XCTAssertGreaterThan(matcher.blockedHosts.count, 5_000, "Domain rules with escaped dots must fill blockedHosts")
        XCTAssertFalse(matcher.blockRules.isEmpty)
        XCTAssertFalse(matcher.exceptionRules.isEmpty)
        XCTAssertLessThan(matcher.blockRules.count, 40_000, "Plain domain rules should leave the regex fallback")

        let page = URL(string: "https://news.example/story")!
        XCTAssertTrue(matcher.blockedHosts.contains("googletagmanager.com") || matcher.blocks(
            url: URL(string: "https://www.googletagmanager.com/gtm.js")!,
            pageURL: page,
            resourceType: "script"
        ))
        XCTAssertTrue(
            matcher.blocks(url: URL(string: "https://www.google-analytics.com/analytics.js")!, pageURL: page, resourceType: "script")
            || matcher.blocks(url: URL(string: "https://google-analytics.com/ga.js")!, pageURL: page, resourceType: "script")
        )
        XCTAssertTrue(
            matcher.blocks(url: URL(string: "https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js")!, pageURL: page, resourceType: "script")
            || matcher.blocks(url: URL(string: "https://g.doubleclick.net/pagead/ads")!, pageURL: page, resourceType: "script")
        )
        XCTAssertFalse(matcher.blocks(url: URL(string: "https://news.example/app.js")!, pageURL: page, resourceType: "script"))
        XCTAssertFalse(matcher.blocks(url: URL(string: "https://cdn.news.example/app.css")!, pageURL: page, resourceType: "style-sheet"))
    }

    func testLifetimeCounterPersistsDedupesAndIncrements() throws {
        let defaults = UserDefaults(suiteName: "TrackerBlockMatcherTests.lifetime")!
        defaults.removePersistentDomain(forName: "TrackerBlockMatcherTests.lifetime")
        PrivacyReport.reset(in: defaults)

        var matcher = TrackerBlockMatcher.empty
        matcher.blockedHosts = ["tracker.example", "ads.example"]
        var tally = TrackerBlockTally()
        let page = URL(string: "https://site.example/")!
        let tracker = URL(string: "https://cdn.tracker.example/a.js")!
        let ad = URL(string: "https://ads.example/pixel")!

        XCTAssertTrue(tally.consider(url: tracker, pageURL: page, resourceType: "script", matcher: matcher, blockingOn: true))
        PrivacyReport.record(.trackerBlocked, host: page.host, in: defaults)
        XCTAssertFalse(tally.consider(url: tracker, pageURL: page, resourceType: "script", matcher: matcher, blockingOn: true))
        XCTAssertTrue(tally.consider(url: ad, pageURL: page, resourceType: "image", matcher: matcher, blockingOn: true))
        PrivacyReport.record(.trackerBlocked, host: page.host, in: defaults)
        XCTAssertFalse(tally.consider(url: page, pageURL: page, resourceType: "document", matcher: matcher, blockingOn: true))

        XCTAssertEqual(PrivacyReport.lifetimeBlocked(in: defaults), 2)
        PrivacyReport.flush(in: defaults)
        XCTAssertEqual(PrivacyReport.load(from: defaults).overall.trackerBlocked, 2)
        XCTAssertEqual(PrivacyReport.counts(forHost: "site.example", in: defaults).trackerBlocked, 2)

        let disk = try XCTUnwrap(defaults.data(forKey: PrivacyReport.storageKey))
        XCTAssertEqual(try JSONDecoder().decode(PrivacyReport.Store.self, from: disk).overall.trackerBlocked, 2)
    }

    func testWatchScriptDebouncesAndAvoidsDoubleReports() {
        XCTAssertTrue(TrackerBlockWatch.script.contains("setTimeout(scan, 300)"))
        XCTAssertTrue(TrackerBlockWatch.script.contains("if (seen[url])"))
        XCTAssertTrue(TrackerBlockWatch.script.contains("PerformanceObserver"))
        XCTAssertTrue(TrackerBlockWatch.script.contains("addEventListener('error'"))
        XCTAssertTrue(TrackerBlockWatch.script.contains("getEntriesByType('resource')"))
        XCTAssertFalse(TrackerBlockWatch.script.contains("\u{2014}"))
    }

    func testHomeBlockedCountCopyStaysCompact() {
        XCTAssertEqual(HomeBlockedCount.label(1248), "\(1248.formatted()) blocked")
        XCTAssertFalse(HomeBlockedCount.label(1248).contains("\u{2014}"))
        XCTAssertTrue(HomeBlockedCount.accessibilityLabel(1248).contains("ads and trackers"))
        XCTAssertEqual(HomeBlockedCount.accessibilityLabel(1), "1 ad or tracker blocked")
    }

    private func inflate(_ resource: String) throws -> String {
        let url = try XCTUnwrap(Bundle.main.url(forResource: resource, withExtension: "deflate"), resource)
        let packed = try Data(contentsOf: url)
        let inflated = try (packed as NSData).decompressed(using: .zlib)
        return try XCTUnwrap(String(data: inflated as Data, encoding: .utf8))
    }
}
