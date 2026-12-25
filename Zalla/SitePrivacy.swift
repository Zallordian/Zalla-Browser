import Foundation

/// What Zalla has actually counted on one site, plus the one-tap exceptions for that site.
/// Counts are only events Zalla performed. Tracker blocks are matched on this iPhone against the active lists.
struct SitePrivacySnapshot: Equatable {
    var host: String
    var blockingOn: Bool
    var httpsException: Bool
    var linksCleaned: Int
    var httpsUpgrades: Int
    var bannersClosed: Int

    var hasCounts: Bool { linksCleaned + httpsUpgrades + bannersClosed > 0 }
}

enum SitePrivacy {
    static func snapshot(host: String, blockingOn: Bool, httpsException: Bool, counts: PrivacyReport.Counts) -> SitePrivacySnapshot {
        SitePrivacySnapshot(
            host: host,
            blockingOn: blockingOn,
            httpsException: httpsException,
            linksCleaned: counts.linkCleaned,
            httpsUpgrades: counts.httpsUpgrade,
            bannersClosed: counts.cookieBannerDismissed
        )
    }

    static func snapshot(url: URL?, settings: ContentBlockingSettings, httpsException: Bool, defaults: UserDefaults = .standard) -> SitePrivacySnapshot? {
        guard let host = ContentBlockingSettings.hostKey(for: url) else { return nil }
        return snapshot(
            host: host,
            blockingOn: settings.isEnabled && !settings.isAllowed(host: host),
            httpsException: httpsException,
            counts: PrivacyReport.counts(forHost: host, in: defaults)
        )
    }

    /// The allow list after one tap on Blocking for this site.
    static func settingsAfterBlocking(_ on: Bool, host: String, settings: ContentBlockingSettings) -> ContentBlockingSettings {
        var copy = settings
        copy.setBlocking(on, forHost: host)
        return copy
    }

    enum Copy {
        static let title = "This site"
        static let empty = "Nothing counted on this site yet. Zalla adds a number when it cleans a link, upgrades a connection, or closes a cookie banner."
        static let blocking = "Blocking on this site"
        static let blockingHint = "Turns tracker and ad blocking off or on for this site only"
        static let http = "Allow HTTP on this site"
        static let httpHint = "Opens this site over http for this visit when the secure version will not load"
        static let links = "Links cleaned"
        static let upgrades = "Secure upgrades"
        static let banners = "Cookie banners closed"
    }
}
