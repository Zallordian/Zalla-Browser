import XCTest
@testable import Zalla

final class HomeWidgetEditorTests: XCTestCase {
    private func scratch(_ name: String) -> UserDefaults {
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    func testToolsAddRemoveAndReorder() {
        var tools = HomeToolID.defaultOrder
        XCTAssertEqual(tools, [.burn, .privateTab, .privacyReport, .reader, .find, .desktop])
        XCTAssertTrue(HomeToolsSettings.add(.downloads, to: &tools))
        XCTAssertFalse(HomeToolsSettings.add(.downloads, to: &tools))
        XCTAssertEqual(tools.last, .downloads)
        XCTAssertTrue(HomeToolsSettings.remove(.reader, from: &tools))
        XCTAssertFalse(tools.contains(.reader))
        HomeToolsSettings.move(&tools, from: IndexSet(integer: 0), to: 3)
        XCTAssertEqual(tools.first, .privateTab)
        XCTAssertTrue(HomeToolID.listen.needsUnlock)
        XCTAssertTrue(HomeToolID.tabGroups.needsUnlock)
        XCTAssertFalse(HomeToolID.burn.needsUnlock)
        XCTAssertEqual(HomeToolsSettings.available(excluding: tools).contains(.downloads), false)
        XCTAssertTrue(HomeToolID.allCases.contains(.listen))
        XCTAssertTrue(HomeToolID.allCases.contains(.settings))
    }

    func testEachWidgetSettingsRoundTrip() {
        let defaults = scratch("HomeWidgetEditorTests.settings")

        var clock = HomeClock.Settings.defaults
        clock.style = .analog
        clock.dateFormat = .numeric
        clock.hour24 = true
        HomeClock.save(clock, in: defaults)
        XCTAssertEqual(HomeClock.load(from: defaults).style, .analog)
        XCTAssertEqual(HomeClock.load(from: defaults).dateFormat, .numeric)

        var weather = HomeWeatherSettings.Snapshot.defaults
        weather.showEffects = false
        weather.showClock = false
        weather.units = .celsius
        HomeWeatherSettings.save(weather, in: defaults)
        let loadedWeather = HomeWeatherSettings.load(from: defaults)
        XCTAssertFalse(loadedWeather.showEffects)
        XCTAssertFalse(loadedWeather.showClock)
        XCTAssertEqual(loadedWeather.units, .celsius)
        XCTAssertTrue(HomeWeatherSettings.Snapshot.defaults.showClock)

        HomeToolsSettings.save([.settings, .burn, .history], in: defaults)
        XCTAssertEqual(HomeToolsSettings.load(from: defaults), [.settings, .burn, .history])

        var tabs = HomeTabsSettings.defaults
        tabs.itemCount = 6
        tabs.layout = .grid
        tabs.showFavicons = false
        tabs.excludedHosts = ["News.Example.com"]
        HomeTabsSettings.save(tabs, in: defaults)
        let loadedTabs = HomeTabsSettings.load(from: defaults)
        XCTAssertEqual(loadedTabs.itemCount, 6)
        XCTAssertEqual(loadedTabs.layout, .grid)
        XCTAssertFalse(loadedTabs.showFavicons)
        XCTAssertEqual(loadedTabs.excludedHosts, ["news.example.com"])

        var recent = HomeRecentSettings.defaults
        recent.itemCount = 5
        recent.layout = .grid
        recent.clearedAt = Date(timeIntervalSince1970: 100)
        recent.excludedHosts = ["ads.example"]
        HomeRecentSettings.save(recent, in: defaults)
        let loadedRecent = HomeRecentSettings.load(from: defaults)
        XCTAssertEqual(loadedRecent.itemCount, 5)
        XCTAssertEqual(loadedRecent.layout, .grid)
        XCTAssertEqual(loadedRecent.clearedAt, Date(timeIntervalSince1970: 100))
        XCTAssertEqual(loadedRecent.excludedHosts, ["ads.example"])

        var bookmarks = HomeBookmarksSettings.defaults
        bookmarks.layout = .list
        bookmarks.iconSize = .large
        bookmarks.itemCount = 3
        bookmarks.pinnedURLs = ["https://b.example", "https://a.example"]
        HomeBookmarksSettings.save(bookmarks, in: defaults)
        HomeBookmarksSettings.setEnabled(false, in: defaults)
        let loadedBookmarks = HomeBookmarksSettings.load(from: defaults)
        XCTAssertEqual(loadedBookmarks.layout, .list)
        XCTAssertEqual(loadedBookmarks.iconSize, .large)
        XCTAssertEqual(loadedBookmarks.pinnedURLs, ["https://b.example", "https://a.example"])
        XCTAssertFalse(HomeBookmarksSettings.isEnabled(in: defaults))

        let pages = [
            SavedPage(title: "A", url: URL(string: "https://a.example")!),
            SavedPage(title: "B", url: URL(string: "https://b.example")!),
            SavedPage(title: "C", url: URL(string: "https://c.example")!)
        ]
        XCTAssertEqual(loadedBookmarks.visible(from: pages).map(\.title), ["B", "A", "C"])
    }

    func testBackupKeepsWidgetSettings() throws {
        let defaults = scratch("HomeWidgetEditorTests.backup")
        HomeToolsSettings.save([.downloads, .burn], in: defaults)
        var clock = HomeClock.Settings.defaults
        clock.style = .analog
        HomeClock.save(clock, in: defaults)
        var weather = HomeWeatherSettings.Snapshot.defaults
        weather.showClock = false
        HomeWeatherSettings.save(weather, in: defaults)

        let data = try SettingsBackup.exportData(from: defaults)
        HomeToolsSettings.save([.reader], in: defaults)
        HomeClock.resetToDefaults(in: defaults)
        HomeWeatherSettings.resetToDefaults(in: defaults)

        let imported = SettingsBackup.importData(data, to: defaults)
        guard case .success = imported else { return XCTFail("import failed") }
        XCTAssertEqual(HomeToolsSettings.load(from: defaults), [.downloads, .burn])
        XCTAssertEqual(HomeClock.load(from: defaults).style, .analog)
        XCTAssertFalse(HomeWeatherSettings.load(from: defaults).showClock)
    }

    func testOldBackupWithoutWidgetsStillImports() throws {
        let defaults = scratch("HomeWidgetEditorTests.oldbackup")
        let data = try SettingsBackup.exportData(from: defaults)
        var document = try JSONDecoder().decode(SettingsBackup.Document.self, from: data)
        document.homeWidgets = nil
        let stripped = try JSONEncoder().encode(document)
        XCTAssertEqual(SettingsBackup.validate(stripped).map(\.themeID), .success(document.themeID))
        guard case .success = SettingsBackup.importData(stripped, to: defaults) else {
            return XCTFail("old backup should still import")
        }
    }

    func testWidgetCopyHasNoDashes() {
        for tool in HomeToolID.allCases {
            XCTAssertFalse(tool.title.contains("\u{2014}"), tool.title)
        }
        XCTAssertFalse(HomeClock.DateFormat.weekdayMonthDay.title.contains("\u{2014}"))
    }
}
