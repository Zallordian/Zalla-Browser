import SwiftUI
import Translation
import UIKit
import WebKit

struct SavedPage: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var url: URL
    var visitedAt = Date()
}

private struct Library: Codable {
    var bookmarks: [SavedPage] = []
    var history: [SavedPage] = []
}

@MainActor
final class BrowserStore: ObservableObject {
    @Published var tabs: [BrowserTab] = [] {
        didSet { scheduleSessionSave() }
    }
    @Published var selectedID: UUID? {
        didSet {
            if let old = oldValue, old != selectedID {
                tabs.first { $0.id == old }?.lastActiveAt = Date()
                // Build 44: the tab's last picture covers the page until it draws, so switching never flashes blank.
                selected?.showSwitchSnapshot()
            }
            selected?.lastActiveAt = Date()
            if !holdingRestoreForBlocker { selected?.restoreIfNeeded() }
            selected?.reloadIfTerminated()
            if speaker.isActive, speaker.tabID != selectedID { speaker.stop() }
            scheduleSessionSave()
        }
    }
    /// Build 44: where the next tab's page starts after a pill swipe, read once by the new tab's view.
    var pendingSwipeEntryOffset: CGFloat?
    /// Tab groups (Zalla Unlock). Membership is stored on each tab and saved with the session.
    @Published private(set) var groups: [TabGroup] = TabGroupStore.load()
    /// True while private tabs are hidden behind Face ID. Starts locked when the lock is on.
    @Published private(set) var privateLocked = false
    /// Set after a locked private tab's media reports that it actually paused. Debug previews read this.
    @Published var mediaPausedProof = false
    /// Reads the current page aloud (Zalla Unlock).
    let speaker = PageSpeaker()
    private var autoClearRanThisLaunch = false
    private var sleepTimer: Timer?
    private var memoryObserver: NSObjectProtocol?
    @Published private(set) var bookmarks: [SavedPage] = []
    @Published private(set) var history: [SavedPage] = []
    @Published private(set) var downloads: [DownloadRecord] = []
    @Published var storageError: String?
    @Published var clearingData = false
    /// True from the moment Burn It All is confirmed until it has wiped everything and opened a fresh tab.
    @Published private(set) var isBurning = false
    /// Which effect the Burn It All overlay plays. Set together with `isBurning`.
    @Published private(set) var burnPlan: BurnEffectPlan?
    @Published var imageExport: ImageExportRequest?
    /// An action that arrived from the app icon menu or a widget link, waiting for the screen to carry it out.
    @Published var pendingQuickAction: QuickAction?
    /// When the Search action asked for the address bar. Whichever bar style is showing takes it and clears this.
    @Published var addressFocusRequestedAt: Date?
    /// Bumped to ask for the Burn It All confirmation. Burn never starts without that confirmation.
    @Published var burnConfirmRequest = 0
    private let fileURL: URL
    private var activeDownloadDelegates: [UUID: TabDownloadSession] = [:]
    private var sessionSaveTask: Task<Void, Never>?
    /// Off while restoring or clearing, so half-built tab lists never overwrite the saved session.
    private var sessionSavingEnabled = false
    private var contentRulesObserver: NSObjectProtocol?
    private var scriptsObserver: NSObjectProtocol?
    private var proxyObserver: NSObjectProtocol?

    var selected: BrowserTab? { tabs.first { $0.id == selectedID } }
    /// Build 40: true at launch until the content blocker is ready, so the restored tab does not load unblocked.
    private var holdingRestoreForBlocker = false
    /// True when library.json exists but could not be read this launch. Saving stays off so it is not erased.
    private var libraryReadFailed = false

    init() {
        #if DEBUG
        DebugLaunch.apply()
        #endif
        // Build 26 moved Tabs into the default Compact bar; carry over anyone who never changed that bar.
        ToolbarLayout.migrateLegacyDefaults()
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Zalla", isDirectory: true)
        fileURL = directory.appendingPathComponent("library.json")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            var excluded = directory
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try excluded.setResourceValues(values)
            if FileManager.default.fileExists(atPath: fileURL.path) {
                do {
                    let library = try JSONDecoder().decode(Library.self, from: Data(contentsOf: fileURL))
                    bookmarks = library.bookmarks
                    history = library.history
                } catch {
                    // Never write over a library we could not read: that would erase every bookmark. Keep a copy
                    // to one side and leave saving off for this run, so the file is still there next launch.
                    libraryReadFailed = true
                    LibraryBackup.keepCopy(of: fileURL)
                    storageError = "Your bookmarks could not be opened right now, so Zalla left them untouched. Close and reopen Zalla to try again."
                }
            }
            downloads = DownloadsStore.load()
        } catch {
            storageError = "Your saved library could not be read. \(error.localizedDescription)"
        }
        // Older builds saved with full file protection, which blocks reads and writes while the iPhone is locked.
        LibraryBackup.relaxProtection(of: fileURL)
        // Brave Search is the new default. People who already finished setup keep the engine they had.
        SearchEngine.keepExistingChoice()
        // Home shortcuts: fresh installs start empty; anyone who already has a saved list keeps it.
        if UserDefaults.standard.data(forKey: HomeShortcuts.storageKey) == nil {
            HomeShortcuts.save(HomeShortcuts.defaults)
        }
        // Encrypted DNS for Zalla's own requests and the optional proxy are set before any tab loads.
        ShieldRuntime.applyEncryptedDNS()
        refreshProxy()
        privateLocked = PrivateTabLock.isRequired(unlocked: ZallaUnlock.shared.isUnlocked)
        #if DEBUG
        // The preview plays a clip first, then locks. Starting locked would cover the play button.
        if DebugLaunch.forcesPrivateLock { privateLocked = false }
        #endif
        // Zalla was closed in the middle of Burn It All: finish the wipe and restore nothing.
        if UserDefaults.standard.bool(forKey: BurnEffectPlan.pendingKey) {
            finishInterruptedBurn()
        }
        holdingRestoreForBlocker = true
        if !restoreSession() {
            addTab()
        }
        sessionSavingEnabled = true
        // New rule lists or per-site choices apply to each tab's next page load.
        contentRulesObserver = NotificationCenter.default.addObserver(
            forName: .zallaContentRulesChanged, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.tabs.forEach { tab in
                    guard tab.hasWebView else { return }
                    tab.applyContentBlocking(for: tab.webView.url)
                }
            }
        }
        // Listen for the keyboard from launch, so the toolbar collapse logic never misses the first one.
        _ = KeyboardVisibility.shared
        ContentBlocker.shared.start()
        Task { @MainActor [weak self] in
            await ContentBlocker.shared.waitUntilReady()
            guard let self else { return }
            self.holdingRestoreForBlocker = false
            self.selected?.restoreIfNeeded()
        }
        // Privacy Shield, location, and site CSS choices reach a tab's next page load.
        scriptsObserver = NotificationCenter.default.addObserver(
            forName: .zallaScriptsChanged, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.tabs.forEach { tab in
                    guard tab.hasWebView else { return }
                    tab.applyPageScripts(for: tab.webView.url)
                    tab.applyForceDarkNow()
                    tab.applyWebRTCProtectionNow()
                }
            }
        }
        proxyObserver = NotificationCenter.default.addObserver(
            forName: .zallaProxyChanged, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshProxy() }
        }
        // Tabs left alone for a while, or all background tabs when iOS is short on memory, go to sleep.
        memoryObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.sleepBackgroundTabs(idleFor: 0) }
        }
        sleepTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in
                if TabSleep.isEnabled() { self?.sleepBackgroundTabs(idleFor: TabSleep.idleSeconds) }
            }
        }
    }

    // MARK: - Tab sleeping

    /// Puts tabs that are not on screen to sleep. Their page, scroll position, and history come back when opened.
    func sleepBackgroundTabs(idleFor seconds: TimeInterval) {
        let now = Date()
        for tab in tabs where tab.id != selectedID && now.timeIntervalSince(tab.lastActiveAt) >= seconds {
            tab.sleep()
        }
    }

    // MARK: - Private tab lock (Zalla Unlock)

    /// Locks private tabs when Zalla goes to the background, if the Face ID lock is on.
    func lockPrivateTabsIfNeeded() {
        if PrivateTabLock.isRequired(unlocked: ZallaUnlock.shared.isUnlocked) {
            privateLocked = true
            if let id = speaker.tabID, tabs.first(where: { $0.id == id })?.isPrivate == true { speaker.stop() }
            for tab in tabs where tab.isPrivate && tab.hasWebView {
                let webView = tab.webView
                webView.pauseAllMediaPlayback { [weak self, weak webView] in
                    Task { @MainActor in
                        webView?.evaluateJavaScript("window.zallaMediaState") { value, _ in
                            if (value as? String) == "paused" {
                                self?.mediaPausedProof = true
                            }
                        }
                    }
                }
            }
        }
    }

    /// Face ID (or passcode) check. Returns true when private tabs may be shown.
    @discardableResult
    func unlockPrivateTabs() async -> Bool {
        guard privateLocked else { return true }
        guard PrivateTabLock.isRequired(unlocked: ZallaUnlock.shared.isUnlocked) else {
            privateLocked = false
            return true
        }
        guard await PrivateTabLock.authenticate(reason: "Unlock your private tabs") else { return false }
        privateLocked = false
        mediaPausedProof = false
        return true
    }

    /// Opens a private tab, asking for Face ID first when the lock is on.
    func openPrivateTab(url: URL? = nil) async {
        guard await unlockPrivateTabs() else { return }
        addTab(isPrivate: true, url: url)
    }

    /// The Search action: asks for the address bar and the keyboard, unless the person turned that off.
    func requestAddressFocus() {
        guard SearchFocus.isEnabled() else { return }
        addressFocusRequestedAt = Date()
    }

    /// A New Tab action: the current tab when it is already blank and regular, otherwise a fresh one.
    func openNewTabFromQuickAction() {
        let current = selected
        if QuickAction.reusesCurrentTab(
            hasSelected: current != nil, hasPage: current?.hasPage ?? false, isPrivate: current?.isPrivate ?? false
        ) { return }
        addTab()
    }

    /// Opens an address another app sent to Zalla. It reuses a blank new tab, otherwise starts a fresh one.
    func openIncoming(_ url: URL) {
        guard let target = IncomingLink.webURL(from: url) else { return }
        if let current = selected, !current.hasPage, !current.isPrivate {
            current.load(target)
        } else {
            addTab(url: target)
        }
    }

    #if DEBUG
    /// Opens a local about:blank or data URL from a UI test launch argument.
    func openDebugDocument(_ url: URL, isPrivate: Bool = false) {
        let scheme = url.scheme?.lowercased() ?? ""
        guard scheme == "about" || scheme == "data" else { return }
        if !isPrivate, let current = selected, !current.hasPage, !current.isPrivate {
            current.loadDebugDocument(url)
            return
        }
        let tab = addTab(isPrivate: isPrivate)
        tab.loadDebugDocument(url)
    }

    /// Opens the bundled focus page as HTML. File URLs are blocked by navigation policy, so this does not load file:.
    func openDebugBundledPage(_ name: String) {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        let bundled = Bundle.main.url(forResource: base, withExtension: ext.isEmpty ? "html" : ext)
        let html = bundled.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? BrowserTab.debugFocusHTML
        if let current = selected, !current.hasPage, !current.isPrivate {
            current.loadDebugHTML(html)
            return
        }
        let tab = addTab()
        tab.loadDebugHTML(html)
    }
    #endif

    /// Escape hatch on the lock screen: close every private tab without unlocking them.
    func closePrivateTabs() {
        speaker.stop()
        tabs.filter(\.isPrivate).forEach { tab in
            guard tab.hasWebView else { return }
            tab.webView.pauseAllMediaPlayback {}
            tab.detachDialogs()
            tab.webView.stopLoading()
        }
        tabs.removeAll { $0.isPrivate }
        discardPrivateDownloads()
        if tabs.isEmpty {
            addTab()
        } else if selected == nil {
            selectedID = tabs.last?.id
        }
    }

    // MARK: - Scheduled auto-clear (Zalla Unlock)

    /// Clears history and website data when the schedule says it is time. Safe to call often.
    func runAutoClearIfDue() async {
        guard ZallaUnlock.shared.isUnlocked, !clearingData else { return }
        let due = AutoClear.isDue(
            schedule: AutoClear.schedule(),
            lastRun: AutoClear.lastRun(),
            now: Date(),
            ranThisLaunch: autoClearRanThisLaunch
        )
        if AutoClear.schedule().interval != nil, AutoClear.lastRun() == nil {
            // First time with an interval schedule: start counting now instead of clearing right away.
            AutoClear.recordRun()
            return
        }
        guard due else { return }
        autoClearRanThisLaunch = true
        AutoClear.recordRun()
        if AutoClear.clearsHistory() { clearHistory() }
        if AutoClear.clearsSiteData() {
            await WKWebsiteDataStore.default().removeData(
                ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast
            )
        }
    }

    // MARK: - Tab groups (Zalla Unlock)

    @discardableResult
    func createGroup(name: String, color: TabGroupColor) -> TabGroup? {
        guard let cleaned = TabGroupStore.cleanedName(name), groups.count < TabGroupStore.maxGroups else { return nil }
        let group = TabGroup(name: cleaned, color: color)
        groups.append(group)
        TabGroupStore.save(groups)
        return group
    }

    func updateGroup(_ group: TabGroup, name: String, color: TabGroupColor) {
        guard let index = groups.firstIndex(where: { $0.id == group.id }),
              let cleaned = TabGroupStore.cleanedName(name) else { return }
        groups[index].name = cleaned
        groups[index].color = color
        TabGroupStore.save(groups)
    }

    /// Deleting a group keeps its tabs; they just stop belonging to a group.
    func deleteGroup(_ group: TabGroup) {
        groups.removeAll { $0.id == group.id }
        TabGroupStore.save(groups)
        for tab in tabs where tab.groupID == group.id { tab.groupID = nil }
        scheduleSessionSave()
    }

    func assign(_ tab: BrowserTab, to group: TabGroup?) {
        guard !tab.isPrivate else { return }
        tab.groupID = group?.id
        scheduleSessionSave()
    }

    func group(for tab: BrowserTab) -> TabGroup? {
        guard let id = tab.groupID else { return nil }
        return groups.first { $0.id == id }
    }

    /// Sends web traffic through the user's proxy (or stops doing so) for normal and private tabs.
    func refreshProxy() {
        ShieldRuntime.refreshProxy(privateStores: tabs.filter { $0.isPrivate && $0.hasWebView }.map { $0.webView.configuration.websiteDataStore })
    }

    /// Build 39: Zalla came back to the foreground. The shown tab reloads quietly if iOS ended its page while away,
    /// and a load that trips over the network waking up gets one silent retry.
    func appDidBecomeActive() {
        selected?.noteResumed()
        selected?.reloadIfTerminated()
    }

    @discardableResult
    func addTab(isPrivate: Bool = false, url: URL? = nil) -> BrowserTab {
        let tab = BrowserTab(isPrivate: isPrivate)
        configure(tab)
        // A tab opened blank starts on the new tab page, which then counts as the first step of its history.
        if url == nil { tab.startsOnNewTabPage() }
        tabs.append(tab)
        selectedID = tab.id
        if let url { tab.load(url) }
        return tab
    }

    private func configure(_ tab: BrowserTab) {
        tab.onVisit = { [weak self] page in
            guard let self else { return }
            self.history.removeAll { $0.url == page.url }
            self.history.insert(page, at: 0)
            self.history = Array(self.history.prefix(500))
            self.save()
            FaviconStore.shared.fetchKnownSite(page.url)
        }
        tab.onImageExport = { [weak self] request in
            guard let self, self.imageExport == nil else { return }
            self.imageExport = request
        }
        tab.isImageExportShowing = { [weak self] in
            self?.imageExport != nil
        }
        tab.onDownloadDecision = { [weak self] tab, download, response, sourceURL in
            self?.beginDownload(tab: tab, download: download, response: response, sourceURL: sourceURL)
        }
        tab.onSessionChange = { [weak self] in
            self?.scheduleSessionSave()
        }
        tab.onOpenWindow = { [weak self] opener, configuration in
            self?.openChildTab(from: opener, configuration: configuration)
        }
        tab.onUserGesture = { [weak self] source, kind in
            self?.tabs.first { $0.webView === source }?.gestureClock.note(kind)
        }
        tab.onCloseWindow = { [weak self] tab in
            self?.closeScriptWindow(tab)
        }
    }

    // MARK: - Popups and new windows

    /// window.open and target=_blank: a child tab built from WebKit's configuration, so the opener
    /// relationship (OAuth, payment popups) keeps working. Opens next to its opener and takes focus.
    private func openChildTab(from opener: BrowserTab, configuration: WKWebViewConfiguration) -> BrowserTab {
        let child = BrowserTab(isPrivate: opener.isPrivate, configuration: configuration)
        configure(child)
        child.openerID = opener.id
        child.hasPage = true
        if let index = tabs.firstIndex(where: { $0.id == opener.id }) {
            tabs.insert(child, at: index + 1)
        } else {
            tabs.append(child)
        }
        selectTab(child)
        return child
    }

    /// window.close from a page: close that tab and go back to the page that opened it.
    private func closeScriptWindow(_ tab: BrowserTab) {
        guard tabs.contains(where: { $0.id == tab.id }) else { return }
        let wasSelected = selectedID == tab.id
        let openerID = tab.openerID
        close(tab)
        if wasSelected, let openerID, let opener = tabs.first(where: { $0.id == openerID }) {
            selectedID = opener.id
        }
    }

    // MARK: - Session restore

    /// Restores normal tabs from the last run. Only the selected tab loads now; the rest load when opened.
    private func restoreSession() -> Bool {
        #if DEBUG
        if DebugLaunch.skipsSessionRestore { return false }
        #endif
        guard let snapshot = TabSession.load(), !snapshot.isEmpty else { return false }
        var restored: [BrowserTab] = []
        for entry in snapshot.tabs {
            // Background restored tabs stay without a WKWebView until they are opened.
            let tab = BrowserTab(isPrivate: false, deferWebView: true)
            configure(tab)
            tab.prepareRestore(from: entry)
            restored.append(tab)
        }
        tabs = restored
        let index = snapshot.selectedIndex ?? (restored.count - 1)
        selectedID = restored.indices.contains(index) ? restored[index].id : restored.last?.id
        return true
    }

    private func scheduleSessionSave() {
        guard sessionSavingEnabled else { return }
        sessionSaveTask?.cancel()
        sessionSaveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 800_000_000)
            guard !Task.isCancelled else { return }
            self?.saveSession()
        }
    }

    /// Writes open normal tabs now. Called on changes (debounced) and when the app leaves the foreground.
    func saveSession() {
        guard sessionSavingEnabled else { return }
        sessionSaveTask?.cancel()
        sessionSaveTask = nil
        let snapshot = TabSession.snapshot(from: tabs.map { $0.sessionSource(isSelected: $0.id == selectedID) })
        do {
            try TabSession.save(snapshot)
        } catch {
            // Session restore is best effort; never interrupt browsing for it.
        }
    }

    private func clearSavedSession() {
        sessionSaveTask?.cancel()
        sessionSaveTask = nil
        TabSession.clear()
    }

    func close(_ tab: BrowserTab) {
        let wasPrivate = tab.isPrivate
        if wasPrivate, tab.hasWebView { tab.webView.pauseAllMediaPlayback {} }
        if speaker.tabID == tab.id { speaker.stop() }
        tab.capturePreview()
        tab.detachDialogs()
        if tab.hasWebView { tab.webView.stopLoading() }
        tabs.removeAll { $0.id == tab.id }
        if wasPrivate, !tabs.contains(where: \.isPrivate) {
            discardPrivateDownloads()
        }
        if tabs.isEmpty { addTab() }
        else if selectedID == tab.id { selectedID = tabs.last?.id }
        ZallaHaptics.play(.medium)
    }

    func closeAllTabs() {
        let snapshot = tabs
        let hadPrivate = snapshot.contains(where: \.isPrivate)
        for tab in snapshot {
            if tab.isPrivate, tab.hasWebView { tab.webView.pauseAllMediaPlayback {} }
            tab.capturePreview()
            tab.detachDialogs()
            if tab.hasWebView { tab.webView.stopLoading() }
        }
        tabs.removeAll()
        if hadPrivate { discardPrivateDownloads() }
        selectedID = nil
        addTab()
    }

    func selectTab(_ tab: BrowserTab) {
        if let current = selected, current.id != tab.id {
            current.capturePreview()
        }
        selectedID = tab.id
    }

    func bookmark(_ tab: BrowserTab) {
        guard let url = tab.url else { return }
        if bookmarks.contains(where: { $0.url == url }) {
            tab.showToast("Already in your bookmarks.")
            return
        }
        bookmarks.append(SavedPage(title: tab.title, url: url))
        save()
        if !tab.isPrivate {
            FaviconStore.shared.fetchAddedSite(url)
        }
        tab.showToast("Bookmarked.")
    }

    @discardableResult
    func importBookmarks(_ pages: [SavedPage]) -> Int {
        var added = 0
        for page in pages {
            if bookmarks.contains(where: { $0.url == page.url }) { continue }
            bookmarks.append(page)
            added += 1
        }
        if added > 0 {
            save()
            FaviconStore.shared.prefetchKnownSites(
                shortcuts: HomeShortcuts.load(),
                bookmarks: bookmarks,
                history: history
            )
        }
        return added
    }

    func removeBookmark(id: UUID) {
        bookmarks.removeAll { $0.id == id }
        save()
    }

    func renameBookmark(id: UUID, title: String) {
        guard let index = bookmarks.firstIndex(where: { $0.id == id }) else { return }
        let cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        bookmarks[index].title = cleaned
        save()
    }

    func clearHistory() {
        history.removeAll()
        save()
    }

    /// Burn It All: play the fire, close every tab, erase history, cookies, and site data (private tabs included),
    /// then start over on one fresh new tab. Bookmarks and ordinary downloads are kept. Private downloads are deleted.
    /// The app does not quit.
    /// The wipe does not depend on the animation: everything that must not survive is cleared or started up front,
    /// site data is erased once before and once after the tabs go, and a flag makes the next launch finish the job
    /// if Zalla is closed halfway. Nothing is restored on the next launch.
    /// The old web views are torn down before the new tab is made, so no page, process, or in-memory list survives.
    func burnEverything() async {
        PageSnapshotCache.shared.removeAll()
        FaviconStore.shared.removeAll()
        guard !isBurning else { return }
        ZallaHaptics.play(.burnStart)
        ReviewPrompt.noteBurn()
        let defaults = UserDefaults.standard
        defaults.set(true, forKey: BurnEffectPlan.pendingKey)
        let plan = BurnEffectPlan.make(
            reduceMotion: UIAccessibility.isReduceMotionEnabled,
            animated: BurnEffectPlan.animationEnabled()
        )
        let started = Date()
        burnPlan = plan
        isBurning = true
        clearingData = true
        sessionSavingEnabled = false
        clearSavedSession()
        let privateStores = tabs.filter { $0.isPrivate && $0.hasWebView }.map { $0.webView.configuration.websiteDataStore }
        MediaPermissionSession.memory.removeAll()
        LocationSettings.clearSiteChoices()
        HTTPSOnlySession.exceptions.removeAll()
        PageZoom.save([:])
        PrivacyReport.clearHosts()
        defaults.removeObject(forKey: DesktopSitePreference.storageKey)
        speaker.stop()
        tabs.forEach { tab in
            guard tab.hasWebView else { return }
            tab.webView.pauseAllMediaPlayback {}
            tab.webView.stopLoading()
        }
        discardPrivateDownloads()
        clearHistory()
        await eraseSiteData(in: privateStores)
        // Let the effect finish with the browser still on screen, then take the tabs away behind the ash.
        let remaining = plan.duration - Date().timeIntervalSince(started)
        if remaining > 0 {
            try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
        }
        let burned = tabs
        tabs.removeAll()
        selectedID = nil
        burned.forEach { $0.tearDown() }
        imageExport = nil
        AppBannerSession.shared.reset()
        // A second pass, in case a page wrote something while the fire was going.
        await eraseSiteData(in: privateStores)
        // Leave the "Clearing browsing data..." label on screen for a beat so the old web views can be freed.
        try? await Task.sleep(nanoseconds: 900_000_000)
        defaults.removeObject(forKey: BurnEffectPlan.pendingKey)
        // Start over: one new tab with a new web view, then lift the effect.
        addTab()
        sessionSavingEnabled = true
        clearingData = false
        ZallaHaptics.play(.burnSettle)
        withMotion(.fade, reduceMotion: UIAccessibility.isReduceMotionEnabled) {
            isBurning = false
            burnPlan = nil
        }
    }

    private func eraseSiteData(in privateStores: [WKWebsiteDataStore]) async {
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        for store in privateStores {
            await store.removeData(ofTypes: types, modifiedSince: .distantPast)
        }
        await WKWebsiteDataStore.default().removeData(ofTypes: types, modifiedSince: .distantPast)
        URLCache.shared.removeAllCachedResponses()
        HTTPCookieStorage.shared.removeCookies(since: .distantPast)
    }

    /// Runs at launch when the last Burn It All never finished. Opens clean: no saved tabs, no history, no site data.
    private func finishInterruptedBurn() {
        clearSavedSession()
        clearHistory()
        Task { @MainActor in
            await eraseSiteData(in: [])
            UserDefaults.standard.removeObject(forKey: BurnEffectPlan.pendingKey)
        }
    }

    func clearBrowsingData() async {
        PageSnapshotCache.shared.removeAll()
        FaviconStore.shared.removeAll()
        clearingData = true
        sessionSavingEnabled = false
        clearSavedSession()
        MediaPermissionSession.memory.removeAll()
        LocationSettings.forgetAnswers()
        HTTPSOnlySession.exceptions.removeAll()
        PageZoom.save([:])
        PrivacyReport.clearHosts()
        UserDefaults.standard.removeObject(forKey: DesktopSitePreference.storageKey)
        speaker.stop()
        tabs.forEach { tab in
            guard tab.hasWebView else { return }
            tab.webView.pauseAllMediaPlayback {}
            tab.webView.stopLoading()
        }
        let closing = tabs
        tabs.removeAll()
        selectedID = nil
        closing.forEach { $0.tearDown() }
        discardPrivateDownloads()
        clearHistory()
        await WKWebsiteDataStore.default().removeData(
            ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast
        )
        URLCache.shared.removeAllCachedResponses()
        HTTPCookieStorage.shared.removeCookies(since: .distantPast)
        addTab()
        sessionSavingEnabled = true
        clearingData = false
    }

    /// Destructive reset used by Settings. Bookmarks are kept by default.
    func resetApp(keepingBookmarks: Bool = true) async {
        PageSnapshotCache.shared.removeAll()
        clearingData = true
        sessionSavingEnabled = false
        clearSavedSession()
        MediaPermissionSession.memory.removeAll()
        HTTPSOnlySession.exceptions.removeAll()
        PageZoom.save([:])
        speaker.stop()
        tabs.forEach { tab in
            guard tab.hasWebView else { return }
            tab.webView.stopLoading()
        }
        let closing = tabs
        tabs.removeAll()
        selectedID = nil
        closing.forEach { $0.tearDown() }
        history.removeAll()
        if !keepingBookmarks {
            bookmarks.removeAll()
        }
        clearAllDownloads()
        save()
        await WKWebsiteDataStore.default().removeData(
            ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast
        )
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: "appearance")
        defaults.removeObject(forKey: SearchEngine.storageKey)
        defaults.removeObject(forKey: SearchEngine.customTemplateKey)
        defaults.removeObject(forKey: "themeID")
        defaults.removeObject(forKey: "appIconPreference")
        SignatureStore.shared.delete()
        FaviconStore.shared.removeAll()
        defaults.removeObject(forKey: ToolbarStyle.storageKey)
        defaults.removeObject(forKey: AddressBarPlacement.storageKey)
        defaults.removeObject(forKey: BarLayout.storageKey)
        BrowsingPolish.allKeys.forEach { defaults.removeObject(forKey: $0) }
        defaults.removeObject(forKey: HTTPSOnly.storageKey)
        defaults.removeObject(forKey: ToolbarLayout.storageKey)
        defaults.removeObject(forKey: "useCustomAccent")
        defaults.removeObject(forKey: "customAccentHex")
        defaults.removeObject(forKey: "customAccentGradient")
        defaults.removeObject(forKey: HomeWelcomeMode.storageKey)
        defaults.removeObject(forKey: HomeWelcomeMode.userNameKey)
        defaults.removeObject(forKey: ChromeModeTips.compactSeenKey)
        defaults.removeObject(forKey: ChromeModeTips.topBarSeenKey)
        defaults.removeObject(forKey: ChromeModeTips.holdRevealSeenKey)
        defaults.removeObject(forKey: ChromeModeTips.quickActionSeenKey)
        defaults.set(false, forKey: "hasCompletedOnboarding")
        HomeShortcuts.resetToDefaults()
        NewTabPhotoStore.remove()
        defaults.removeObject(forKey: NewTabBackground.storageKey)
        defaults.removeObject(forKey: NewTabPhotoStore.revisionKey)
        ContentBlocker.shared.resetSettings()
        PrivacyShield.resetSettings()
        LocationSettings.clear()
        WebsiteLocation.resetSettings()
        SiteCSS.clearAll()
        ForceDarkMode.clear()
        ReaderSettings.clear()
        defaults.removeObject(forKey: PrivateTabLock.storageKey)
        defaults.removeObject(forKey: TabSleep.storageKey)
        defaults.removeObject(forKey: SwipeNavigation.storageKey)
        defaults.removeObject(forKey: PullToRefresh.storageKey)
        defaults.removeObject(forKey: SettingsCategory.storageKey)
        defaults.removeObject(forKey: ImmersiveLayout.storageKey)
        defaults.removeObject(forKey: PageColor.storageKey)
        defaults.removeObject(forKey: ScrollChrome.underStatusBarKey)
        defaults.removeObject(forKey: ScrollChrome.collapseKey)
        defaults.removeObject(forKey: QuickTheme.storageKey)
        defaults.removeObject(forKey: AppBanner.storageKey)
        defaults.removeObject(forKey: MenuTopRow.storageKey)
        defaults.removeObject(forKey: BurnEffectPlan.animationKey)
        defaults.removeObject(forKey: DesktopSitePreference.storageKey)
        defaults.removeObject(forKey: SearchBarWidth.storageKey)
        defaults.removeObject(forKey: CookieBannerDismiss.storageKey)
        defaults.removeObject(forKey: BraveSearchNotice.storageKey)
        defaults.removeObject(forKey: ThemePacks.transitionsKey)
        defaults.removeObject(forKey: ThemeTransitionSpeed.storageKey)
        defaults.removeObject(forKey: LogoStyle.storageKey)
        defaults.removeObject(forKey: QuickAction.storageKey)
        defaults.removeObject(forKey: SearchFocus.storageKey)
        defaults.removeObject(forKey: PrivacyCover.storageKey)
        defaults.removeObject(forKey: VideoSaver.storageKey)
        defaults.removeObject(forKey: WidgetShared.shareKey)
        WidgetSync.clear()
        PrivacyReport.reset(in: defaults)
        AutoClear.resetSettings()
        groups = []
        TabGroupStore.save([])
        privateLocked = false
        if UIApplication.shared.supportsAlternateIcons {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                UIApplication.shared.setAlternateIconName(nil) { _ in
                    continuation.resume()
                }
            }
        }
        addTab()
        sessionSavingEnabled = true
        clearingData = false
    }

    // MARK: - Downloads

    private func beginDownload(tab: BrowserTab, download: WKDownload, response: URLResponse, sourceURL: URL) {
        let filename = DownloadsStore.suggestedFilename(from: response, sourceURL: sourceURL)
        let destination = DownloadsStore.uniqueDestination(for: filename)
        let record = DownloadRecord(
            filename: filename,
            sourceURL: sourceURL,
            localRelativePath: destination.relative,
            byteCount: response.expectedContentLength > 0 ? response.expectedContentLength : nil,
            state: .downloading,
            isPrivate: tab.isPrivate
        )
        downloads.insert(record, at: 0)
        persistDownloads()

        let session = TabDownloadSession(
            recordID: record.id,
            destinationURL: destination.url,
            onUpdate: { [weak self] id, state, bytes, errorMessage in
                self?.updateDownload(id: id, state: state, byteCount: bytes, errorMessage: errorMessage)
            },
            onFinish: { [weak self] id in
                self?.activeDownloadDelegates[id] = nil
            }
        )
        activeDownloadDelegates[record.id] = session
        download.delegate = session
    }

    private func updateDownload(id: UUID, state: DownloadState, byteCount: Int64?, errorMessage: String?) {
        guard let index = downloads.firstIndex(where: { $0.id == id }) else { return }
        downloads[index].state = state
        if let byteCount { downloads[index].byteCount = byteCount }
        downloads[index].errorMessage = errorMessage
        persistDownloads()
    }

    /// Build 40: starts a failed download again from its original address, in a tab of the same kind (private or not),
    /// so it keeps that tab's cookies and proxy. The old entry is replaced by the new one.
    /// Build 49: the Download button over a PDF in a tab.
    func downloadPage(in tab: BrowserTab) {
        guard let url = tab.webView.url else { return }
        tab.webView.startDownload(using: URLRequest(url: url)) { [weak self, weak tab] download in
            Task { @MainActor in
                guard let self, let tab else { return }
                let response = URLResponse(url: url, mimeType: "application/pdf", expectedContentLength: -1, textEncodingName: nil)
                self.beginDownload(tab: tab, download: download, response: response, sourceURL: url)
                tab.downloadNotice = "Saved to Downloads"
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 2_500_000_000)
                    tab.downloadNotice = nil
                }
            }
        }
    }

    func retryDownload(_ record: DownloadRecord) {
        guard DownloadsStore.canRetry(record) else { return }
        let tab: BrowserTab
        if let current = selected, current.isPrivate == record.isPrivate {
            tab = current
        } else if let match = tabs.last(where: { $0.isPrivate == record.isPrivate }) {
            tab = match
        } else {
            return
        }
        removeDownload(record)
        let url = record.sourceURL
        tab.webView.startDownload(using: URLRequest(url: url)) { [weak self, weak tab] download in
            Task { @MainActor in
                guard let self, let tab else { return }
                let response = URLResponse(url: url, mimeType: nil, expectedContentLength: -1, textEncodingName: nil)
                self.beginDownload(tab: tab, download: download, response: response, sourceURL: url)
            }
        }
    }

    func removeDownload(_ record: DownloadRecord) {
        if let url = record.localFileURL {
            try? FileManager.default.removeItem(at: url)
        }
        downloads.removeAll { $0.id == record.id }
        persistDownloads()
    }

    /// Deletes private downloads and their files. Called when private tabs close, on Burn It All,
    /// on Clear Browsing Data, and again at the next launch so a private file cannot linger.
    func discardPrivateDownloads() {
        let split = DownloadsStore.separatingPrivate(downloads)
        guard !split.drop.isEmpty else { return }
        for record in split.drop {
            if let url = record.localFileURL {
                try? FileManager.default.removeItem(at: url)
            }
        }
        downloads = split.keep
        persistDownloads()
    }

    func clearAllDownloads() {
        for record in downloads {
            if let url = record.localFileURL {
                try? FileManager.default.removeItem(at: url)
            }
        }
        downloads.removeAll()
        persistDownloads()
    }

    /// Keeps a page export in Downloads. Private tabs skip this and only use the share sheet.
    func rememberExportedFile(data: Data, filename: String, sourceURL: URL) {
        do {
            try DownloadsStore.prepareDirectories()
            let destination = DownloadsStore.uniqueDestination(for: filename)
            try data.write(to: destination.url, options: .atomic)
            let record = DownloadRecord(
                filename: destination.relative,
                sourceURL: sourceURL,
                localRelativePath: destination.relative,
                byteCount: Int64(data.count),
                state: .completed,
                isPrivate: false
            )
            downloads.insert(record, at: 0)
            persistDownloads()
        } catch {
            storageError = "The saved page could not be added to Downloads."
        }
    }

    private func persistDownloads() {
        do {
            try DownloadsStore.save(downloads)
        } catch {
            storageError = "Your downloads list could not be saved. \(error.localizedDescription)"
        }
    }

    private let libraryWriteQueue = DispatchQueue(label: "zalla.library.write", qos: .utility)
    private var libraryWriteGeneration = 0

    private func save() {
        // Build 40: a library that failed to load is never overwritten with empty lists.
        guard !libraryReadFailed else { return }
        let library = Library(bookmarks: bookmarks, history: history)
        let url = fileURL
        libraryWriteGeneration += 1
        let token = libraryWriteGeneration
        libraryWriteQueue.async { [weak self] in
            do {
                let data = try JSONEncoder().encode(library)
                try data.write(to: url, options: LibraryBackup.writeOptions)
            } catch {
                Task { @MainActor in
                    guard let self, token == self.libraryWriteGeneration else { return }
                    self.storageError = "Your changes could not be saved. \(error.localizedDescription)"
                }
            }
        }
    }

    /// Waits for the latest bookmarks and history write. Used when Zalla leaves the foreground.
    func flushLibrary() {
        libraryWriteQueue.sync {}
    }
}

struct ImageExportRequest: Identifiable {
    let id = UUID()
    let sourceURL: URL
    let data: Data
}

/// Bridges WKDownloadDelegate callbacks into BrowserStore without retaining the tab forever.
final class TabDownloadSession: NSObject, WKDownloadDelegate {
    let recordID: UUID
    let destinationURL: URL
    let onUpdate: (UUID, DownloadState, Int64?, String?) -> Void
    let onFinish: (UUID) -> Void

    init(
        recordID: UUID,
        destinationURL: URL,
        onUpdate: @escaping (UUID, DownloadState, Int64?, String?) -> Void,
        onFinish: @escaping (UUID) -> Void
    ) {
        self.recordID = recordID
        self.destinationURL = destinationURL
        self.onUpdate = onUpdate
        self.onFinish = onFinish
    }

    func download(_ download: WKDownload,
                  decideDestinationUsing response: URLResponse,
                  suggestedFilename: String,
                  completionHandler: @escaping (URL?) -> Void) {
        completionHandler(destinationURL)
    }

    func downloadDidFinish(_ download: WKDownload) {
        var bytes: Int64?
        if let values = try? destinationURL.resourceValues(forKeys: [.fileSizeKey]),
           let size = values.fileSize {
            bytes = Int64(size)
        }
        let id = recordID
        let update = onUpdate
        let finish = onFinish
        Task { @MainActor in
            update(id, .completed, bytes, nil)
            finish(id)
        }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let message = error.localizedDescription
        let id = recordID
        let update = onUpdate
        let finish = onFinish
        Task { @MainActor in
            update(id, .failed, nil, message)
            finish(id)
        }
    }
}

private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?

    init(delegate: WKScriptMessageHandler? = nil) {
        self.delegate = delegate
        super.init()
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}

/// One question a page asked through a dialog or permission prompt. WebKit insists that its completion handler is
/// called exactly once, so every answer goes through here, and a second one is ignored.
final class DialogGate {
    private var denyAnswer: (() -> Void)?

    /// `deny` is the "no" answer (false, nil, or Don't Allow), used if the dialog has to be dropped.
    init(deny: @escaping () -> Void) {
        denyAnswer = deny
    }

    var isOpen: Bool { denyAnswer != nil }

    /// Runs the answer the person gave, unless the question was already answered.
    func answer(_ body: () -> Void) {
        guard denyAnswer != nil else { return }
        denyAnswer = nil
        body()
    }

    /// Answers "no", unless the question was already answered.
    func deny() {
        guard let run = denyAnswer else { return }
        denyAnswer = nil
        run()
    }
}

@MainActor
final class BrowserTab: NSObject, ObservableObject, Identifiable, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    let id = UUID()
    let isPrivate: Bool
    /// Created on first use. Restored background tabs stay empty until they are opened.
    var webView: WKWebView { ensureWebView() }
    var hasWebView: Bool { storedWebView != nil }
    private var storedWebView: WKWebView?
    private let popupConfiguration: WKWebViewConfiguration?
    @Published var title = "New tab"
    @Published var url: URL?
    /// Build 43: page load progress lives in its own small object, so only the loading line redraws on each tick,
    /// not every view that watches the tab.
    let loadProgress = LoadProgress()
    var progress = 0.0 {
        didSet { loadProgress.update(progress) }
    }
    @Published var isLoading = false
    /// Build 49: the tab is showing a PDF, so Download and Edit PDF appear over it.
    @Published var isShowingPDF = false
    @Published var downloadNotice: String?
    private var lastResponseWasPDF = false
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var hasPage = false
    /// Where the new tab page sits in this tab's history, so back and forward can reach it.
    private var newTabHistory = NewTabHistory()
    /// The spinner a pull down at the top of the page shows. Nil while pull to refresh is switched off.
    private var pullRefreshControl: UIRefreshControl?
    /// True from a pull's reload until the page finishes, so the spinner stops when the load does.
    private var pullRefreshPending = false
    private var pullRefreshToken = 0
    @Published var errorMessage: String?
    /// A failed page load, shown as a full-page message instead of a small banner.
    @Published var pageError: FriendlyError?
    /// Build 50: the question shown before leaving Zalla for another app. Nil while nothing is asking.
    @Published var externalPrompt: ExternalLinkPrompt?
    /// Taps the page reported. A popup shares its opener's clock, so a tap and the window it opens agree.
    var gestureClock = ExternalGestureClock()
    /// A tap that happened in a popup. Its messages arrive on the tab that opened it, because they share a handler.
    var onUserGesture: ((WKWebView, ExternalGestureKind) -> Void)?
    @Published var previewImage: UIImage?
    /// Build 44: a picture shown over the page for a moment while going back or switching tabs.
    @Published private(set) var transitionSnapshot: UIImage?
    private var transitionSnapshotToken = 0
    @Published var isReaderActive = false
    @Published var readerAvailable = false
    /// The article Reader last built, so font and color changes can redraw it without extracting again.
    var readerArticle: ReaderMode.ExtractedArticle?
    var readerThemeDark = false
    @Published var isPageTranslated = false
    @Published var translationRequest = 0
    @Published var translationMessage: String?
    /// Tab group this tab belongs to (Zalla Unlock). Never set on private tabs.
    @Published var groupID: UUID?
    /// True while the page is unloaded to save memory. It reloads the moment the tab is opened.
    @Published private(set) var isSleeping = false
    /// Last time this tab was on screen, used to decide when it has been idle long enough to sleep.
    var lastActiveAt = Date()
    @Published var hasOnlySecureContent = true
    /// What the page said about itself after it loaded (colors and the app banner tag).
    @Published private(set) var pageInfo: PageInfo?
    /// The page's own background color, for the status bar area. Kept across navigations so it can animate.
    @Published private(set) var pageColor: PageRGB?
    /// Whether the status bar color counts as dark, with hysteresis so the clock text does not flip near mid gray.
    private(set) var pageColorIsDark: Bool?
    /// Where `pageColor` came from. A photo has no CSS color, so the pixels win and a black body color must not replace them.
    private enum PageColorSource { case none, edge, pixels, body }
    private var pageColorSource: PageColorSource = .none
    /// Plain video files and playlists the current page offers (Video Saver), and whether its player uses a key system.
    @Published private(set) var videoCandidates: [VideoSaver.Candidate] = []
    @Published private(set) var videoProtected = false
    /// The host (without www or m.) that `pageInfo` was read from, so a stale tag is never shown for another site.
    private(set) var pageInfoHost: String?

    /// The app banner for this page, from its apple-itunes-app meta tag. Nil on the new tab page and in Reader.
    var appBanner: AppBannerInfo? {
        guard hasPage, !isReaderActive, let host = pageInfoHost,
              host == AppBanner.hostKey(url?.host) else { return nil }
        return AppBanner.info(from: pageInfo, pageURL: url)
    }
    /// The saying shown on this tab's new tab page. Picked once per tab so it does not change while the page is open.
    let newTabSaying = NewTabSayings.next()
    /// Set when HTTPS-Only Mode could not open a site securely; shows the in-app notice.
    @Published var httpsFallback: HTTPSFallback?
    /// Request Desktop Site for this tab. Applied to every navigation through WKWebpagePreferences.
    @Published private(set) var prefersDesktopSite = false
    private var privateDesktopHosts: Set<String> = []
    /// Current page zoom for this tab. Normal tabs remember it per site; private tabs only for this tab.
    @Published private(set) var pageZoom = PageZoom.defaultLevel
    /// True while Hide Element waits for a tap on the page.
    @Published var isPickingElement = false
    /// Bumps on every reload the user asks for, so a theme pack can play its transition.
    @Published private(set) var refreshPulse = 0
    /// A short confirmation shown over the page, such as after Add to Dashboard. Clears itself.
    @Published var toast: String?
    var onVisit: ((SavedPage) -> Void)?
    var onImageExport: ((ImageExportRequest) -> Void)?
    /// Build 39: iOS ended this page's process while Zalla was in the background. It reloads when next shown.
    private var reloadWhenShown = false
    /// Build 39: until this time (just after returning to Zalla), a network hiccup gets one quiet retry.
    private var resumeRetryUntil: Date?
    private var resumeRetried = false
    /// Build 39: whether the Export image sheet is already up, so a second hold does not stack another one.
    var isImageExportShowing: (() -> Bool)?
    var onDownloadDecision: ((BrowserTab, WKDownload, URLResponse, URL) -> Void)?
    /// Fires when something worth saving in the tab session changes (committed URL or title).
    var onSessionChange: (() -> Void)?
    /// Creates a child tab for window.open / target=_blank using WebKit's configuration.
    var onOpenWindow: ((BrowserTab, WKWebViewConfiguration) -> BrowserTab?)?
    /// Called when a page runs window.close on this tab.
    var onCloseWindow: ((BrowserTab) -> Void)?
    /// The tab that opened this one with window.open or target=_blank, if any.
    var openerID: UUID?
    /// Saved state waiting for the tab to be opened after a cold launch.
    private var pendingRestore: TabSessionEntry?
    private var observations: [NSKeyValueObservation] = []
    /// Dialogs and permission prompts this tab has on screen, so they can be answered if the tab goes away first.
    private var openDialogs: [(gate: DialogGate, alert: UIAlertController)] = []
    private let scriptHandlerProxy = WeakScriptMessageHandler()
    private var pendingDownloadResponse: URLResponse?
    private var pendingDownloadURL: URL?
    private var readerOriginalURL: URL?
    /// Scroll position of the article before Reader replaced the page, restored when Reader closes.
    private var readerReturnOffset: CGPoint?
    private var lastSnapshotAt: Date?
    /// The http address HTTPS-Only Mode upgraded, until the https load commits or fails.
    private var pendingHTTPSUpgrade: URL?
    /// Unique request URLs already considered on this page load.
    private var trackerTally = TrackerBlockTally()
    /// The last address whose tracking tags were removed, so a site that adds them back cannot cause a loop.
    private var lastStrippedSource: URL?
    /// Tag strips since the last committed page, so a site that keeps adding fresh tags cannot loop forever.
    private var stripCount = 0
    /// Zoom levels chosen in a private tab. Never written to disk.
    private var privatePageZoom: [String: Double] = [:]

    /// Popups keep WebKit's data store and process, then get a fresh script controller of their own.
    init(isPrivate: Bool, configuration popupConfiguration: WKWebViewConfiguration? = nil, deferWebView: Bool = false) {
        self.isPrivate = isPrivate
        self.popupConfiguration = popupConfiguration
        super.init()
        if !(deferWebView && popupConfiguration == nil) {
            _ = ensureWebView()
        }
    }

    /// Builds the tab's web view the first time something needs it, then keeps it.
    @discardableResult
    private func ensureWebView() -> WKWebView {
        if let storedWebView { return storedWebView }
        let configuration: WKWebViewConfiguration
        var newController: WKUserContentController?
        if let popupConfiguration {
            // WebKit hands over a configuration that shares the opener's script controller. A shared
            // controller mixes page color and cookie banner messages between the two tabs, so the child
            // gets its own controller and keeps the opener's data store and process.
            let owned = popupConfiguration.copy() as! WKWebViewConfiguration
            let controller = WKUserContentController()
            owned.userContentController = controller
            owned.allowsInlineMediaPlayback = true
            configuration = owned
            newController = controller
        } else {
            configuration = WKWebViewConfiguration()
            configuration.websiteDataStore = isPrivate ? .nonPersistent() : .default()
            if isPrivate {
                ShieldRuntime.applyProxy(toNewStore: configuration.websiteDataStore)
            }
            // Play video in the page (needed for camera previews and calls) instead of forcing full screen.
            configuration.allowsInlineMediaPlayback = true
            let controller = WKUserContentController()
            configuration.userContentController = controller
            newController = controller
        }
        let created = ZallaWebView(frame: .zero, configuration: configuration)
        storedWebView = created
        if let newController {
            scriptHandlerProxy.delegate = self
            // Build 40: the image hold lives in Zalla's own script world, so page scripts can neither see nor post to it.
            newController.add(scriptHandlerProxy, contentWorld: ImageHold.world, name: ImageHold.messageName)
            newController.add(scriptHandlerProxy, contentWorld: ExternalLinks.world, name: ExternalLinks.gestureMessageName)
            newController.add(scriptHandlerProxy, name: CookieBannerDismiss.messageName)
            newController.add(scriptHandlerProxy, name: PageColor.messageName)
            newController.add(scriptHandlerProxy, name: TrackerBlockWatch.messageName)
            if FeatureFlags.videoSaverEnabled {
                newController.add(scriptHandlerProxy, name: VideoSaver.messageName)
            }
        }
        if newController != nil {
            applyPageScripts(for: nil)
        }
        created.navigationDelegate = self
        created.uiDelegate = self
        created.isFindInteractionEnabled = true
        EdgeNavigation.install(on: created, tab: self, enabled: SwipeNavigation.isEnabled)
        // Swiping down on the page drags the keyboard away, like Safari.
        created.scrollView.keyboardDismissMode = .interactive
        setPullToRefresh(PullToRefresh.isEnabled)
        // No page color yet. Leave the gutters clear so a light page is not covered by the dark system
        // canvas. Once a color arrives, BrowserView paints it and the system scroll-edge bands stay hidden.
        PageBackdrop.apply(sample: nil, to: created)
        observations = [
            created.observe(\.estimatedProgress, options: [.new]) { [weak self] _, _ in self?.refresh() },
            created.observe(\.isLoading, options: [.new]) { [weak self] _, _ in self?.refresh() },
            created.observe(\.url, options: [.new]) { [weak self] _, _ in self?.refresh() },
            created.observe(\.title, options: [.new]) { [weak self] _, _ in self?.refresh() },
            created.observe(\.canGoBack, options: [.new]) { [weak self] _, _ in self?.refresh() },
            created.observe(\.canGoForward, options: [.new]) { [weak self] _, _ in self?.refresh() },
            created.observe(\.hasOnlySecureContent, options: [.new]) { [weak self] _, _ in self?.refresh() }
        ]
        return created
    }

    /// Installs Zalla's scripts for the page about to load: the image export hook always, plus Privacy Shield,
    /// approximate location, and site CSS from the current settings. Popups share their opener's controller.
    func applyPageScripts(for url: URL?) {
        let controller = webView.configuration.userContentController
        controller.removeAllUserScripts()
        // Build 50: a real tap in any frame, including an ad frame, notes itself before the page's own script runs.
        controller.addUserScript(WKUserScript(
            source: ExternalLinks.gestureScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false,
            in: ExternalLinks.world
        ))
        controller.addUserScript(WKUserScript(
            source: ImageHold.script, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: ImageHold.world
        ))
        // Page world, every frame, before site scripts run. Private tabs use the same protection.
        if PrivacyShield.blockWebRTCLeaks() {
            controller.addUserScript(WKUserScript(
                source: WebRTCProtection.script,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: false
            ))
        }
        if ["http", "https"].contains(url?.scheme?.lowercased() ?? "") {
            // Page colors for the status bar and the app banner tag. The script only reads; it loads nothing.
            controller.addUserScript(WKUserScript(
                source: PageColor.script, injectionTime: .atDocumentEnd, forMainFrameOnly: true
            ))
            if ContentBlocker.shared.settings.shouldBlock(url: url) {
                controller.addUserScript(WKUserScript(
                    source: TrackerBlockWatch.script,
                    injectionTime: .atDocumentStart,
                    forMainFrameOnly: false
                ))
            }
            // Brave Search's metrics notice is hidden unless Settings asks to show it.
            if BraveSearchNotice.hidesNotice(for: url) {
                controller.addUserScript(WKUserScript(
                    source: BraveSearchNotice.hideScript, injectionTime: .atDocumentStart, forMainFrameOnly: true
                ))
            }
            // The page paints under the floating bar, so bottom-fixed banners are lifted in the page.
            if BottomOverlayLift.isNeeded {
                controller.addUserScript(WKUserScript(
                    source: BottomOverlayLift.script, injectionTime: .atDocumentEnd, forMainFrameOnly: true
                ))
            }
            // Video Saver only looks for plain video files the page offers, and only while its switch is on.
            if VideoSaver.isEnabled() {
                controller.addUserScript(WKUserScript(
                    source: VideoSaver.script, injectionTime: .atDocumentEnd, forMainFrameOnly: true
                ))
            }
        }
        // Private tabs get cookie banner closing too. Only the privacy report skips them.
        if CookieBannerDismiss.isEnabled, ["http", "https"].contains(url?.scheme?.lowercased() ?? "") {
            controller.addUserScript(WKUserScript(
                source: CookieBannerDismiss.script, injectionTime: .atDocumentEnd, forMainFrameOnly: true
            ))
        }
        for spec in PageScripts.plan(for: url, unlocked: ZallaUnlock.shared.isUnlocked, isPrivate: isPrivate) {
            controller.addUserScript(WKUserScript(
                source: spec.source,
                injectionTime: spec.atDocumentStart ? .atDocumentStart : .atDocumentEnd,
                forMainFrameOnly: spec.mainFrameOnly
            ))
        }
        if ForceDarkMode.isEnabled(for: url) {
            controller.addUserScript(WKUserScript(
                source: ForceDarkMode.applyScript(enabled: true),
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true
            ))
        }
    }

    /// Turns the WebRTC guard on or off for the page that is already open.
    func applyWebRTCProtectionNow() {
        guard hasWebView else { return }
        if PrivacyShield.blockWebRTCLeaks() {
            webView.evaluateJavaScript(WebRTCProtection.script, completionHandler: nil)
            webView.evaluateJavaScript(WebRTCProtection.enableScript, completionHandler: nil)
        } else {
            webView.evaluateJavaScript(WebRTCProtection.disableScript, completionHandler: nil)
        }
    }

    func applyForceDarkNow() {
        let on = ForceDarkMode.isEnabled(for: webView.url ?? url)
        webView.evaluateJavaScript(ForceDarkMode.applyScript(enabled: on), completionHandler: nil)
    }

    /// A navigation turned into a download. Clear the loading bar and say where the file went.
    private func settleAfterDownload() {
        refresh()
        if !webView.isLoading, progress < 1 { progress = 0 }
        if isLoading, !webView.isLoading { isLoading = false }
        endPullRefresh()
        downloadNotice = "Saved to Downloads"
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in self?.downloadNotice = nil }
    }

    /// Build 49: a private copy of the PDF in this tab for the editor. Uses the tab's own cookies, so signed in
    /// PDFs work, and stays on the device. Returns nil if it isn't really a PDF.
    func fetchPDFCopy() async -> URL? {
        guard let pdfURL = webView.url, ["http", "https"].contains(pdfURL.scheme?.lowercased() ?? "") else { return nil }
        let cookies = await webView.configuration.websiteDataStore.httpCookieStore.allCookies()
        let session = ShieldRuntime.pageRequestSession(cookies: cookies)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: pdfURL)
        request.timeoutInterval = 30
        guard let result = try? await session.data(for: request), PDFTabCopy.looksLikePDF(result.0) else { return nil }
        let data = result.0
        return PDFTabCopy.write(data, name: pdfURL.lastPathComponent)
    }

    private func refresh() {
        // A tab waiting to be restored or woken keeps showing its saved title and address.
        if !isReaderActive, httpsFallback == nil, pendingRestore == nil, !newTabHistory.isParked {
            // Build 43: assign only real changes. A @Published write always tells every observer to redraw, and this
            // runs on every progress tick, so unchanged values used to redraw the whole browser many times a load.
            let newTitle = webView.title ?? webView.url?.host ?? "New tab"
            if title != newTitle { title = newTitle }
            if url != webView.url { url = webView.url }
        }
        progress = webView.estimatedProgress
        if isLoading != webView.isLoading { isLoading = webView.isLoading }
        if canGoBack != canNavigateBack { canGoBack = canNavigateBack }
        if canGoForward != canNavigateForward { canGoForward = canNavigateForward }
        if pullRefreshPending, !webView.isLoading { endPullRefresh() }
        if hasOnlySecureContent != webView.hasOnlySecureContent { hasOnlySecureContent = webView.hasOnlySecureContent }
    }

    func load(_ url: URL) {
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return }
        errorMessage = nil
        pageError = nil
        httpsFallback = nil
        pendingHTTPSUpgrade = nil
        isReaderActive = false
        readerOriginalURL = nil
        hasPage = true
        // A new address replaces the parked new tab page state; the new tab page stays behind the history.
        newTabHistory.isParked = false
        webView.load(URLRequest(url: url))
    }

    #if DEBUG
    /// Simulator QA can open a page that never touches the network: about:blank or a data URL.
    /// A top-level data URL is treated as a download, so HTML is loaded directly instead.
    func loadDebugDocument(_ url: URL) {
        let scheme = url.scheme?.lowercased() ?? ""
        guard scheme == "about" || scheme == "data" else { return }
        errorMessage = nil
        pageError = nil
        httpsFallback = nil
        pendingHTTPSUpgrade = nil
        isReaderActive = false
        readerOriginalURL = nil
        hasPage = true
        newTabHistory.isParked = false
        if scheme == "data" {
            let html = Self.htmlDocument(fromDataURL: url) ?? "<html><body></body></html>"
            let blank = URL(string: "about:blank")
            self.url = blank
            webView.loadHTMLString(html, baseURL: blank)
        } else {
            self.url = url
            webView.load(URLRequest(url: url))
        }
    }

    /// Reads the HTML out of a `data:text/html,...` address. Nil when the payload is not text.
    static func htmlDocument(fromDataURL url: URL) -> String? {
        let raw = url.absoluteString
        guard raw.lowercased().hasPrefix("data:"), let comma = raw.firstIndex(of: ",") else { return nil }
        let meta = raw[..<comma].lowercased()
        let payload = String(raw[raw.index(after: comma)...])
        if meta.contains(";base64") {
            guard let data = Data(base64Encoded: payload, options: [.ignoreUnknownCharacters]) else { return nil }
            return String(data: data, encoding: .utf8)
        }
        return payload.removingPercentEncoding ?? payload
    }

    /// Same markup as AddressBarFocusPage.html, used if the bundle copy is missing.
    static let debugFocusHTML = """
    <!doctype html><html><head><meta charset="utf-8"><title>Zalla Local</title></head><body><p>Local focus page</p></body></html>
    """

    /// Shows local HTML under an https address. No network request is made for the document itself.
    func loadDebugHTML(_ html: String) {
        let pageURL = URL(string: "https://zalla.test/focus")
        errorMessage = nil
        pageError = nil
        httpsFallback = nil
        pendingHTTPSUpgrade = nil
        isReaderActive = false
        readerOriginalURL = nil
        hasPage = true
        newTabHistory.isParked = false
        title = "Zalla Local"
        url = pageURL
        webView.loadHTMLString(html, baseURL: pageURL)
    }
    #endif

    // MARK: - Back and forward with the new tab page

    /// Marks this tab as starting on the new tab page, so going back from its first page returns there.
    func startsOnNewTabPage() {
        newTabHistory.hasNewTabBehind = true
    }

    /// Live answers for the buttons and edge swipes. They count the new tab page as a history entry.
    var canNavigateBack: Bool {
        newTabHistory.canGoBack(webCanGoBack: webView.canGoBack, pageShown: hasPage)
    }

    var canNavigateForward: Bool {
        newTabHistory.canGoForward(webCanGoForward: webView.canGoForward)
    }

    func goBack() {
        switch newTabHistory.backStep(webCanGoBack: webView.canGoBack, pageShown: hasPage) {
        case .web:
            showSnapshot(for: webView.backForwardList.backItem?.url)
            webView.goBack()
        case .showNewTab: showNewTabPage(rewind: false)
        case .showPage, .none: break
        }
    }

    func goForward() {
        switch newTabHistory.forwardStep(webCanGoForward: webView.canGoForward) {
        case .web:
            showSnapshot(for: webView.backForwardList.forwardItem?.url)
            webView.goForward()
        case .showPage: showParkedPage()
        case .showNewTab, .none: break
        }
    }

    /// Menu Home: shows the Zalla new tab page for this tab. Forward brings the page back.
    func goHome() {
        guard hasPage else { return }
        showNewTabPage(rewind: false)
    }

    private static let newTabHistoryURL = URL(string: "https://zalla.invalid/new-tab")!

    /// Shows the new tab page and keeps the pages in the web view, so forward can bring them back.
    /// `rewind` first moves the web view to its first page, so forward returns to the start of the trail.
    private func showNewTabPage(rewind: Bool) {
        errorMessage = nil
        pageError = nil
        httpsFallback = nil
        webView.pauseAllMediaPlayback {}
        previewImage = nil
        if webView.backForwardList.currentItem == nil {
            // Nothing loaded (a failed first load or the HTTPS notice): just show the new tab page.
            // Stopping keeps a page that is still loading from landing behind it.
            webView.stopLoading()
            hasPage = false
            newTabHistory.isParked = false
            isReaderActive = false
            readerOriginalURL = nil
            title = "New tab"
            url = nil
            refresh()
            return
        }
        if rewind, let first = webView.backForwardList.backList.first {
            webView.go(to: first)
        }
        isReaderActive = false
        readerOriginalURL = nil
        newTabHistory.isParked = true
        hasPage = false
        title = "New tab"
        url = nil
        refresh()
    }

    private func showParkedPage() {
        guard newTabHistory.isParked else { return }
        newTabHistory.isParked = false
        hasPage = true
        refresh()
    }

    private func historyEntries(direction: HoldRevealKind, limit: Int) -> [NewTabHistoryEntry<WKBackForwardListItem>] {
        switch direction {
        case .back:
            return newTabHistory.backEntries(
                web: Array(webView.backForwardList.backList.reversed()), limit: limit, pageShown: hasPage
            )
        case .forward:
            return newTabHistory.forwardEntries(web: webView.backForwardList.forwardList, limit: limit)
        }
    }

    private func historyItems(direction: HoldRevealKind, limit: Int) -> [HistoryListItem] {
        historyEntries(direction: direction, limit: limit).enumerated().map { index, entry -> HistoryListItem in
            switch entry {
            case .newTab:
                return HistoryListItem(id: index + 1, title: "New tab", host: "Zalla home", url: Self.newTabHistoryURL)
            case .currentPage:
                let item = webView.backForwardList.currentItem
                return Self.historyItem(id: index + 1, title: item?.title, url: item?.url ?? Self.newTabHistoryURL)
            case .web(let item):
                return Self.historyItem(id: index + 1, title: item.title, url: item.url)
            }
        }
    }

    private static func historyItem(id: Int, title: String?, url: URL) -> HistoryListItem {
        let trimmed = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let host = url.host ?? url.absoluteString
        return HistoryListItem(id: id, title: trimmed.isEmpty ? host : trimmed, host: host, url: url)
    }

    /// Switches between the desktop and mobile version of this site, then reloads. The choice is remembered
    /// for the site, so it is still there next visit. Private tabs remember it only until they close.
    func toggleDesktopSite() {
        prefersDesktopSite.toggle()
        let current = webView.url ?? url
        if isPrivate {
            if let key = DesktopSitePreference.key(for: current) {
                if prefersDesktopSite { privateDesktopHosts.insert(key) } else { privateDesktopHosts.remove(key) }
            }
        } else {
            DesktopSitePreference.set(prefersDesktopSite, for: current)
        }
        if hasPage, webView.url != nil {
            webView.reload()
        }
    }

    /// True when this site was switched to its desktop version earlier.
    private func remembersDesktop(for url: URL?) -> Bool {
        if isPrivate {
            guard let key = DesktopSitePreference.key(for: url) else { return false }
            return privateDesktopHosts.contains(key)
        }
        return DesktopSitePreference.isDesktop(url)
    }

    /// Sets the zoom for the current page and remembers it for the site.
    func setPageZoom(_ level: Double) {
        let clamped = PageZoom.clamped(level)
        pageZoom = clamped
        webView.pageZoom = CGFloat(clamped)
        guard let host = PageZoom.hostKey(for: webView.url ?? url) else { return }
        if isPrivate {
            privatePageZoom = PageZoom.updated(privatePageZoom, host: host, level: clamped)
        } else {
            PageZoom.save(PageZoom.updated(PageZoom.load(), host: host, level: clamped))
        }
    }

    /// Applies the remembered zoom for the site that just committed.
    private func applyStoredPageZoom() {
        var level = PageZoom.defaultLevel
        if let host = PageZoom.hostKey(for: webView.url) {
            let store = isPrivate ? privatePageZoom.merging(PageZoom.load()) { mine, _ in mine } : PageZoom.load()
            level = PageZoom.level(for: host, in: store)
        }
        pageZoom = level
        if abs(Double(webView.pageZoom) - level) > 0.001 {
            webView.pageZoom = CGFloat(level)
        }
    }

    /// Adds or removes content blocker rule lists for the page about to load. Popups share the
    /// opener's content controller, so the most recent main-frame load in either decides.
    func applyContentBlocking(for url: URL?) {
        ContentBlocker.shared.apply(to: webView.configuration.userContentController, for: url)
    }

    /// Counts a request only when blocking is on and the URL matches an active block rule.
    private func considerTrackerBlock(_ body: Any) {
        guard !isPrivate, let report = TrackerBlockWatch.report(from: body) else { return }
        let page = storedWebView?.url ?? url
        let blockingOn = ContentBlocker.shared.settings.shouldBlock(url: page)
        guard blockingOn else { return }
        if let page, report.url == page { return }
        let key = report.url.absoluteString
        guard !trackerTally.seen.contains(key) else { return }
        let matcher = ContentBlocker.shared.trackerMatcher
        let resourceURL = report.url
        let resourceType = report.type
        Task.detached(priority: .utility) { [weak self] in
            let blocked = matcher.blocks(url: resourceURL, pageURL: page, resourceType: resourceType)
            await MainActor.run {
                guard let self else { return }
                let currentPage = self.storedWebView?.url ?? self.url
                guard currentPage == page else { return }
                if self.trackerTally.consider(
                    url: resourceURL,
                    pageURL: page,
                    resourceType: resourceType,
                    matcher: matcher,
                    blockingOn: true,
                    blocked: blocked
                ) {
                    PrivacyReport.record(.trackerBlocked, host: page?.host)
                }
            }
        }
    }

    /// Site the per-site blocking choice applies to, or nil on the new tab page and non-web pages.
    var contentBlockingHost: String? {
        guard hasPage, !isReaderActive, let current = webView.url ?? url,
              ["http", "https"].contains(current.scheme?.lowercased() ?? "") else { return nil }
        return ContentBlockingSettings.hostKey(for: current)
    }

    /// Blocking on this Site: saves the choice for the host, swaps rule lists, and reloads.
    func setContentBlockingForSite(_ enabled: Bool) {
        guard let host = contentBlockingHost else { return }
        ContentBlocker.shared.setBlocking(enabled, forHost: host)
        applyContentBlocking(for: webView.url)
        if webView.url != nil {
            webView.reload()
        }
    }

    /// Go Back on the HTTPS-Only notice: stay on the page that was showing, or the new tab page.
    func leaveHTTPSFallback() {
        httpsFallback = nil
        if webView.backForwardList.currentItem == nil {
            hasPage = false
            title = "New tab"
            url = nil
        } else {
            refresh()
        }
    }

    /// Continue to Site on the HTTPS-Only notice: allow http for this host until the app closes.
    func continueOverHTTP() {
        guard let fallback = httpsFallback else { return }
        HTTPSOnlySession.exceptions.allow(fallback.host)
        load(fallback.url)
    }

    private func showHTTPSFallback(for httpURL: URL) {
        pendingHTTPSUpgrade = nil
        errorMessage = nil
        httpsFallback = HTTPSFallback(url: httpURL)
        url = httpURL
        title = httpURL.host ?? title
        hasPage = true
    }

    /// Main-frame GET loads that HTTPS-Only Mode may upgrade. Back and forward keep their history entry.
    private func isHTTPSOnlyCandidate(_ navigationAction: WKNavigationAction) -> Bool {
        guard HTTPSOnly.isEnabled, !isReaderActive,
              navigationAction.targetFrame?.isMainFrame == true,
              navigationAction.navigationType != .backForward else { return false }
        return (navigationAction.request.httpMethod ?? "GET").uppercased() == "GET"
    }

    /// Shows a restored tab's title and URL without loading it yet.
    func prepareRestore(from entry: TabSessionEntry) {
        guard TabSession.isRestorable(entry.url) else { return }
        pendingRestore = entry
        groupID = entry.groupID
        title = entry.title
        url = entry.url
        hasPage = true
    }

    /// Unloads the page to free memory while keeping the tab, its title, address, and history.
    /// Skips tabs that are private, still loading, playing media, or using the camera or microphone.
    func sleep() {
        // Popups keep their opener link only while loaded, so tabs opened by a page stay awake.
        guard hasWebView, !isPrivate, openerID == nil, hasPage, !isSleeping, pendingRestore == nil, !isReaderActive, !isLoading,
              httpsFallback == nil, !isPickingElement,
              let current = webView.url, TabSession.isRestorable(current),
              webView.cameraCaptureState == .none,
              webView.microphoneCaptureState == .none else { return }
        if previewImage == nil { capturePreview() }
        let stamp = lastActiveAt
        webView.requestMediaPlaybackState { [weak self] mediaState in
            Task { @MainActor in
                guard let self, mediaState != .playing else { return }
                // The person may have opened the tab while the media check was running.
                guard self.lastActiveAt == stamp else { return }
                self.finishSleeping(at: current)
            }
        }
    }

    private func finishSleeping(at current: URL) {
        guard pendingRestore == nil, !isSleeping, !isLoading, webView.url == current else { return }
        let state = webView.interactionState as? Data
        pendingRestore = TabSessionEntry(
            url: current,
            title: title,
            interactionState: (state?.count ?? 0) > TabSession.maxInteractionStateBytes ? nil : state,
            groupID: groupID
        )
        isSleeping = true
        webView.stopLoading()
        webView.load(URLRequest(url: URL(string: "about:blank")!))
    }

    /// Loads a restored tab the first time it is shown: back/forward state when available, else the URL.
    func restoreIfNeeded() {
        guard let entry = pendingRestore else { return }
        pendingRestore = nil
        isSleeping = false
        errorMessage = nil
        if let state = entry.interactionState {
            webView.interactionState = state
            // A woken tab still holds the blank page it slept on, so check the restored entry is a real page.
            if let restored = webView.backForwardList.currentItem?.url, restored.scheme?.lowercased() != "about" { return }
        }
        load(entry.url)
    }

    /// Plain description of this tab for the session snapshot. Private tabs are filtered out later.
    func sessionSource(isSelected: Bool) -> TabSession.Source {
        if let pendingRestore {
            return TabSession.Source(
                isPrivate: isPrivate,
                url: pendingRestore.url,
                title: pendingRestore.title,
                isSelected: isSelected,
                interactionState: pendingRestore.interactionState,
                groupID: isPrivate ? nil : groupID
            )
        }
        // Reader pages are local HTML, so save only the original URL for them.
        let state = (isPrivate || isReaderActive || !hasWebView) ? nil : webView.interactionState as? Data
        return TabSession.Source(
            isPrivate: isPrivate,
            url: hasPage ? url : nil,
            title: title,
            isSelected: isSelected,
            interactionState: state,
            groupID: isPrivate ? nil : groupID
        )
    }

    func backHistoryItems(limit: Int = 5) -> [HistoryListItem] {
        historyItems(direction: .back, limit: limit)
    }

    func forwardHistoryItems(limit: Int = 5) -> [HistoryListItem] {
        historyItems(direction: .forward, limit: limit)
    }

    func goToBackForwardItem(_ item: WKBackForwardListItem) {
        isReaderActive = false
        readerOriginalURL = nil
        showSnapshot(for: item.url)
        webView.go(to: item)
    }

    // MARK: Build 44 snapshots

    /// Covers the page with the cached picture of `url`, if there is one, until the page commits.
    func showSnapshot(for url: URL?) {
        guard !isPrivate, BrowsingPolish.snapshotsOn, let image = PageSnapshotCache.shared.image(for: url) else { return }
        transitionSnapshot = image
        clearTransitionSnapshot(after: 1.5)
    }

    /// Covers the page with this tab's last picture when it becomes the open tab. An awake tab clears it almost at
    /// once; a sleeping or restoring tab keeps it until its page commits.
    func showSwitchSnapshot() {
        guard !isPrivate, BrowsingPolish.snapshotsOn, hasPage, !isReaderActive, let image = previewImage else { return }
        transitionSnapshot = image
        let waiting = isSleeping || pendingRestore != nil
        clearTransitionSnapshot(after: waiting ? 2.0 : 0.15)
    }

    func clearTransitionSnapshot(after delay: Double = 0) {
        transitionSnapshotToken += 1
        let token = transitionSnapshotToken
        guard delay > 0 else {
            if transitionSnapshot != nil { transitionSnapshot = nil }
            return
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard let self, self.transitionSnapshotToken == token else { return }
            if self.transitionSnapshot != nil { self.transitionSnapshot = nil }
        }
    }

    func goToHistoryListItem(_ item: HistoryListItem, direction: HoldRevealKind) {
        let entries = historyEntries(direction: direction, limit: 5)
        let index = item.id - 1
        guard entries.indices.contains(index) else { return }
        switch entries[index] {
        case .newTab:
            showNewTabPage(rewind: true)
        case .currentPage:
            showParkedPage()
        case .web(let target):
            if direction == .forward { showParkedPage() }
            goToBackForwardItem(target)
        }
    }

    /// Lets go of everything this tab's web view holds so WebKit can free the page and its process (Burn It All).
    /// The tab is not used again afterwards.
    func tearDown() {
        if externalPrompt != nil {
            externalPrompt = nil
            gestureClock.didDismiss()
        }
        cancelOpenDialogs()
        guard hasWebView else {
            previewImage = nil
            transitionSnapshot = nil
            return
        }
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        let controller = webView.configuration.userContentController
        controller.removeAllScriptMessageHandlers()
        controller.removeAllUserScripts()
        webView.removeFromSuperview()
        previewImage = nil
        transitionSnapshot = nil
    }

    /// Shows a dialog for this tab and remembers it, so closing the tab can answer it.
    private func present(_ alert: UIAlertController, on host: UIViewController, gate: DialogGate) {
        openDialogs.removeAll { !$0.gate.isOpen }
        openDialogs.append((gate: gate, alert: alert))
        guard host.viewIfLoaded?.window != nil else {
            gate.deny()
            return
        }
        host.present(alert, animated: true)
        // If UIKit refused to show it, answer "no" now so the page is never left waiting. Once the dialog has been
        // answered or cancelled the gate is closed, so this does nothing.
        Task { @MainActor in
            if alert.presentingViewController == nil { gate.deny() }
        }
    }

    /// For a tab that is being closed: answers its open dialogs and stops listening to its page, so a page that keeps
    /// calling alert() after the tab is gone is answered by WebKit instead of shown. This web view only.
    func detachDialogs() {
        cancelOpenDialogs()
        guard hasWebView else { return }
        webView.uiDelegate = nil
    }

    /// Takes down any dialog this tab is showing and answers it "no", so WebKit is never left waiting.
    func cancelOpenDialogs() {
        let open = openDialogs
        openDialogs.removeAll()
        for item in open {
            item.gate.deny()
            item.alert.dismiss(animated: false)
        }
    }

    func capturePreview() {
        guard hasWebView, hasPage, !isLoading else { return }
        if let lastSnapshotAt, Date().timeIntervalSince(lastSnapshotAt) < 1.5 { return }
        lastSnapshotAt = Date()
        let config = WKSnapshotConfiguration()
        config.rect = webView.bounds
        webView.takeSnapshot(with: config) { [weak self] image, _ in
            Task { @MainActor in
                guard let self else { return }
                self.previewImage = image
                if let image { PageSnapshotCache.shared.store(image, for: self.url, isPrivate: self.isPrivate) }
            }
        }
    }

    func enterReaderMode(dark: Bool) {
        guard hasPage, !isReaderActive else { return }
        webView.evaluateJavaScript(ReaderMode.extractScript) { [weak self] result, error in
            Task { @MainActor in
                guard let self else { return }
                if error != nil {
                    self.errorMessage = ReaderMode.ExtractFailure.scriptError.userMessage
                    return
                }
                switch ReaderMode.parseResult(result) {
                case .failure(let failure):
                    self.errorMessage = failure.userMessage
                case .success(let article):
                    self.readerOriginalURL = self.webView.url
                    self.readerReturnOffset = self.webView.scrollView.contentOffset
                    self.readerArticle = article
                    self.readerThemeDark = dark
                    let html = ReaderMode.buildHTML(
                        title: article.title,
                        byline: article.byline,
                        site: article.site,
                        paragraphs: article.paragraphs,
                        dark: dark
                    )
                    self.isReaderActive = true
                    self.title = article.title
                    self.webView.loadHTMLString(html, baseURL: self.readerOriginalURL)
                }
            }
        }
    }

    /// Reads the page text (the same extraction Reader mode uses) and hands it to the speaker.
    func listen(using speaker: PageSpeaker) {
        guard hasPage, pendingRestore == nil else { return }
        webView.evaluateJavaScript(ReaderMode.extractScript) { [weak self] result, error in
            Task { @MainActor in
                guard let self else { return }
                if error != nil {
                    self.errorMessage = ReaderMode.ExtractFailure.scriptError.userMessage
                    return
                }
                switch ReaderMode.parseResult(result) {
                case .failure:
                    self.errorMessage = "There is no text on this page to read aloud."
                case .success(let article):
                    speaker.start(tabID: self.id, title: article.title, paragraphs: article.paragraphs.compactMap { $0["text"] })
                }
            }
        }
    }

    func reloadReader(settings: ReaderSettings = ReaderSettings.load()) {
        guard isReaderActive, let article = readerArticle else { return }
        settings.save()
        let html = ReaderMode.buildHTML(
            title: article.title,
            byline: article.byline,
            site: article.site,
            paragraphs: article.paragraphs,
            dark: readerThemeDark,
            settings: settings
        )
        webView.loadHTMLString(html, baseURL: readerOriginalURL)
    }

    func requestTranslation() {
        guard hasPage, !isReaderActive else { return }
        if isPageTranslated {
            revertTranslation()
            return
        }
        guard PageTranslation.isSupported else {
            translationMessage = "Translate Page needs iOS 18 or later."
            return
        }
        translationRequest += 1
    }

    func revertTranslation() {
        webView.evaluateJavaScript(PageTranslation.revertScript, completionHandler: nil)
        isPageTranslated = false
    }

    @available(iOS 18.0, *)
    func runTranslation(session: TranslationSession) async {
        let collected: [String] = await withCheckedContinuation { continuation in
            webView.evaluateJavaScript(PageTranslation.collectScript) { result, _ in
                continuation.resume(returning: PageTranslation.parseCollected(result))
            }
        }
        guard !collected.isEmpty else {
            translationMessage = "There is no text on this page to translate."
            return
        }
        do {
            var pairs: [(original: String, translated: String)] = []
            for text in collected {
                let response = try await session.translate(text)
                pairs.append((text, response.targetText))
            }
            let script = PageTranslation.applyScript(pairs: pairs)
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                webView.evaluateJavaScript(script) { _, _ in continuation.resume() }
            }
            isPageTranslated = true
        } catch {
            translationMessage = "This page could not be translated on this iPhone."
        }
    }

    func exitReaderMode() {
        guard isReaderActive else { return }
        isReaderActive = false
        readerArticle = nil
        readerOriginalURL = nil
        let offset = readerReturnOffset
        readerReturnOffset = nil
        // Going back returns to the article WebKit already has, including its scroll position.
        // Loading the address again would reload the page and jump to the top.
        guard webView.canGoBack else { return }
        webView.goBack()
        guard let offset else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !self.isReaderActive else { return }
            self.webView.scrollView.setContentOffset(offset, animated: false)
        }
    }

    func toggleReaderMode(dark: Bool) {
        if isReaderActive {
            exitReaderMode()
        } else {
            enterReaderMode(dark: dark)
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == ExternalLinks.gestureMessageName {
            // Only Zalla's script world can reach this handler. A page posting the same name is ignored.
            guard message.world == ExternalLinks.world, let kind = ExternalLinks.gestureKind(from: message.body) else { return }
            if let source = message.webView, source !== webView {
                onUserGesture?(source, kind)
            } else {
                gestureClock.note(kind)
            }
            return
        }
        if message.name == PageColor.messageName {
            if let info = PageInfo.from(message.body) {
                pageInfoHost = AppBanner.hostKey(webView.url?.host)
                if pageInfo != info { pageInfo = info }
                lastEdgeBackground = info.edgeBackground
                // A screen sample wins. A hidden black body, or any stylesheet color, must not paint
                // over it. Bing's sky is only about 0.03 luminance, so a threshold of 0.08 was letting
                // that black body replace the sky and then blocking the next sample.
                if pageColorSource != .pixels {
                    if let edge = PageColor.opaque(info.edgeBackground), edge.luminance >= 0.08 {
                        pageColorSource = .edge
                        applyPageColor(edge)
                    } else if let updated = PageColor.next(current: pageColor, info: info), updated.luminance >= 0.08 {
                        pageColorSource = .body
                        applyPageColor(updated)
                    }
                }
                logPageColor(event: "script", sampled: nil, sampleY: nil, afterUpdates: nil)
                scheduleVisibleEdge()
            }
            return
        }
        if message.name == VideoSaver.messageName {
            if let report = VideoSaver.report(from: message.body) {
                if videoCandidates != report.candidates { videoCandidates = report.candidates }
                if videoProtected != report.protectedMedia { videoProtected = report.protectedMedia }
            }
            return
        }
        if message.name == TrackerBlockWatch.messageName {
            considerTrackerBlock(message.body)
            return
        }
        if message.name == CookieBannerDismiss.messageName {
            if !isPrivate {
                PrivacyReport.record(.cookieBannerDismissed, host: webView.url?.host)
                considerReviewPrompt()
            }
            return
        }
        // Build 39: only a real, still hold on an image, never while the page scrolls or a sheet is already up.
        guard message.name == ImageHold.messageName,
              ImageHold.trusts(isMainFrame: message.frameInfo.isMainFrame, fromZallaWorld: message.world == ImageHold.world),
              let report = ImageHold.Report(body: message.body) else { return }
        let scrolling = webView.scrollView.isDragging || webView.scrollView.isDecelerating
        guard ImageHold.accepts(report, scrolling: scrolling, sheetShowing: isImageExportShowing?() ?? false),
              let imageURL = URL(string: report.src),
              ["http", "https", "data"].contains(imageURL.scheme?.lowercased() ?? "") else { return }
        Task { await prepareImageExport(from: imageURL) }
    }

    /// Build 40: fetches the image with this tab's own cookies and the user's proxy, in a session that keeps nothing.
    /// A private tab's cookies never meet a normal tab's, and nothing lands in a shared cache or cookie jar.
    private func prepareImageExport(from imageURL: URL) async {
        if imageURL.scheme?.lowercased() == "data" {
            if let data = try? Data(contentsOf: imageURL) {
                onImageExport?(ImageExportRequest(sourceURL: imageURL, data: data))
            } else {
                errorMessage = "Could not load that image for export."
            }
            return
        }
        let cookies = await webView.configuration.websiteDataStore.httpCookieStore.allCookies()
        let session = ShieldRuntime.pageRequestSession(cookies: cookies)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: imageURL)
        if let page = webView.url, ["http", "https"].contains(page.scheme?.lowercased() ?? ""), !PrivacyShield.trimReferrer() {
            request.setValue(page.absoluteString, forHTTPHeaderField: "Referer")
        }
        do {
            let (data, _) = try await session.data(for: request)
            onImageExport?(ImageExportRequest(sourceURL: imageURL, data: data))
        } catch {
            errorMessage = "Could not load that image for export."
        }
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        errorMessage = nil
        pageError = nil
        httpsFallback = nil
        if !isReaderActive {
            readerAvailable = false
        }
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        isShowingPDF = lastResponseWasPDF || webView.url?.pathExtension.lowercased() == "pdf"
        lastResponseWasPDF = false
        // Count an upgrade only once the secure page has actually loaded, never when it was merely attempted.
        if let upgraded = pendingHTTPSUpgrade, !isPrivate,
           webView.url?.scheme?.lowercased() == "https",
           PrivacyReport.siteKey(webView.url?.host) == PrivacyReport.siteKey(upgraded.host) {
            PrivacyReport.record(.httpsUpgrade, host: webView.url?.host)
            considerReviewPrompt()
        }
        pendingHTTPSUpgrade = nil
        lastStrippedSource = nil
        stripCount = 0
        trackerTally = TrackerBlockTally()
        applyStoredPageZoom()
        easePageIn()
        if transitionSnapshot != nil { clearTransitionSnapshot(after: 0.12) }
        // A new page reports its own videos. Nothing from the last page carries over.
        if !videoCandidates.isEmpty { videoCandidates = [] }
        if videoProtected { videoProtected = false }
        // A new site does not inherit the last site's banner. The page script reads its own on load.
        if pageInfoHost != AppBanner.hostKey(webView.url?.host) {
            pageInfo = nil
            pageInfoHost = nil
            pageColorSource = .none
        }
    }

    /// A page that commits eases in from just under full opacity instead of swapping in hard. The web view's frame is
    /// never touched, and Reduce Motion skips it.
    private func easePageIn() {
        guard let spec = MotionSpec.spec(for: .page, reduceMotion: UIAccessibility.isReduceMotionEnabled) else { return }
        webView.alpha = CGFloat(MotionSpec.pageStartAlpha)
        UIView.animate(withDuration: spec.time, delay: 0, options: [.allowUserInteraction, .curveEaseOut]) {
            self.webView.alpha = 1
        }
    }

    /// The injected color script misses some live sites. Read the page's own background directly so the
    /// gap behind the clock matches the page instead of the dark system canvas.
    func refreshPageCanvas() {
        guard hasPage, let url, ["http", "https"].contains(url.scheme ?? "") else { return }
        guard pageColorSource != .pixels && pageColorSource != .edge else { return }
        webView.evaluateJavaScript(PageColor.canvasProbe) { [weak self] result, _ in
            guard let text = result as? String, let color = PageColor.opaque(text) else { return }
            Task { @MainActor in
                guard let self else { return }
                guard self.pageColorSource != .pixels && self.pageColorSource != .edge else { return }
                self.pageColorSource = .body
                self.applyPageColor(color)
            }
        }
    }

    private var visibleEdgeWork: DispatchWorkItem?
    private var visibleEdgeToken = 0
    /// Last stylesheet edge string, kept so the scroll sample log can show it.
    private var lastEdgeBackground: String?

    /// Waits for a scroll to settle, then reads the pixels under the clock again.
    /// Called from the page script and from the web view's scroll delegate.
    /// Settle reads wait for the new frame, so a Bing homepage that has scrolled from its hero to a white
    /// feed updates the clock contrast instead of keeping the hero color.
    func scheduleVisibleEdge(afterScreenUpdates: Bool = false) {
        visibleEdgeWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.refreshVisibleEdge(afterScreenUpdates: afterScreenUpdates) }
        visibleEdgeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    /// Ask for a rating only after a helpful moment, and only when this tab is a quiet, ordinary page.
    func considerReviewPrompt() {
        ReviewPrompt.considerAsking(
            isPrivate: isPrivate,
            hasPageError: pageError != nil || errorMessage != nil || httpsFallback != nil
        )
    }

    /// Reads the pixels of the page just under the clock and paints the gap that color.
    /// The sample is authoritative after load and after every scroll. A stylesheet color cannot block it.
    /// Settle reads pass `afterScreenUpdates` true so the sample is the page now under the clock,
    /// not the hero that was there before the scroll.
    func refreshVisibleEdge(afterScreenUpdates: Bool = false) {
        guard hasPage, webView.bounds.width > 2, webView.bounds.height > 16 else { return }
        let safeTop = webView.safeAreaInsets.top
        let insetTop = webView.scrollView.adjustedContentInset.top
        // y = 0 of the web view is the inset gutter, painted with the previous page color, whenever
        // the scroll inset is taller than the safe area already outside the view. The page itself
        // starts at the bottom of that gutter.
        let sampleY = PageColor.visibleEdgeSampleY(
            insetTop: insetTop,
            safeAreaTop: safeTop,
            viewHeight: webView.bounds.height
        )
        visibleEdgeToken += 1
        let token = visibleEdgeToken
        let pageURL = webView.url
        let config = WKSnapshotConfiguration()
        config.rect = CGRect(x: 0, y: sampleY, width: webView.bounds.width, height: 8)
        config.afterScreenUpdates = afterScreenUpdates
        logPageColor(event: "snapshot-request", sampled: nil, sampleY: sampleY, afterUpdates: afterScreenUpdates)
        webView.takeSnapshot(with: config) { [weak self] image, _ in
            guard let image, let color = PageColor.averageColor(of: image) else { return }
            Task { @MainActor in
                guard let self, self.webView.url == pageURL, self.visibleEdgeToken == token else { return }
                self.pageColorSource = .pixels
                self.applyPageColor(color)
                self.logPageColor(event: "snapshot", sampled: color, sampleY: sampleY, afterUpdates: afterScreenUpdates)
            }
        }
    }

    private func logPageColor(event: String, sampled: PageRGB?, sampleY: CGFloat?, afterUpdates: Bool?) {
        let color = pageColor.map(Self.rgbText) ?? "nil"
        let sampledText = sampled.map(Self.rgbText) ?? "-"
        let edge = lastEdgeBackground ?? "-"
        let host = webView.url?.host ?? "-"
        let y = sampleY.map { String(format: "%.1f", $0) } ?? "-"
        let updates = afterUpdates.map { $0 ? "true" : "false" } ?? "-"
        print("ZALLA PAGECOLOR event=\(event) host=\(host) source=\(pageColorSource) color=\(color) edge=\(edge) safeTop=\(String(format: "%.1f", webView.safeAreaInsets.top)) insetTop=\(String(format: "%.1f", webView.scrollView.adjustedContentInset.top)) offsetY=\(String(format: "%.1f", webView.scrollView.contentOffset.y)) bounds=\(String(format: "%.0fx%.0f", webView.bounds.width, webView.bounds.height)) sampleY=\(y) afterUpdates=\(updates) sampled=\(sampledText)")
    }

    private static func rgbText(_ color: PageRGB) -> String {
        let red = Int((color.red * 255).rounded())
        let green = Int((color.green * 255).rounded())
        let blue = Int((color.blue * 255).rounded())
        return "\(red),\(green),\(blue)"
    }

    private func applyPageColor(_ color: PageRGB) {
        guard PageColor.differs(color, pageColor) else { return }
        pageColorIsDark = PageColor.isDark(color, previous: pageColorIsDark)
        pageColor = color
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        endPullRefresh()
        refreshPageCanvas()
        // Brave paints the metrics toast after load. The injected observer keeps it hidden after this pass.
        BraveSearchNotice.apply(to: webView)
        applyForceDarkNow()
        isPageTranslated = false
        for delay in [0.4, 1.1, 2.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.refreshVisibleEdge(afterScreenUpdates: true)
            }
        }
        // The blank page a sleeping tab shows is not worth a preview, a history entry, or a session save.
        guard pendingRestore == nil else { return }
        refresh()
        if !isReaderActive {
            readerAvailable = hasPage
            capturePreview()
        }
        if !isPrivate { onSessionChange?() }
        guard !isPrivate, !isReaderActive, let url, ["http", "https"].contains(url.scheme ?? "") else { return }
        ReviewPrompt.notePage()
        onVisit?(SavedPage(title: title, url: url))
        // Build 48: read the page's own icon links. Regular tabs only.
        let pageURL = url
        if FaviconSettings.isEnabled() {
            webView.evaluateJavaScript(FaviconPicker.script) { result, _ in
                let raw = result as? [[String: Any]] ?? []
                let links = raw.map { $0.compactMapValues { $0 as? String } }
                Task { @MainActor in FaviconStore.shared.update(pageURL: pageURL, links: links) }
            }
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        clearTransitionSnapshot()
        endPullRefresh()
        if let original = pendingHTTPSUpgrade {
            if HTTPSOnly.isUpgradeFailure(error) {
                showHTTPSFallback(for: original)
                return
            }
            // A cancelled or replaced load keeps the pending upgrade; any other failure ends it.
            if HTTPSOnly.isInterruption(error) { return }
            pendingHTTPSUpgrade = nil
        }
        if httpsFallback != nil { return }
        show(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        clearTransitionSnapshot()
        endPullRefresh()
        show(error)
    }

    private func show(_ error: Error) {
        // Build 39: cancels, policy interruptions ("Frame load interrupted"), and anything that is not a real network
        // failure stay quiet. WebKit only reports main frame navigations here, so subframe trouble never shows.
        guard FriendlyErrorKind.shouldShow(error) else { return }
        if ResumeRetry.shouldRetry(error, now: Date(), until: resumeRetryUntil, alreadyRetried: resumeRetried) {
            resumeRetried = true
            let target = FriendlyError(error: error, fallbackURL: webView.url ?? url).failedURL
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: ResumeRetry.delayNanoseconds)
                guard let self else { return }
                if let target, ["http", "https"].contains(target.scheme?.lowercased() ?? "") {
                    self.load(target)
                } else {
                    self.webView.reload()
                }
            }
            return
        }
        let friendly = FriendlyError(error: error, fallbackURL: webView.url ?? url)
        // Only a real network failure gets the full page. Odd errors keep the small banner.
        if friendly.kind != .other {
            pageError = friendly
            errorMessage = nil
        } else {
            errorMessage = error.localizedDescription
        }
    }

    func dismissError() {
        errorMessage = nil
        pageError = nil
    }

    /// Tries the failed address again.
    func retryFailedPage() {
        let target = pageError?.failedURL ?? webView.url ?? url
        pageError = nil
        errorMessage = nil
        if let target, ["http", "https"].contains(target.scheme?.lowercased() ?? "") {
            load(target)
        } else {
            webView.reload()
        }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // Build 39: iOS often ends a page's process while Zalla is in the background. Reloading right then runs into
        // a suspended network and ends on an error page. Instead, wait until the tab is shown again, and reload
        // quietly either way: the page simply comes back.
        errorMessage = nil
        pageError = nil
        guard hasPage, !isSleeping else { return }
        if UIApplication.shared.applicationState == .active {
            reloadAfterTermination()
        } else {
            reloadWhenShown = true
        }
    }

    /// Reloads a page whose process iOS ended while Zalla was away. Called when the tab is shown or Zalla returns.
    func reloadIfTerminated() {
        guard reloadWhenShown, UIApplication.shared.applicationState == .active else { return }
        reloadAfterTermination()
    }

    private func reloadAfterTermination() {
        reloadWhenShown = false
        let restoreURL = url ?? webView.url ?? webView.backForwardList.currentItem?.url
        if let restoreURL, ["http", "https"].contains(restoreURL.scheme?.lowercased() ?? "") {
            webView.load(URLRequest(url: restoreURL))
        } else {
            webView.reload()
        }
    }

    /// Starts the short window after returning to Zalla in which a network hiccup is retried once, quietly.
    func noteResumed() {
        resumeRetryUntil = Date().addingTimeInterval(ResumeRetry.window)
        resumeRetried = false
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 preferences: WKWebpagePreferences,
                 decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void) {
        if navigationAction.targetFrame?.isMainFrame ?? true, let target = navigationAction.request.url,
           ["http", "https"].contains(target.scheme?.lowercased() ?? "") {
            let remembered = remembersDesktop(for: target)
            if remembered != prefersDesktopSite { prefersDesktopSite = remembered }
        }
        preferences.preferredContentMode = prefersDesktopSite ? .desktop : .recommended
        decidePolicy(for: navigationAction, webView: webView) { policy in
            decisionHandler(policy, preferences)
        }
    }

    private func decidePolicy(for navigationAction: WKNavigationAction, webView: WKWebView,
                              decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
        // Going back or forward (including the edge swipe) leaves reader mode, so the address bar and history follow the page again.
        if isReaderActive, navigationAction.navigationType == .backForward {
            isReaderActive = false
            readerOriginalURL = nil
        }
        let context = externalContext(for: navigationAction, url: url)
        resolve(ExternalLinks.decision(for: context), context: context, navigationAction: navigationAction,
                webView: webView, decisionHandler: decisionHandler)
    }

    /// Build 50: phone, mail, maps, the App Store, and other apps. A tap counts, including a script that runs
    /// right after it (Google's Call button) and a link that asks for a new window. A page on its own does not.
    private func externalContext(for navigationAction: WKNavigationAction, url: URL) -> ExternalLinkContext {
        ExternalLinkContext(
            url: url,
            currentURL: webView.url,
            activation: ExternalLinks.activation(for: navigationAction.navigationType),
            gestureFresh: gestureClock.isFresh(),
            gestureSettled: false,
            wantsDownload: navigationAction.shouldPerformDownload,
            isMainFrame: navigationAction.targetFrame?.isMainFrame ?? true,
            hasTargetFrame: navigationAction.targetFrame != nil,
            sourceIsMainFrame: navigationAction.sourceFrame.isMainFrame,
            targetIsMainFrame: navigationAction.targetFrame?.isMainFrame ?? false,
            method: navigationAction.request.httpMethod ?? "GET",
            promptAllowed: gestureClock.allowsPrompt()
        )
    }

    private func resolve(_ decision: ExternalLinkDecision, context: ExternalLinkContext,
                         navigationAction: WKNavigationAction, webView: WKWebView,
                         decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        switch decision {
        case .wait:
            // The tap note and this navigation are posted together. Look again once the note has had a chance to land.
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: ExternalLinks.gestureGraceNanoseconds)
                guard let self else { decisionHandler(.cancel); return }
                var retry = context
                retry.gestureFresh = self.gestureClock.isFresh()
                retry.gestureSettled = true
                retry.promptAllowed = self.gestureClock.allowsPrompt()
                self.resolve(ExternalLinks.decision(for: retry), context: retry, navigationAction: navigationAction,
                             webView: webView, decisionHandler: decisionHandler)
            }
        case .cancel:
            decisionHandler(.cancel)
        case .download:
            pendingDownloadURL = context.url
            decisionHandler(.download)
        case .prompt(let prompt):
            offerExternal(prompt)
            decisionHandler(.cancel)
        case .load(let fallback):
            decisionHandler(.cancel)
            load(fallback)
        case .allow:
            let scheme = context.url.scheme?.lowercased() ?? ""
            if scheme == "javascript" || scheme == "applewebdata" || scheme == "blob" || scheme == "data" {
                decisionHandler(.allow)
                return
            }
            allowWebNavigation(context.url, navigationAction: navigationAction, webView: webView, decisionHandler: decisionHandler)
        }
    }

    /// http, https, and about. Same-page anchors jump. Tracking tags and HTTPS-Only Mode still apply to real loads.
    private func allowWebNavigation(_ url: URL, navigationAction: WKNavigationAction, webView: WKWebView,
                                    decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let scheme = url.scheme?.lowercased() ?? ""
        if ExternalLinks.isSameDocument(
            from: webView.url, to: url, method: navigationAction.request.httpMethod ?? "GET",
            hasTargetFrame: navigationAction.targetFrame != nil
        ) {
            decisionHandler(.allow)
            return
        }
        if PrivacyShield.stripLinks(), scheme != "about",
           navigationAction.targetFrame?.isMainFrame == true,
           navigationAction.navigationType == .linkActivated || navigationAction.navigationType == .other,
           (navigationAction.request.httpMethod ?? "GET").uppercased() == "GET",
           lastStrippedSource != url,
           stripCount < 3,
           let cleanURL = TrackingParameters.cleaned(url) {
            // Load the same page without tracking tags. If a site sends the tags straight back,
            // the second time is let through so it cannot loop.
            lastStrippedSource = url
            stripCount += 1
            if !isPrivate {
                PrivacyReport.record(.linkCleaned, host: cleanURL.host)
                considerReviewPrompt()
            }
            decisionHandler(.cancel)
            webView.load(URLRequest(url: cleanURL))
            return
        }
        if scheme == "http", let original = pendingHTTPSUpgrade,
           navigationAction.navigationType == .other,
           isHTTPSOnlyCandidate(navigationAction),
           original.host?.lowercased() == url.host?.lowercased() {
            // The https page sent us back to http for the same site, so it has no working secure version.
            decisionHandler(.cancel)
            showHTTPSFallback(for: original)
            return
        }
        if scheme == "http", isHTTPSOnlyCandidate(navigationAction),
           let secureURL = HTTPSOnly.upgradedURL(for: url, exceptions: HTTPSOnlySession.exceptions) {
            decisionHandler(.cancel)
            pendingHTTPSUpgrade = url
            webView.load(URLRequest(url: secureURL))
            return
        }
        if navigationAction.targetFrame == nil, onOpenWindow == nil {
            decisionHandler(.cancel)
            webView.load(navigationAction.request)
        } else {
            if navigationAction.targetFrame?.isMainFrame == true {
                applyContentBlocking(for: url)
                applyPageScripts(for: url)
            }
            // New-window actions are allowed so WebKit asks createWebViewWith for a child tab.
            decisionHandler(.allow)
        }
    }

    /// Shows the prompt once. A second attempt from the same tap, or one that arrives with no tap, is dropped.
    private func offerExternal(_ prompt: ExternalLinkPrompt) {
        guard gestureClock.allowsPrompt(), gestureClock.isFresh() else { return }
        gestureClock.didShow()
        externalPrompt = prompt
    }

    /// The person chose Open or Call. `prompt` is passed in because the dialog may already have cleared the
    /// published one by the time the button runs. Hands the address to iOS.
    func openExternalPrompt(_ prompt: ExternalLinkPrompt?) {
        guard let prompt else { return }
        if externalPrompt != nil {
            externalPrompt = nil
            gestureClock.didDismiss()
        }
        UIApplication.shared.open(prompt.url, options: [:]) { [weak self] accepted in
            guard !accepted else { return }
            Task { @MainActor in
                self?.showToast("Couldn't open that app.")
            }
        }
    }

    /// Cancel, or the dialog went away. Further prompts wait for a new click.
    func dismissExternalPrompt() {
        guard externalPrompt != nil else { return }
        externalPrompt = nil
        gestureClock.didDismiss()
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        let response = navigationResponse.response
        if navigationResponse.isForMainFrame { lastResponseWasPDF = false }
        if DownloadsStore.isInlinePDF(response: response) {
            // Build 49: WebKit draws PDFs itself. Show it in the tab, with Download and Edit PDF on top.
            if navigationResponse.isForMainFrame { lastResponseWasPDF = true }
            decisionHandler(.allow)
            return
        }
        if navigationResponse.canShowMIMEType == false || DownloadsStore.isLikelyDownload(response: response) {
            pendingDownloadResponse = response
            pendingDownloadURL = response.url ?? url
            decisionHandler(.download)
            // The page stays as it was, so make sure the loading bar doesn't hang on a load that became a download.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.settleAfterDownload() }
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        let response = pendingDownloadResponse ?? navigationResponse.response
        let source = pendingDownloadURL ?? response.url ?? URL(string: "about:blank")!
        pendingDownloadResponse = nil
        pendingDownloadURL = nil
        onDownloadDecision?(self, download, response, source)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        // Covers blob: and JS-triggered downloads that become WKDownload via the action path.
        let source = navigationAction.request.url
            ?? pendingDownloadURL
            ?? URL(string: "blob:download")!
        let response = pendingDownloadResponse
            ?? URLResponse(url: source, mimeType: "application/octet-stream", expectedContentLength: -1, textEncodingName: nil)
        pendingDownloadResponse = nil
        pendingDownloadURL = nil
        onDownloadDecision?(self, download, response, source)
    }

    func findOnPage() {
        webView.findInteraction?.presentFindNavigator(showingReplace: false)
    }

    private func hostController() -> UIViewController? {
        var responder: UIResponder? = webView
        var found: UIViewController?
        while let current = responder {
            if let controller = current as? UIViewController { found = controller; break }
            responder = current.next
        }
        guard var host = found ?? webView.window?.rootViewController else { return nil }
        // Present above any sheet that is already showing, or the alert would silently fail.
        while let presented = host.presentedViewController, !presented.isBeingDismissed {
            host = presented
        }
        return host
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        // window.open and target=_blank. App links stay in this tab's prompt and do not open a blank one.
        guard let url = navigationAction.request.url else { return nil }
        var context = externalContext(for: navigationAction, url: url)
        context.hasTargetFrame = false
        context.isMainFrame = true
        switch ExternalLinks.decision(for: context) {
        case .allow:
            return openNewWindow(url, request: navigationAction.request, configuration: configuration, webView: webView)
        case .download:
            // A file asked for from window.open. The child tab turns it into a download, same as a normal link.
            return openNewWindow(url, request: navigationAction.request, configuration: configuration, webView: webView)
        case .prompt(let prompt):
            offerExternal(prompt)
            return nil
        case .load(let fallback):
            load(fallback)
            return nil
        case .wait:
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: ExternalLinks.gestureGraceNanoseconds)
                guard let self else { return }
                var retry = context
                retry.gestureFresh = self.gestureClock.isFresh()
                retry.gestureSettled = true
                retry.promptAllowed = self.gestureClock.allowsPrompt()
                switch ExternalLinks.decision(for: retry) {
                case .prompt(let prompt):
                    self.offerExternal(prompt)
                case .load(let fallback):
                    self.load(fallback)
                case .allow:
                    let scheme = url.scheme?.lowercased() ?? ""
                    if ["http", "https", "about"].contains(scheme) {
                        self.webView.load(URLRequest(url: url))
                    }
                default:
                    break
                }
            }
            return nil
        case .cancel:
            return nil
        }
    }

    /// A real page or about:blank gets a child tab. Anything else is not a new window.
    private func openNewWindow(_ url: URL, request: URLRequest, configuration: WKWebViewConfiguration,
                               webView: WKWebView) -> WKWebView? {
        let scheme = url.scheme?.lowercased() ?? ""
        guard ["http", "https", "about", "blob", "data"].contains(scheme) else { return nil }
        if let child = onOpenWindow?(self, configuration) {
            child.gestureClock = gestureClock
            return child.webView
        }
        if ["http", "https"].contains(scheme) {
            webView.load(request)
        }
        return nil
    }

    func webViewDidClose(_ webView: WKWebView) {
        onCloseWindow?(self)
    }

    /// Camera and microphone requests: ask per site with Allow / Don't Allow, and remember the
    /// answer for this app session only. iOS shows its own one-time system prompt after Allow.
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        let kind: MediaCaptureKind
        switch type {
        case .camera: kind = .camera
        case .microphone: kind = .microphone
        case .cameraAndMicrophone: kind = .cameraAndMicrophone
        @unknown default: kind = .cameraAndMicrophone
        }
        let site = MediaCapturePrompt.siteLabel(scheme: origin.protocol, host: origin.host, port: origin.port)
        let privateTab = isPrivate
        if let remembered = MediaPermissionSession.memory.decision(site: site, kind: kind, isPrivate: privateTab) {
            decisionHandler(remembered ? .grant : .deny)
            return
        }
        guard let host = hostController() else { decisionHandler(.deny); return }
        let gate = DialogGate(deny: { decisionHandler(.deny) })
        let alert = UIAlertController(
            title: MediaCapturePrompt.title(site: site, kind: kind),
            message: MediaCapturePrompt.message,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: MediaCapturePrompt.denyTitle, style: .cancel) { _ in
            gate.answer {
                MediaPermissionSession.memory.remember(false, site: site, kind: kind, isPrivate: privateTab)
                decisionHandler(.deny)
            }
        })
        alert.addAction(UIAlertAction(title: MediaCapturePrompt.allowTitle, style: .default) { _ in
            gate.answer {
                MediaPermissionSession.memory.remember(true, site: site, kind: kind, isPrivate: privateTab)
                decisionHandler(.grant)
            }
        })
        present(alert, on: host, gate: gate)
    }

    /// Website location (iOS 27 and later, where WebKit offers this as public API). WebKit asks iOS for location
    /// access first, then asks here. Never and remembered answers resolve without a prompt, a private tab always
    /// asks and remembers nothing, and Allow or Don't Allow is remembered per site otherwise. On earlier iOS
    /// versions WebKit shows its own prompt, and Never and Don't Allow are enforced by a script in the page.
    @available(iOS 27.0, *)
    @objc(webView:requestGeolocationPermissionForOrigin:initiatedByFrame:decisionHandler:)
    func webView(_ webView: WKWebView, requestGeolocationPermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        let siteKey = LocationSettings.siteKey(forHost: origin.host)
        let privateTab = isPrivate
        let remembered = siteKey.flatMap { LocationSettings.answer(forHost: $0) }
        switch WebsiteLocation.verdict(mode: WebsiteLocation.mode(), isPrivate: privateTab, remembered: remembered) {
        case .allow:
            decisionHandler(.grant)
            return
        case .deny:
            decisionHandler(.deny)
            return
        case .ask:
            break
        }
        guard let host = hostController() else { decisionHandler(.deny); return }
        let site = MediaCapturePrompt.siteLabel(scheme: origin.protocol, host: origin.host, port: origin.port)
        let gate = DialogGate(deny: { decisionHandler(.deny) })
        let alert = UIAlertController(
            title: WebsiteLocation.Copy.title(site: site),
            message: WebsiteLocation.Copy.message(isPrivate: privateTab),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: WebsiteLocation.Copy.denyTitle, style: .cancel) { _ in
            gate.answer {
                if let siteKey { LocationSettings.remember(false, host: siteKey, isPrivate: privateTab) }
                decisionHandler(.deny)
            }
        })
        alert.addAction(UIAlertAction(title: WebsiteLocation.Copy.allowTitle, style: .default) { _ in
            gate.answer {
                if let siteKey { LocationSettings.remember(true, host: siteKey, isPrivate: privateTab) }
                decisionHandler(.grant)
            }
        })
        present(alert, on: host, gate: gate)
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        guard let host = hostController() else { completionHandler(); return }
        let gate = DialogGate(deny: { completionHandler() })
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in gate.answer { completionHandler() } })
        present(alert, on: host, gate: gate)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        guard let host = hostController() else { completionHandler(false); return }
        let gate = DialogGate(deny: { completionHandler(false) })
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in gate.answer { completionHandler(false) } })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in gate.answer { completionHandler(true) } })
        present(alert, on: host, gate: gate)
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (String?) -> Void) {
        guard let host = hostController() else { completionHandler(nil); return }
        let gate = DialogGate(deny: { completionHandler(nil) })
        let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        alert.addTextField { $0.text = defaultText }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in gate.answer { completionHandler(nil) } })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak alert] _ in
            let text = alert?.textFields?.first?.text
            gate.answer { completionHandler(text) }
        })
        present(alert, on: host, gate: gate)
    }

    func webView(_ webView: WKWebView,
                 contextMenuConfigurationForElement elementInfo: WKContextMenuElementInfo,
                 completionHandler: @escaping (UIContextMenuConfiguration?) -> Void) {
        if let link = elementInfo.linkURL {
            let ext = link.pathExtension.lowercased()
            if ["png", "jpg", "jpeg", "gif", "webp", "heic", "tif", "tiff", "bmp"].contains(ext) {
                completionHandler(UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in
                    let export = UIAction(title: "Export image as...", image: UIImage(systemName: "square.and.arrow.up")) { [weak self] _ in
                        Task { await self?.prepareImageExport(from: link) }
                    }
                    return UIMenu(title: "", children: [export])
                })
                return
            }
            if HomeShortcuts.normalizedURLString(link.absoluteString) != nil {
                // Keep WebKit's own link actions and add ours after them.
                completionHandler(UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] suggested in
                    let add = UIAction(title: "Add to Dashboard", image: UIImage(systemName: "plus.square.on.square")) { _ in
                        Task { @MainActor in self?.addToDashboard(link) }
                    }
                    let extra = UIMenu(title: "", options: .displayInline, children: [add])
                    var elements: [UIMenuElement] = suggested
                    elements.append(extra)
                    return UIMenu(title: "", children: elements)
                })
                return
            }
        }
        completionHandler(nil)
    }

    /// Adds a link from the page to the new tab shortcuts.
    func addToDashboard(_ link: URL) {
        guard let normalized = HomeShortcuts.normalizedURLString(link.absoluteString) else { return }
        let known = PopularSites.site(forHost: link.host)
        let title = known?.name ?? AddressDisplay.friendlyHost(from: link) ?? link.absoluteString
        let shortcut = HomeShortcut(title: title, urlString: normalized, symbolName: known?.symbolName ?? "globe")
        let added = HomeShortcuts.add(shortcut)
        if added, let url = shortcut.url {
            FaviconStore.shared.fetchAddedSite(url)
        }
        showToast(added ? "Added to your dashboard." : "Already on your dashboard, or it is full.")
    }

    /// Sites this page reached out to besides its own, measured by the page itself after blocking.
    /// Requests the content blocker stopped never show up here, so the real number of attempts is higher.
    func thirdPartyHostsOnPage() async -> [String] {
        guard hasPage, let pageHost = webView.url?.host else { return [] }
        let script = "JSON.stringify(performance.getEntriesByType('resource').map(function(e){return e.name;}).slice(0, 800))"
        do {
            let value = try await webView.evaluateJavaScript(script)
            guard let text = value as? String, let data = text.data(using: .utf8),
                  let names = try? JSONDecoder().decode([String].self, from: data) else { return [] }
            return PrivacyReport.thirdPartyHosts(pageHost: pageHost, resourceURLs: names)
        } catch {
            return []
        }
    }

    /// Reload or stop, from any reload button.
    func reloadOrStop() {
        if isLoading {
            webView.stopLoading()
        } else {
            reloadForUser()
        }
    }

    /// The reload the person asked for. Bumping the pulse is what plays a theme pack transition.
    private func reloadForUser() {
        refreshPulse += 1
        webView.reload()
    }

    /// Turns pull to refresh on or off for this tab. The system refresh control only reacts to an overscroll at the
    /// very top of the page, so it does not compete with scrolling, the edge swipes, or the toolbar gestures.
    func setPullToRefresh(_ enabled: Bool) {
        if enabled {
            guard pullRefreshControl == nil else { return }
            _ = KeyboardVisibility.shared
            let control = UIRefreshControl()
            control.addTarget(self, action: #selector(pullToRefreshTriggered), for: .valueChanged)
            webView.scrollView.refreshControl = control
            pullRefreshControl = control
        } else {
            pullRefreshPending = false
            pullRefreshControl?.endRefreshing()
            webView.scrollView.refreshControl = nil
            pullRefreshControl = nil
        }
    }

    @objc private func pullToRefreshTriggered() {
        guard !isReaderActive,
              PullToRefresh.shouldReload(
                enabled: PullToRefresh.isEnabled,
                keyboardVisible: KeyboardVisibility.shared.isVisible,
                hasPage: hasPage
              ) else {
            pullRefreshControl?.endRefreshing()
            return
        }
        BrowsingHaptic.play(.pullToRefresh)
        pullRefreshPending = true
        reloadForUser()
        // A page that never reports back must not leave the spinner turning.
        pullRefreshToken += 1
        let token = pullRefreshToken
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(PullToRefresh.giveUpAfter * 1_000_000_000))
            if let self, self.pullRefreshToken == token { self.endPullRefresh() }
        }
    }

    private func endPullRefresh() {
        pullRefreshPending = false
        if pullRefreshControl?.isRefreshing == true { pullRefreshControl?.endRefreshing() }
    }

    /// Applies the Settings toggle for edge swipes to this tab.
    func setSwipeNavigation(_ enabled: Bool) {
        EdgeNavigation.install(on: webView, enabled: enabled)
    }

    /// Saves a video file the page offers, through the same download manager as any other download. A stream is only
    /// checked and explained for now. Protected video is never saved.
    func saveVideo(_ candidate: VideoSaver.Candidate) {
        switch candidate.kind {
        case .file:
            guard let handler = onDownloadDecision else { return }
            let url = candidate.url
            webView.startDownload(using: URLRequest(url: url)) { [weak self] download in
                guard let self else { return }
                let response = URLResponse(url: url, mimeType: nil, expectedContentLength: -1, textEncodingName: nil)
                handler(self, download, response, url)
            }
            showToast(VideoSaver.savingMessage)
        case .hls:
            explainStream(candidate)
        case .unsupported:
            showToast(VideoSaver.noVideoMessage)
        }
    }

    /// Reads the playlist once, because the person asked, to tell them why a stream cannot be saved yet.
    private func explainStream(_ candidate: VideoSaver.Candidate) {
        var draft = URLRequest(url: candidate.url)
        draft.timeoutInterval = 10
        let request = draft
        Task { @MainActor [weak self] in
            var text: String?
            do {
                let (data, _) = try await URLSession(configuration: .ephemeral).data(for: request)
                if data.count <= 2_000_000 { text = String(data: data, encoding: .utf8) }
            } catch {
                text = nil
            }
            self?.showToast(VideoSaver.message(forStream: text.flatMap(VideoSaver.parseHLS)))
        }
    }

    func showToast(_ message: String) {
        toast = message
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if self?.toast == message { self?.toast = nil }
        }
    }
}


/// Build 43: the loading value for one tab. Views that draw a loading line observe this instead of the whole tab.
final class LoadProgress: ObservableObject {
    @Published private(set) var value = 0.0

    func update(_ newValue: Double) {
        let next = LoadProgress.published(current: value, incoming: newValue)
        if next != value { value = next }
    }

    /// Small steps are skipped so the line moves smoothly without a redraw per tick. Start and finish always land.
    static let step = 0.02

    static func published(current: Double, incoming: Double) -> Double {
        let clamped = min(max(incoming, 0), 1)
        if clamped <= 0 || clamped >= 1 { return clamped }
        if clamped < current { return clamped }
        return clamped - current >= step ? clamped : current
    }
}
