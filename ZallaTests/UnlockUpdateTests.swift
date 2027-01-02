import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import Zalla

final class UnlockUpdateTests: XCTestCase {
    private func scratch(_ name: String) -> UserDefaults {
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    // MARK: Unlock sheet

    func testBenefitLinesStayShortAndNameTheNewFeatures() {
        let items = ZallaUnlockBenefits.unlockItems(manifest: nil)
        XCTAssertTrue(UnlockSheetLayout.pinsCallToAction)
        XCTAssertTrue(UnlockSheetLayout.showsThemePreview)
        XCTAssertLessThan(ZallaUnlockProduct.Copy.note.count, 80)
        let titles = items.map(\.title)
        XCTAssertTrue(titles.contains("Edit PDFs"))
        XCTAssertTrue(titles.contains("Search shortcuts"))
        XCTAssertTrue(titles.contains("Settings backup"))
        for item in items {
            XCTAssertLessThanOrEqual(item.detail.count, UnlockSheetLayout.maxBenefitDetailLength, item.title)
            XCTAssertFalse(item.detail.contains("\u{2014}"), item.title)
            XCTAssertFalse(item.title.contains("\u{2014}"))
        }
    }

    func testShareZallaUsesTheAppStorePage() {
        XCTAssertEqual(AboutLinks.appStore.absoluteString, "https://apps.apple.com/app/id6814680880")
        XCTAssertEqual(AboutLinks.appStore.scheme, "https")
        XCTAssertFalse(AboutLinks.showsStory)
    }

    func testChangelogStillLeadsWithOneOhFour() {
        XCTAssertEqual(Changelog.releases.map(\.version), ["1.0.7", "1.0.6", "1.0.5", "1.0.4", "1.0.3", "1.0.2", "1.0.1", "1.0"])
        let latest = Changelog.releases[0]
        XCTAssertEqual(latest.name, "Search Keyboard")
        XCTAssertFalse((latest.highlights + [latest.improvements, latest.fixes]).joined().contains("\u{2014}"))
    }

    // MARK: Reminder

    func testReminderStaysQuietUntilUnlockWasSkipped() {
        var record = UnlockReminder.Record()
        XCTAssertFalse(UnlockReminder.shouldShow(surface: .themePicker, record: record, unlocked: false))
        record.skippedOnboarding = true
        XCTAssertTrue(UnlockReminder.shouldShow(surface: .themePicker, record: record, unlocked: false))
        XCTAssertFalse(UnlockReminder.shouldShow(surface: .themePicker, record: record, unlocked: true))
        XCTAssertFalse(UnlockReminder.shouldShow(surface: .later, record: record, unlocked: false))
    }

    func testReminderCapsAtTwoAndDismissHidesIt() {
        var record = UnlockReminder.Record(skippedOnboarding: true)
        record = UnlockReminder.recordShow(record)
        XCTAssertEqual(record.shows, 1)
        XCTAssertFalse(UnlockReminder.shouldShow(surface: .themePicker, record: record, unlocked: false))
        record = UnlockReminder.recordSession(record)
        XCTAssertTrue(UnlockReminder.shouldShow(surface: .themePicker, record: record, unlocked: false))
        record = UnlockReminder.recordShow(record)
        XCTAssertEqual(record.shows, 2)
        record = UnlockReminder.recordSession(record)
        XCTAssertFalse(UnlockReminder.shouldShow(surface: .themePicker, record: record, unlocked: false))
        XCTAssertFalse(UnlockReminder.shouldShow(surface: .later, record: record, unlocked: false))

        var dismissed = UnlockReminder.Record(skippedOnboarding: true, dismissed: true)
        XCTAssertFalse(UnlockReminder.shouldShow(surface: .themePicker, record: dismissed, unlocked: false))
        dismissed.dismissed = false
        dismissed.sessionCount = 6
        XCTAssertTrue(UnlockReminder.shouldShow(surface: .later, record: dismissed, unlocked: false))
    }

    func testLaterReminderWaitsForSessionsOrAWeek() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        var record = UnlockReminder.Record(skippedOnboarding: true, sessionCount: 1, skippedAt: start)
        XCTAssertFalse(UnlockReminder.shouldShow(surface: .later, record: record, unlocked: false, now: start))
        let soon = start.addingTimeInterval(2 * 24 * 60 * 60)
        XCTAssertFalse(UnlockReminder.shouldShow(surface: .later, record: record, unlocked: false, now: soon))
        let week = start.addingTimeInterval(8 * 24 * 60 * 60)
        XCTAssertTrue(UnlockReminder.shouldShow(surface: .later, record: record, unlocked: false, now: week))
        record.sessionCount = UnlockReminder.sessionMinimum
        record.skippedAt = nil
        XCTAssertTrue(UnlockReminder.shouldShow(surface: .later, record: record, unlocked: false, now: start))
        record = UnlockReminder.recordShow(record)
        XCTAssertFalse(UnlockReminder.shouldShow(surface: .later, record: record, unlocked: false, now: start))
    }

    func testReminderCopyHasNoEmDash() {
        let lines = [UnlockReminder.Copy.title, UnlockReminder.Copy.detail, UnlockReminder.Copy.see, UnlockReminder.Copy.notNow]
        XCTAssertFalse(lines.contains { $0.contains("\u{2014}") || $0.localizedCaseInsensitiveContains("no account") })
    }

    func testZallaCopyDoesNotClaimNoAccount() {
        let safety = SafetyOverview.items(unlocked: false, defaults: scratch("UnlockUpdate.promise"))
            .first { $0.title == "Your data stays here" }?.detail ?? ""
        let lines = [
            SettingsCopy.libraryStaysHere, safety, SearchEnginePrivacy.Copy.zallaPromise,
            ZallaUnlockBenefits.Copy.title, ZallaUnlockBenefits.Copy.subtitle
        ] + ZallaUnlockBenefits.unlockItems(manifest: nil).flatMap { [$0.title, $0.detail] }
        for line in lines {
            XCTAssertFalse(line.localizedCaseInsensitiveContains("no account"), line)
            XCTAssertFalse(line.contains("\u{2014}"), line)
        }
        XCTAssertTrue(ZallaUnlockBenefits.unlockItems(manifest: nil).map(\.title).contains("Search shortcuts"))
        XCTAssertTrue(ZallaUnlockBenefits.unlockItems(manifest: nil).map(\.title).contains("Settings backup"))
    }

    // MARK: Search shortcuts

    func testBuiltInShortcutsResolveOnlyWhenProvided() {
        let wiki = SearchShortcuts.resolve("!w zalla", shortcuts: SearchShortcuts.builtIn)
        XCTAssertEqual(wiki?.host, "en.wikipedia.org")
        XCTAssertTrue(wiki?.absoluteString.contains("zalla") == true)
        let video = SearchShortcuts.resolve("!yt cats", shortcuts: SearchShortcuts.builtIn)
        XCTAssertEqual(video?.host, "www.youtube.com")
        XCTAssertTrue(video?.query?.contains("cats") == true)
        let shop = SearchShortcuts.resolve("!a kettle", shortcuts: SearchShortcuts.builtIn)
        XCTAssertEqual(shop?.host, "www.amazon.com")
        XCTAssertEqual(SearchShortcuts.resolve("!yt", shortcuts: SearchShortcuts.builtIn)?.host, "www.youtube.com")
        XCTAssertNil(SearchShortcuts.resolve("!nope cats", shortcuts: SearchShortcuts.builtIn))
        XCTAssertNil(SearchShortcuts.resolve("example.com", shortcuts: SearchShortcuts.builtIn))
    }

    func testShortcutsDoNotReplaceNormalAddressesOrSearch() {
        let plain = AddressResolver.resolve("!w cats", engine: .brave)
        XCTAssertNotEqual(plain?.host, "en.wikipedia.org")
        XCTAssertEqual(AddressResolver.resolve("example.com", engine: .brave, shortcuts: SearchShortcuts.builtIn)?.host, "example.com")
        let search = AddressResolver.resolve("cats and dogs", engine: .brave, shortcuts: SearchShortcuts.builtIn)
        XCTAssertEqual(search?.host, "search.brave.com")
        let direct = AddressResolver.resolve("!w cats", engine: .brave, shortcuts: SearchShortcuts.active(unlocked: true, custom: []))
        XCTAssertEqual(direct?.host, "en.wikipedia.org")
        XCTAssertTrue(SearchShortcuts.active(unlocked: false).isEmpty)
    }

    func testCustomShortcutValidation() {
        XCTAssertNil(SearchShortcuts.validate(bang: "maps", name: "Maps", template: "https://example.com/search?q=%s"))
        XCTAssertEqual(SearchShortcuts.validate(bang: "w", name: "Wiki", template: "https://example.com/?q=%s"), .reservedCode)
        XCTAssertEqual(SearchShortcuts.validate(bang: "bad code", name: "X", template: "https://example.com"), .badCode)
        XCTAssertEqual(SearchShortcuts.validate(bang: "maps", name: "Maps", template: "javascript:alert(1)"), .badAddress)
        XCTAssertEqual(SearchShortcuts.validate(bang: "maps", name: "", template: "https://example.com"), .emptyName)
        let custom = SearchShortcuts.normalized(bang: "Maps", name: "Maps", template: "https://example.com/find?q=%s")
        XCTAssertEqual(custom.bang, "maps")
        let opened = SearchShortcuts.resolve("!maps trail", shortcuts: SearchShortcuts.builtIn + [custom])
        XCTAssertEqual(opened?.host, "example.com")
        XCTAssertTrue(opened?.absoluteString.contains("trail") == true)
        let home = SearchShortcuts.resolve("!maps", shortcuts: [custom])
        XCTAssertEqual(home?.host, "example.com")
        XCTAssertNil(home?.query)
    }

    // MARK: Backup

    func testSettingsBackupRoundTrip() throws {
        let defaults = scratch("UnlockUpdate.backup")
        defaults.set(ZallaThemeID.ocean.rawValue, forKey: "themeID")
        defaults.set("E33B4F", forKey: "customAccentHex")
        defaults.set(false, forKey: "useCustomAccent")
        var blocking = ContentBlockingSettings()
        XCTAssertTrue(blocking.addAllowedHost(fromUserInput: "ads.example.com"))
        XCTAssertTrue(blocking.addCustomBlock(fromUserInput: "track.example.com"))
        XCTAssertTrue(blocking.addHiddenElement(selector: "#banner", host: "news.example.com"))
        blocking.save(to: defaults)
        let shortcut = SearchShortcuts.normalized(bang: "maps", name: "Maps", template: "https://example.com/search?q=%s")
        SearchShortcuts.save([shortcut], to: defaults)
        var layout = ToolbarLayout.default
        layout = ToolbarLayout.decode(layout.encoded())
        defaults.set(layout.encoded(), forKey: ToolbarLayout.storageKey)

        let data = try SettingsBackup.exportData(from: defaults)
        defaults.set(ZallaThemeID.zallaRed.rawValue, forKey: "themeID")
        SearchShortcuts.save([], to: defaults)
        var cleared = ContentBlockingSettings()
        cleared.save(to: defaults)

        let imported = SettingsBackup.importData(data, to: defaults)
        guard case .success = imported else { return XCTFail("import failed") }
        XCTAssertEqual(defaults.string(forKey: "themeID"), ZallaThemeID.ocean.rawValue)
        XCTAssertEqual(SearchShortcuts.load(from: defaults).map(\.bang), ["maps"])
        let restored = ContentBlockingSettings.load(from: defaults)
        XCTAssertEqual(restored.allowedHosts, ["ads.example.com"])
        XCTAssertEqual(restored.customBlockedHosts, ["track.example.com"])
        XCTAssertEqual(restored.hiddenElements.map(\.selector), ["#banner"])
        XCTAssertEqual(ToolbarLayout.decode(defaults.data(forKey: ToolbarLayout.storageKey) ?? Data()), layout)
    }

    func testSettingsBackupRejectsBadFilesWithoutApplyingThem() throws {
        let defaults = scratch("UnlockUpdate.backup.bad")
        defaults.set(ZallaThemeID.forest.rawValue, forKey: "themeID")
        let good = try SettingsBackup.exportData(from: defaults)
        var document = try JSONDecoder().decode(SettingsBackup.Document.self, from: good)
        document.allowedHosts = ["not a host"]
        let bad = try JSONEncoder().encode(document)
        XCTAssertEqual(SettingsBackup.importData(bad, to: defaults), .failure(.invalidHost))
        XCTAssertEqual(defaults.string(forKey: "themeID"), ZallaThemeID.forest.rawValue)

        document.allowedHosts = []
        document.format = 99
        let newer = try JSONEncoder().encode(document)
        XCTAssertEqual(SettingsBackup.importData(newer, to: defaults), .failure(.wrongFormat))
        XCTAssertEqual(SettingsBackup.importData(Data("nope".utf8), to: defaults), .failure(.unreadable))
        XCTAssertEqual(SettingsBackup.importData(Data(count: SettingsBackup.maxBytes + 1), to: defaults), .failure(.tooLarge))
        document.format = SettingsBackup.format
        document.shortcuts = [SearchShortcut(bang: "w", name: "Taken", template: "https://example.com/?q=%s", home: nil)]
        let reserved = try JSONEncoder().encode(document)
        XCTAssertEqual(SettingsBackup.validate(reserved), .failure(.invalidShortcut))
    }

    // MARK: Per-site privacy

    func testSitePrivacyUsesRealCountsAndOneTapBlocking() {
        let defaults = scratch("UnlockUpdate.site")
        PrivacyReport.record(.linkCleaned, host: "News.Example.com", in: defaults)
        PrivacyReport.record(.httpsUpgrade, host: "news.example.com", in: defaults)
        var settings = ContentBlockingSettings()
        let snapshot = SitePrivacy.snapshot(
            host: "news.example.com",
            blockingOn: true,
            httpsException: false,
            counts: PrivacyReport.counts(forHost: "www.news.example.com", in: defaults)
        )
        XCTAssertEqual(snapshot.linksCleaned, 1)
        XCTAssertEqual(snapshot.httpsUpgrades, 1)
        XCTAssertEqual(snapshot.bannersClosed, 0)
        XCTAssertTrue(snapshot.blockingOn)
        let off = SitePrivacy.settingsAfterBlocking(false, host: "news.example.com", settings: settings)
        XCTAssertTrue(off.isAllowed(host: "news.example.com"))
        let on = SitePrivacy.settingsAfterBlocking(true, host: "news.example.com", settings: off)
        XCTAssertFalse(on.isAllowed(host: "news.example.com"))
        var exceptions = HTTPSOnlyExceptions()
        exceptions.allow("News.Example.com")
        XCTAssertTrue(exceptions.contains("news.example.com"))
        exceptions.remove("news.example.com")
        XCTAssertFalse(exceptions.contains("news.example.com"))
        XCTAssertFalse(SitePrivacy.Copy.empty.contains("\u{2014}"))
    }

    // MARK: Themes

    func testNewPacksAreUnlockOnlyAndLeaveTheOldOnesAlone() {
        let original = ["space", "jungle", "volcano", "deepocean", "arcade", "neoncity", "arctic", "cherryblossom"]
        XCTAssertEqual(Array(ThemePacks.all.prefix(8).map(\.id)), original)
        for id in [ZallaThemeID.sahara, .lantern, .monsoon] {
            XCTAssertTrue(id.requiresUnlock, id.rawValue)
            XCTAssertTrue(id.suggestedAppIcon.requiresUnlock)
            XCTAssertEqual(id.suggestedAppIcon.alternateIconName, "AppIcon\(id.suggestedAppIcon.rawValue)")
            guard case .fullPack(let pack) = QuickTheme.action(for: id, unlocked: true, fullLook: true) else {
                return XCTFail(id.rawValue)
            }
            XCTAssertEqual(pack.themeID, id)
            XCTAssertNotNil(NewTabCatalog.preset(id: pack.backgroundPresetID))
            XCTAssertEqual(ThemePacks.activeTransition(
                themeID: id.rawValue, useCustomAccent: false, unlocked: true, enabled: true, reduceMotion: true, speed: .normal
            )?.style, .fade)
            XCTAssertEqual(ThemePacks.activeTransition(
                themeID: id.rawValue, useCustomAccent: false, unlocked: false, enabled: true, reduceMotion: false, speed: .normal
            ), nil)
            let dots = PackMotion.dots(style: PackMotion.style(for: pack.transition)!, progress: 0.4, reduceMotion: false)
            XCTAssertEqual(dots.count, PackMotion.particleCount)
            XCTAssertLessThanOrEqual(PackMotion.particleCount, 8)
            XCTAssertTrue(dots.allSatisfy { (0...1).contains($0.x) && $0.alpha > 0 && $0.alpha <= 1 })
            XCTAssertTrue(PackMotion.dots(style: .heat, progress: 0.4, reduceMotion: true).isEmpty)
            XCTAssertFalse(pack.tagline.contains("\u{2014}"))
        }
        XCTAssertFalse(ZallaThemeID.winterHolidays.requiresUnlock)
        XCTAssertEqual(ZallaTheme.theme(for: .winterHolidays).id, .winterHolidays)
        XCTAssertEqual(ZallaTheme.theme(for: .sahara).id, .sahara)
    }

    // MARK: Image export

    func testImageExportCapsTheLongSideAndLeavesSmallImagesAlone() throws {
        let small = try png(width: 80, height: 40)
        let smallSize = try ImageExporter.pixelSize(of: small)
        XCTAssertEqual(smallSize.width, 80)
        XCTAssertEqual(smallSize.height, 40)
        let converted = try ImageExporter.convert(data: small, to: .png)
        XCTAssertFalse(converted.isEmpty)
        let large = try png(width: 5000, height: 100)
        let capped = try ImageExporter.pixelSize(of: large)
        XCTAssertLessThanOrEqual(max(capped.width, capped.height), ImageExporter.maxPixelLength)
        XCTAssertLessThan(max(capped.width, capped.height), 5000)
    }

    func testImageExportConvertCanRunOffTheMainThread() async throws {
        let data = try png(width: 32, height: 32)
        let onMain: Bool = try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    _ = try ImageExporter.convert(data: data, to: .png)
                    continuation.resume(returning: Thread.isMainThread)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
        XCTAssertFalse(onMain)
        let count = try await ImageExporter.convertOffMain(data: data, to: .png).count
        XCTAssertGreaterThan(count, 0)
    }

    private func png(width: Int, height: Int) throws -> Data {
        let space = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let image = context.makeImage() else {
            throw ExportFailure()
        }
        context.setFillColor(CGColor(red: 0.8, green: 0.2, blue: 0.25, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let drawn = context.makeImage() ?? image
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw ExportFailure()
        }
        CGImageDestinationAddImage(destination, drawn, nil)
        guard CGImageDestinationFinalize(destination) else { throw ExportFailure() }
        return data as Data
    }

    private struct ExportFailure: Error {}
}
