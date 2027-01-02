#if DEBUG
import Foundation
import WebKit

/// Flags the simulator QA run passes on launch. The whole type is compiled out of Release,
/// so none of this is in an App Store or TestFlight build.
enum DebugLaunch {
    static let skipOnboarding = "-zallaSkipOnboarding"
    static let showOnboarding = "-zallaShowOnboarding"
    static let skipRestore = "-zallaSkipRestore"
    static let resetDefaults = "-zallaResetDefaults"
    static let debugUnlock = "-zallaDebugUnlock"
    static let showAllThemes = "-zallaShowAllThemes"
    static let openURLFlag = "-zallaOpenURL"
    static let openPrivateURLFlag = "-zallaOpenPrivateURL"
    static let openBundledPageFlag = "-zallaOpenBundledPage"
    static let appearanceFlag = "-zallaAppearance"
    static let forcePrivateLockFlag = "-zallaForcePrivateLock"
    static let clearWebsiteDataFlag = "-zallaClearWebsiteData"
    static let weatherPreviewFlag = "-zallaWeatherPreview"
    static let clockStyleFlag = "-zallaClockStyle"
    static let homePageFlag = "-zallaHomePage"
    static let themeFlag = "-zallaTheme"

    /// Skip restoring the last session, so a test opens the address it asked for.
    private(set) static var skipsSessionRestore = false
    /// Treat Zalla Unlock as on, without a StoreKit purchase.
    private(set) static var forcesUnlock = false
    /// Show every seasonal theme, including ones that are out of season today.
    private(set) static var showsAllThemes = false
    /// Keep the private lock on screen, and do not ask Face ID to dismiss it.
    private(set) static var forcesPrivateLock = false
    /// Preview runs pass a -zalla flag. The rating prompt stays quiet so it cannot cover a screenshot.
    private(set) static var suppressesReview = false
    /// Preview runs show the shelf price on the Unlock sheet when the App Store has not answered.
    private(set) static var showsSamplePrice = false
    /// Canned weather for screenshots: sunny, snow, clearNight, or rain.
    private(set) static var weatherPreview: String?
    /// Clock style for screenshots: digital or analog.
    private(set) static var clockStylePreview: String?
    /// Home slider page to open: clock, weather, tools.
    private(set) static var homePagePreview: String?
    /// Installed theme for screenshots, such as space or deepOcean.
    private(set) static var themePreview: String?

    private static var pendingURL: URL?
    private static var pendingBundledPage: String?
    private static var pendingPrivate = false
    private static var clearsWebsiteData = false
    private static var didApply = false

    /// Call before any screen reads settings. Safe to call again; later calls do nothing.
    static func apply() {
        guard !didApply else { return }
        didApply = true
        let args = ProcessInfo.processInfo.arguments
        let defaults = UserDefaults.standard
        if args.contains(resetDefaults) {
            if let id = Bundle.main.bundleIdentifier {
                defaults.removePersistentDomain(forName: id)
            }
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Zalla", isDirectory: true)
            try? FileManager.default.removeItem(at: support)
        }
        if args.contains(showOnboarding) {
            defaults.set(false, forKey: "hasCompletedOnboarding")
        } else if args.contains(skipOnboarding) {
            defaults.set(true, forKey: "hasCompletedOnboarding")
        }
        skipsSessionRestore = args.contains(skipRestore)
        forcesUnlock = args.contains(debugUnlock)
        showsAllThemes = args.contains(showAllThemes)
        forcesPrivateLock = args.contains(forcePrivateLockFlag)
        clearsWebsiteData = args.contains(clearWebsiteDataFlag)
        suppressesReview = args.contains { $0.hasPrefix("-zalla") }
        showsSamplePrice = suppressesReview
        if forcesPrivateLock {
            forcesUnlock = true
            defaults.set(true, forKey: "zallaUnlockEntitled")
            defaults.set(true, forKey: PrivateTabLock.storageKey)
        }
        if forcesUnlock {
            defaults.set(true, forKey: "zallaUnlockEntitled")
        }
        if let style = value(after: appearanceFlag, in: args),
           style == "Dark" || style == "Light" || style == "System" {
            defaults.set(style, forKey: "appearance")
        }
        if let raw = value(after: openPrivateURLFlag, in: args), let url = URL(string: raw) {
            pendingURL = url
            pendingPrivate = true
        } else if let raw = value(after: openURLFlag, in: args), let url = URL(string: raw) {
            pendingURL = url
            pendingPrivate = false
        }
        pendingBundledPage = value(after: openBundledPageFlag, in: args)
        weatherPreview = value(after: weatherPreviewFlag, in: args)
        clockStylePreview = value(after: clockStyleFlag, in: args)
        homePagePreview = value(after: homePageFlag, in: args)
        themePreview = value(after: themeFlag, in: args)
        if let raw = themePreview, let id = ZallaThemeID(rawValue: raw) {
            defaults.set(id.rawValue, forKey: "themeID")
            defaults.set(false, forKey: "useCustomAccent")
            if id.requiresUnlock {
                defaults.set(true, forKey: "zallaUnlockEntitled")
                forcesUnlock = true
            }
        }
        if weatherPreview != nil {
            HomeWeather.setEnabled(true, in: defaults)
        }
        if let style = clockStylePreview, let parsed = HomeClock.Style(rawValue: style) {
            var clock = HomeClock.load(from: defaults)
            clock.style = parsed
            clock.showDate = true
            HomeClock.save(clock, in: defaults)
            HomeClock.setEnabled(true, in: defaults)
        }
    }

    /// Opens the address the test asked for, once the browser exists.
    /// A shown-notice check can clear website data first, so Brave will offer the toast again.
    @MainActor
    static func consumeOpenURL(in browser: BrowserStore) async {
        if clearsWebsiteData {
            clearsWebsiteData = false
            await WKWebsiteDataStore.default().removeData(
                ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                modifiedSince: .distantPast
            )
        }
        if let page = pendingBundledPage {
            pendingBundledPage = nil
            browser.openDebugBundledPage(page)
            return
        }
        guard let url = pendingURL else { return }
        pendingURL = nil
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == "about" || scheme == "data" {
            browser.openDebugDocument(url, isPrivate: pendingPrivate)
            return
        }
        if pendingPrivate {
            browser.addTab(isPrivate: true, url: url)
        } else {
            browser.openIncoming(url)
        }
    }

    private static func value(after flag: String, in args: [String]) -> String? {
        guard let index = args.firstIndex(of: flag), index + 1 < args.count else { return nil }
        let next = args[index + 1]
        return next.hasPrefix("-") ? nil : next
    }
}
#endif
