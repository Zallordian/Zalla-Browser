import XCTest
@testable import Zalla

final class KurtBatchTests: XCTestCase {
    func testNewTabShowsSearchPromptInTheToolbar() {
        XCTAssertEqual(
            CompactAddressChrome.pillTitle(hasPage: false, pageTitle: "", isReaderActive: false),
            "Search or enter a website"
        )
        XCTAssertEqual(
            AddressDisplay.quickActionPillLabel(title: "", url: nil, hasPage: false),
            "Search or enter a website"
        )
        XCTAssertEqual(AddressDisplay.collapsedLabel(url: nil, hasPage: false), "Search or enter a website")
    }

    func testEveryEngineHasALogoAssetName() {
        for engine in SearchEngine.allCases {
            XCTAssertFalse(SearchEngineLogo.assetName(for: engine).isEmpty, engine.rawValue)
        }
        XCTAssertEqual(SearchEngineLogo.assetName(for: .brave), "EngineBrave")
        XCTAssertEqual(SearchEngineLogo.assetName(for: .google), "EngineGoogle")
        XCTAssertTrue(SearchEngineLogo.usesTemplate(for: .custom))
        XCTAssertFalse(SearchEngineLogo.usesTemplate(for: .brave))
        XCTAssertEqual(SearchEngineLogo.recreatedEngines.count, 7)
    }

    func testDefaultWidgetsStayTheOldPagesAndWeatherIsOff() {
        XCTAssertFalse(HomeWeather.defaultEnabled)
        let scratch = UserDefaults(suiteName: "KurtBatchTests.tools")!
        scratch.removePersistentDomain(forName: "KurtBatchTests.tools")
        XCTAssertTrue(HomeWidgets.toolsEnabled(in: scratch))
        let defaults = HomeWidgets.pages(
            sliderEnabled: true,
            showRecentHistory: true,
            isPrivate: false,
            hasHistory: true,
            showTools: true,
            showWeather: false
        )
        XCTAssertEqual(defaults, [.welcome, .clock, .tabs, .recent, .bookmarks, .tools])
        let weather = HomeWidgets.pages(
            sliderEnabled: true,
            showRecentHistory: false,
            isPrivate: false,
            hasHistory: false,
            showTools: true,
            showWeather: true
        )
        XCTAssertEqual(weather, [.welcome, .clock, .tabs, .bookmarks, .tools, .weather])
        let privatePages = HomeWidgets.pages(
            sliderEnabled: true,
            showRecentHistory: true,
            isPrivate: true,
            hasHistory: true,
            showTools: true,
            showWeather: true
        )
        XCTAssertFalse(privatePages.contains(.weather))
        XCTAssertFalse(privatePages.contains(.recent))
    }

    func testWidgetOrderAndHiddenPages() {
        let pages = HomeWidgets.pages(
            sliderEnabled: true,
            showRecentHistory: true,
            isPrivate: false,
            hasHistory: true,
            showTools: true,
            showWeather: true,
            order: [.welcome, .weather, .tools, .tabs, .recent],
            hidden: [.tabs]
        )
        XCTAssertEqual(pages, [.welcome, .weather, .tools, .recent])
    }

    func testTrackerMatcherCountsOnlyRealBlockMatches() {
        var matcher = TrackerBlockMatcher.empty
        matcher.add(rules: TrackerBlockMatcher.parse(json: """
        [
          {"action":{"type":"block"},"trigger":{"url-filter":"^[a-z-]+://([^/]+\\\\.)?tracker\\\\.example[/:]"}},
          {"action":{"type":"block"},"trigger":{"url-filter":"ads\\\\.example/pixel","resource-type":["image"],"load-type":["third-party"]}},
          {"action":{"type":"ignore-previous-rules"},"trigger":{"url-filter":"tracker\\\\.example/ok","if-domain":["*news.example"]}}
        ]
        """))
        let page = URL(string: "https://news.example/story")!
        XCTAssertTrue(matcher.blocks(url: URL(string: "https://cdn.tracker.example/x.js")!, pageURL: page, resourceType: "script"))
        XCTAssertFalse(matcher.blocks(url: URL(string: "https://news.example/app.js")!, pageURL: page, resourceType: "script"))
        XCTAssertTrue(matcher.blocks(url: URL(string: "https://ads.example/pixel")!, pageURL: page, resourceType: "image"))
        XCTAssertFalse(matcher.blocks(url: URL(string: "https://ads.example/pixel")!, pageURL: page, resourceType: "script"))
        XCTAssertFalse(matcher.blocks(url: URL(string: "https://tracker.example/ok")!, pageURL: page, resourceType: "script"))
    }

    func testTrackerTallyDoesNotInflateRepeatsOrThePageItself() {
        var matcher = TrackerBlockMatcher.empty
        matcher.blockedHosts = ["tracker.example"]
        var tally = TrackerBlockTally()
        let page = URL(string: "https://site.example/")!
        let tracker = URL(string: "https://tracker.example/a.js")!
        XCTAssertTrue(tally.consider(url: tracker, pageURL: page, resourceType: "script", matcher: matcher, blockingOn: true))
        XCTAssertFalse(tally.consider(url: tracker, pageURL: page, resourceType: "script", matcher: matcher, blockingOn: true))
        XCTAssertFalse(tally.consider(url: page, pageURL: page, resourceType: "document", matcher: matcher, blockingOn: true))
        XCTAssertFalse(tally.consider(url: tracker, pageURL: page, resourceType: "script", matcher: matcher, blockingOn: false))
    }

    func testPrivacyCountersRecordEachKind() {
        let defaults = UserDefaults(suiteName: "KurtBatchTests.privacy")!
        defaults.removePersistentDomain(forName: "KurtBatchTests.privacy")
        PrivacyReport.record(.linkCleaned, host: "search.brave.com", in: defaults)
        PrivacyReport.record(.cookieBannerDismissed, host: "search.brave.com", in: defaults)
        PrivacyReport.record(.httpsUpgrade, host: "search.brave.com", in: defaults)
        PrivacyReport.record(.trackerBlocked, host: "search.brave.com", in: defaults)
        let counts = PrivacyReport.load(from: defaults).overall
        XCTAssertEqual(counts.linkCleaned, 1)
        XCTAssertEqual(counts.cookieBannerDismissed, 1)
        XCTAssertEqual(counts.httpsUpgrade, 1)
        XCTAssertEqual(counts.trackerBlocked, 1)
        XCTAssertEqual(counts.blocks, 4)
    }

    func testOldPrivacyReportStillLoadsWithoutTrackerCount() throws {
        let json = """
        {"overall":{"linkCleaned":2,"httpsUpgrade":1,"cookieBannerDismissed":3},"byHost":{}}
        """.data(using: .utf8)!
        let store = try JSONDecoder().decode(PrivacyReport.Store.self, from: json)
        XCTAssertEqual(store.overall.linkCleaned, 2)
        XCTAssertEqual(store.overall.trackerBlocked, 0)
        XCTAssertEqual(store.overall.blocks, 6)
    }

    func testSettingsLibraryAndToolsPages() {
        XCTAssertEqual(SettingsPage.library.title, "Library")
        XCTAssertEqual(SettingsPage.tools.title, "Tools")
        XCTAssertTrue(SettingsPage.library.rows.contains(.importBookmarks))
        XCTAssertTrue(SettingsPage.library.rows.contains(.settingsBackup))
        XCTAssertTrue(SettingsPage.library.rows.contains(.downloads))
        XCTAssertTrue(SettingsPage.tools.rows.contains(.howTo))
        XCTAssertTrue(SettingsPage.homeAndNewTab.rows.contains(.homeWidgets))
        XCTAssertTrue(SettingsPage.homeAndNewTab.rows.contains(.weatherWidget))
        XCTAssertTrue(SettingsRowID.searchResults("bookmarks").flatMap(\.rows).contains(.importBookmarks))
        XCTAssertTrue(SettingsRowID.searchResults("weather").flatMap(\.rows).contains(.weatherWidget))
        XCTAssertFalse(SettingsPage.allCases.map(\.title).contains("General"))
        XCTAssertFalse(SettingsPage.allCases.map(\.title).contains("Downloads and Tools"))
    }

    func testUnlockSheetLeavesRoomForTheLastRow() {
        XCTAssertGreaterThanOrEqual(UnlockSheetLayout.scrollBottomPadding, 72)
    }

    func testPrivacyFooterSaysEachSwitch() {
        XCTAssertTrue(SettingsPage.privacy.footer?.contains("Each protection has its own switch") == true)
        XCTAssertFalse(SettingsPage.privacy.footer?.contains("\u{2014}") == true)
    }

    func testMarketingVersionStaysOneOhThree() {
        XCTAssertEqual(Changelog.releases.first?.version, "1.0.3")
    }

    func testPrivacyGlanceDoesNotCallTheNewTabBlockingOff() {
        XCTAssertEqual(MenuPrivacyCard.statusText(blockingOn: true, secure: false, hasSite: false), "Blocking on.")
        XCTAssertEqual(MenuPrivacyCard.statusText(blockingOn: false, secure: false, hasSite: false), "Blocking off.")
        XCTAssertEqual(
            MenuPrivacyCard.statusText(blockingOn: true, secure: true, hasSite: true),
            "Blocking on for this site. Secure connection."
        )
    }
}
