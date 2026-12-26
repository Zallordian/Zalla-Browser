import XCTest
@testable import Zalla

final class PremiumUpgradeTests: XCTestCase {
    func testQuickActionsStillRouteBurnToConfirm() {
        XCTAssertEqual(QuickAction.newPrivateTab.step, .newPrivateTab)
        XCTAssertEqual(QuickAction.search.step, .focusAddressBar)
        XCTAssertEqual(QuickAction.burn.step, .confirmBurn)
        XCTAssertTrue(ZallaIntentRouting.burnAlwaysConfirms())
        XCTAssertEqual(ZallaIntentRouting.action(forIntentNamed: "NewPrivateTabIntent"), .newPrivateTab)
        XCTAssertEqual(ZallaIntentRouting.action(forIntentNamed: "BurnItAllIntent"), .burn)
        XCTAssertEqual(ZallaIntentRouting.action(forIntentNamed: "OpenZallaSearchIntent"), .search)
        XCTAssertEqual(QuickAction.resolve(url: URL(string: "zalla://burn")!), .burn)
        XCTAssertEqual(QuickAction.resolve(url: URL(string: "zalla://private-tab")!), .newPrivateTab)
        XCTAssertEqual(QuickAction.resolve(url: URL(string: "zalla://search")!), .search)
    }

    func testHapticsStayOffWhenTheSwitchOrHardwareSaysNo() {
        XCTAssertTrue(ZallaHaptics.shouldPlay(enabled: true, hardwareSupportsHaptics: true))
        XCTAssertFalse(ZallaHaptics.shouldPlay(enabled: false, hardwareSupportsHaptics: true))
        XCTAssertFalse(ZallaHaptics.shouldPlay(enabled: true, hardwareSupportsHaptics: false))
        XCTAssertTrue(BrowsingPolish.hapticsDefault)
        XCTAssertEqual(SettingsRowID.browsingHaptics.page, .appearance)
    }

    func testReaderSettingsRoundTripAndClamp() {
        let defaults = UserDefaults(suiteName: "PremiumUpgradeTests.reader")!
        defaults.removePersistentDomain(forName: "PremiumUpgradeTests.reader")
        XCTAssertEqual(ReaderSettings.load(from: defaults), .default)
        var settings = ReaderSettings.default
        settings.font = .serif
        settings.textSize = 9
        settings.lineSpacing = 0.2
        settings.background = .sepia
        settings.save(to: defaults)
        let loaded = ReaderSettings.load(from: defaults)
        XCTAssertEqual(loaded.font, .serif)
        XCTAssertEqual(loaded.textSize, ReaderSettings.maxSize)
        XCTAssertEqual(loaded.lineSpacing, ReaderSettings.minSpacing)
        XCTAssertEqual(loaded.background, .sepia)
        let html = ReaderMode.buildHTML(
            title: "Hello",
            byline: "",
            site: "example.com",
            paragraphs: [["tag": "p", "text": "Body"]],
            dark: false,
            settings: loaded
        )
        XCTAssertTrue(html.contains("Georgia, serif"))
        XCTAssertTrue(html.contains("#F4ECD8"))
        XCTAssertFalse(html.contains("\u{2014}"))
    }

    func testForceDarkDefaultsOffAndHonorsPerSiteChoice() {
        let defaults = UserDefaults(suiteName: "PremiumUpgradeTests.dark")!
        defaults.removePersistentDomain(forName: "PremiumUpgradeTests.dark")
        let url = URL(string: "https://www.example.com/story")!
        XCTAssertFalse(ForceDarkMode.defaultEnabled)
        XCTAssertFalse(ForceDarkMode.isEnabled(for: url, in: defaults))
        ForceDarkMode.setGlobal(true, in: defaults)
        XCTAssertTrue(ForceDarkMode.isEnabled(for: url, in: defaults))
        ForceDarkMode.setSite(false, for: url, in: defaults)
        XCTAssertFalse(ForceDarkMode.isEnabled(for: url, in: defaults))
        ForceDarkMode.setSite(true, for: URL(string: "https://other.test")!, in: defaults)
        XCTAssertTrue(ForceDarkMode.isEnabled(for: URL(string: "https://other.test/a")!, in: defaults))
        let css = ForceDarkMode.stylesheet()
        XCTAssertTrue(css.contains("img, video"))
        XCTAssertTrue(css.contains("#111111"))
        XCTAssertTrue(ForceDarkMode.applyScript(enabled: true).contains(ForceDarkMode.styleID))
        XCTAssertEqual(SettingsRowID.forceDarkWebsites.page, .websites)
        XCTAssertFalse(SettingsRowID.forceDarkWebsites.title.contains("\u{2014}"))
    }

    func testTranslationHelpersStayOnDeviceAndParseText() {
        XCTAssertEqual(PageTranslation.parseCollected("[\"Hello\",\"Hello\",\"World\"]"), ["Hello", "World"])
        XCTAssertTrue(PageTranslation.collectScript.contains("SHOW_TEXT"))
        XCTAssertTrue(PageTranslation.revertScript.contains(PageTranslation.originalAttr))
        let script = PageTranslation.applyScript(pairs: [("Hello", "Bonjour")])
        XCTAssertTrue(script.contains("Bonjour"))
        XCTAssertFalse(script.contains("googleapis"))
        XCTAssertFalse(script.contains("translate.google"))
    }

    func testBurnFinishAddsSmokeAndLogoWithoutChangingWipeTimingKeys() {
        XCTAssertEqual(BurnEffectPlan.pendingKey, "burnPending")
        XCTAssertEqual(BurnEffectPlan.animationKey, "burnAnimation")
        XCTAssertGreaterThanOrEqual(BurnEffectPlan.fireDuration, 1.4)
        XCTAssertLessThanOrEqual(BurnEffectPlan.fireDuration, 2.0)
        XCTAssertEqual(BurnFire.smoke(at: 0.2), 0, accuracy: 0.0001)
        XCTAssertGreaterThan(BurnFire.smoke(at: 0.75), 0.2)
        XCTAssertEqual(BurnFire.logoOpacity(at: 0.5), 0, accuracy: 0.0001)
        XCTAssertEqual(BurnFire.logoOpacity(at: 1), 1, accuracy: 0.0001)
        XCTAssertGreaterThan(BurnFire.charCurl(at: 0.6), 0.5)
        XCTAssertGreaterThan(BurnFire.burnFront(at: 0.64), 1)
    }

    func testTabSwipeStillWorksForBottomBars() {
        XCTAssertEqual(TabSwipe.neighbor(in: ["a", "b"], current: "a", translation: -40), "b")
        XCTAssertEqual(SettingsRowID.pillSwipeTabs.title, "Swipe the Address Bar to Change Tabs")
    }
}
