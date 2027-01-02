import Foundation

/// One release in the About page's "What's new". Bundled with the app so it works offline.
struct ChangelogEntry: Identifiable, Equatable {
    var id: String { version }
    let version: String
    let name: String
    let highlights: [String]
    let improvements: String
    let fixes: String
}

enum Changelog {
    /// Newest first. Add future releases (1.1, 1.2, and so on) at the top of `releases`.
    /// The TestFlight build history lives in docs/CHANGELOG_HISTORY.md.
    static let releases: [ChangelogEntry] = [
        ChangelogEntry(
            version: "1.0.7",
            name: "Search Keyboard",
            highlights: [
                "Tapping Home search or the address bar opens the keyboard on iPhone",
                "The keyboard stays up while you edit, paste, or clear the address"
            ],
            improvements: "Search focus follows the same tap that worked in 1.0.4.",
            fixes: "1.0.6 could leave the keyboard closed after a tap on a real iPhone. Tapping the site name on the address pill starts editing, including while the page is loading."
        ),
        ChangelogEntry(
            version: "1.0.6",
            name: "Search Keyboard",
            highlights: [
                "Tapping the address bar or Home search opens the keyboard again",
                "The keyboard stays up while you edit, paste, or clear the address"
            ],
            improvements: "The bottom bar still moves with the keyboard in one motion.",
            fixes: "Opening search no longer freezes Zalla."
        ),
        ChangelogEntry(
            version: "1.0.5",
            name: "Print and Save",
            highlights: [
                "Print a page from the Menu or the share choices",
                "Save as PDF keeps the whole page, not only the part on screen",
                "Save as Web Page lets you keep a Web Archive or an HTML file",
                "Block WebRTC IP leaks stops sites from seeing your IP through WebRTC"
            ],
            improvements: "Saved pages use the page title as the file name. A normal tab also keeps a copy in Downloads. A private tab only shares the file you choose to save.",
            fixes: "Pages can be printed and saved from Zalla. Editing the address keeps the keyboard up after backspace or paste."
        ),
        ChangelogEntry(
            version: "1.0.4",
            name: "Clearer Blocking",
            highlights: [
                "Ad and tracker blocking covers more ads and trackers, including the hosts checked by the public blocker tests, cosmetic ad boxes, and common ad scripts",
                "The status bar stays transparent, and the page shows through behind the clock",
                "Zalla can remind you to make it your default browser, and Settings always has a Set as Default Browser row",
                "Tapping the address bar selects the whole URL, so typing replaces it"
            ],
            improvements: "Blocking rules for the public test hosts load with the free lists, and the tracker counter counts those hosts too. The reminder to set a default browser waits after you dismiss it and stops after a few dismissals. The page scrolls under the floating bottom bar, and only the buttons keep their glass.",
            fixes: "Pages no longer sit under a colored strip behind the clock. The status bar no longer changes color as you scroll. A solid band no longer sits behind the floating bottom bar."
        ),
        ChangelogEntry(
            version: "1.0.3",
            name: "Faster and Clearer",
            highlights: [
                "Home and New Tab show a lifetime count of ads and trackers blocked. The total grows over time and opens the privacy report",
                "The ads and trackers counter now matches the active block lists, including common ad networks",
                "Startup is quicker, and search pages stay smoother while Zalla hides the Brave Search usage notice"
            ],
            improvements: "Site icons load a few at a time, with shortcuts first, and Zalla remembers sites that only offer a small icon so the next launch does not fetch them again. Tracker matching and bookmark saves stay off the main thread, so typing and scrolling stay responsive.",
            fixes: "The tracker counter no longer misses bundled ad and tracker hosts. Brave Search pages no longer scan every element on each change. Restored background tabs wait to open a web view until you switch to them."
        ),
        ChangelogEntry(
            version: "1.0.2",
            name: "Clear Search",
            highlights: [
                "Bottom banners on search pages and other sites stay above the floating toolbar, so you can read them and tap them",
                "Brave Search hides its usage metrics notice by default. Turn Show Brave Search usage notice on in Settings, Search, if you want it back",
                "After you have used Zalla for a while, it may ask for an App Store rating. The question stays on your iPhone",
                "The new tab shows the same search bar as every other page, with the current search engine logo in the middle box",
                "New tab widgets for Tools and optional Weather, plus a simple way to choose and reorder them",
                "A Clock widget with digital or analog style, 12 or 24 hour time, seconds, the date, and an optional second city",
                "Weather shows gentle condition effects, the next few hours, and today's high and low. Settings can use your area or a city you pick, and Fahrenheit, Celsius, or Auto",
                "Tap a home widget to edit it. Tools can be added and reordered, and a Bookmarks widget can sit on the new tab",
                "Privacy at a glance now counts trackers blocked on this iPhone",
                "Translate a page on this iPhone, turn on dark mode for websites, and restyle Reader with your own font, size, and colors",
                "Ask Siri or Shortcuts for a private tab, Search, or Burn It All. Burn It All still asks first",
                "Burn It All burns the page away with a jagged fire edge, then a quiet finish with the Zalla mark"
            ],
            improvements: "The clock and battery keep the right contrast after you scroll a page whose top color changes, including Bing. Settings groups Library, Tools, and the other pages so each item is easier to find. Haptics now cover Burn It All, closing tabs, and reorder, with a switch in Settings, Appearance. New tab widgets share one card look that follows the installed theme, and Weather keeps the city, date, and Apple Weather credit on that card.",
            fixes: "A bottom notice is no longer trapped behind the address bar. Scrolling Bing no longer leaves the status bar hard to read. The last Unlock row stays clear of the Unlock button. Home widgets keep their headers and tools on screen, the pencil opens the widget list, and Weather shows the city it is reporting. Shortcuts, bookmarks, and recently visited pages can show the site's own icon."
        ),
        ChangelogEntry(
            version: "1.0.1",
            name: "Closer to Hand",
            highlights: [
                "Settings is at the top of the Menu, with the word next to the gear, in Safari Style, Classic, Compact, and Quick Action",
                "Winter Holidays has a new icon with a Santa hat, and the new tab shows snow and Christmas lights",
                "Search suggestions appear above the field as you type"
            ],
            improvements: "The address bar can answer simple math and convert units on your iPhone. You can search the tabs you have open, and swipe a tab card to close it. Pull to refresh on Winter Holidays plays a short burst of snow and lights. Reduce Motion keeps that scene still.",
            fixes: "A site's header stays below the clock and the top bar, so you can tap it. The area behind the clock and the bottom bar follows the page color, including in Dark mode. Private downloads are deleted when the last private tab closes. The new tab keeps a single search field, and the keyboard stays up after the first letter."
        ),
        ChangelogEntry(
            version: "1.0",
            name: "Private by Default",
            highlights: [
                "Tracker and ad blocking that is on from the start, free, with a switch for every site",
                "Burn It All: one tap erases your tabs, history, cookies, and site data, then opens a fresh tab",
                "Privacy Shield cleans tracking tags from links, trims referrers, and can add fingerprinting protection or use a proxy you set up. It is not a VPN",
                "Make it yours with themes, accent colors, app icons, toolbar layouts, and a home page you arrange",
                "Private tabs that keep nothing after you close them"
            ],
            improvements: "Reader mode, widgets, Listen to page, HTTPS-Only Mode, cookie banner closing that never presses accept, and a privacy report that stays on your iPhone. Zalla Unlock adds extra blocking, theme packs, Face ID for private tabs, tab groups, and more, for a one-time purchase.",
            fixes: "Thanks to everyone who tested Zalla on TestFlight. Your notes shaped this release."
        )
    ]

    /// Earlier builds. Empty for the public release; see docs/CHANGELOG_HISTORY.md.
    static let beta: [ChangelogEntry] = []
}

/// Contact and legal links shown on the About page.
enum AboutLinks {
    static let privacy = URL(string: "https://zalla.gg/privacy")!
    static let support = URL(string: "https://zalla.gg/support")!
    static let feedbackEmail = "ZallaBrowser@pm.me"
    /// The App Store page. Shared from Settings. No request is made until the person taps Share.
    static let appStore = URL(string: "https://apps.apple.com/app/id6814680880")!
    static var feedbackURL: URL { URL(string: "mailto:\(feedbackEmail)?subject=Zalla%20feedback")! }
    /// Flip to true once the real story copy replaces the placeholder below.
    static let showsStory = false
    static let storyPlaceholder = "The story behind Zalla is coming soon."
}

/// One feature on the Safety at a glance list.
struct SafetyItem: Identifiable, Equatable {
    var id: String { title }
    let title: String
    let detail: String
    /// Live status shown at the right, such as "On" or "Off".
    let status: String
    let isOn: Bool
}

enum SafetyOverview {
    /// Builds the list from the current settings. Pure so it can be tested with a scratch UserDefaults.
    static func items(unlocked: Bool, defaults: UserDefaults = .standard) -> [SafetyItem] {
        let blocking = blockingIsOn(defaults)
        let httpsOnly = HTTPSOnly.enabled(in: defaults)
        let proxy = ProxySettings.stored(in: defaults)
        let faceID = PrivateTabLock.isRequired(unlocked: unlocked, defaults: defaults)
        let schedule = unlocked ? AutoClear.schedule(defaults) : .off
        let city = LocationSettings.city(defaults)
        let websiteLocation = WebsiteLocation.mode(defaults)
        return [
            SafetyItem(
                title: "Ad and tracker blocking",
                detail: "Stops trackers and common ads on this device. Extra lists come with Zalla Unlock.",
                status: blocking ? "On" : "Off", isOn: blocking
            ),
            SafetyItem(
                title: "HTTPS-Only Mode",
                detail: "Opens sites over secure connections and asks before loading one that does not support them.",
                status: httpsOnly ? "On" : "Off", isOn: httpsOnly
            ),
            SafetyItem(
                title: "Burn It All",
                detail: BurnCopy.safetyDetail,
                status: "Ready", isOn: true
            ),
            SafetyItem(
                title: "Cookie banners",
                detail: "Picks reject or necessary only on consent banners it recognizes. It never presses accept.",
                status: CookieBannerDismiss.enabled(in: defaults) ? "On" : "Off", isOn: CookieBannerDismiss.enabled(in: defaults)
            ),
            SafetyItem(
                title: "Clean tracking from links",
                detail: "Removes tags such as utm_source and fbclid from page addresses.",
                status: PrivacyShield.stripLinks(defaults) ? "On" : "Off", isOn: PrivacyShield.stripLinks(defaults)
            ),
            SafetyItem(
                title: "Trim referrer",
                detail: "Tells the next site only where you came from, not the exact page.",
                status: PrivacyShield.trimReferrer(defaults) ? "On" : "Off", isOn: PrivacyShield.trimReferrer(defaults)
            ),
            SafetyItem(
                title: "Fingerprinting protection",
                detail: "Makes your device a little harder to tell apart. It does not make you anonymous.",
                status: PrivacyShield.fingerprintProtection(defaults) ? "On" : "Off", isOn: PrivacyShield.fingerprintProtection(defaults)
            ),
            SafetyItem(
                title: "Block WebRTC IP leaks",
                detail: "Stops sites from seeing your IP through WebRTC. Video calls still work on most sites.",
                status: PrivacyShield.blockWebRTCLeaks(defaults) ? "On" : "Off", isOn: PrivacyShield.blockWebRTCLeaks(defaults)
            ),
            SafetyItem(
                title: "Encrypted DNS",
                detail: "Encrypts name lookups for Zalla's own requests, such as image export and the speed test. Web pages use your iPhone's DNS settings.",
                status: PrivacyShield.encryptedDNS(defaults) ? "On" : "Off", isOn: PrivacyShield.encryptedDNS(defaults)
            ),
            SafetyItem(
                title: "Your own proxy",
                detail: "Sends page traffic through a proxy you set up. The proxy can see the sites you visit.",
                status: proxy == nil ? "Off" : "On", isOn: proxy != nil
            ),
            SafetyItem(
                title: "Private tabs",
                detail: "Keep no history, cookies, or site data after the tab closes. They are never saved for the next launch.",
                status: "Always available", isOn: true
            ),
            SafetyItem(
                title: "Face ID for private tabs",
                detail: "Asks for Face ID or your passcode before private tabs open. Part of Zalla Unlock.",
                status: faceID ? "On" : (unlocked ? "Off" : "Locked"), isOn: faceID
            ),
            SafetyItem(
                title: "Auto-clear",
                detail: "Clears history and website data on a schedule you pick. Part of Zalla Unlock.",
                status: unlocked ? (schedule == .off ? "Off" : schedule.rawValue) : "Locked", isOn: schedule != .off
            ),
            SafetyItem(
                title: "Location",
                detail: "Typing a city never uses GPS. You can use it for local searches, and choose which sites see an approximate spot.",
                status: city.isEmpty ? "Not set" : "City set", isOn: !city.isEmpty
            ),
            SafetyItem(
                title: "Website location",
                detail: "Sites can ask where you are, and nothing is shared unless you say yes. Your location goes only to the site you allow, never to Zalla. Private tabs ask every time.",
                status: websiteLocation.title, isOn: true
            ),
            SafetyItem(
                title: "Your data stays here",
                detail: "Bookmarks, history, and settings are saved on this device. No analytics and no advertising SDKs.",
                status: "On this device", isOn: true
            )
        ]
    }

    private static func blockingIsOn(_ defaults: UserDefaults) -> Bool {
        guard let data = defaults.data(forKey: ContentBlockingSettings.storageKey),
              let settings = try? JSONDecoder().decode(ContentBlockingSettings.self, from: data) else { return true }
        return settings.isEnabled
    }
}
