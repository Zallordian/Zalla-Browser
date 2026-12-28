import Foundation

extension Notification.Name {
    /// Posted on the main thread after the on-device privacy totals change.
    static let zallaPrivacyReportChanged = Notification.Name("zallaPrivacyReportChanged")
}

/// A plain record of what Zalla did for you. Every number here is something Zalla actually did and counted itself.
/// Tracker blocks are counted on this iPhone by matching page requests to the active block lists.
/// Links Zalla cleaned, secure upgrades, and cookie banners Zalla closed are counted too.
/// Nothing leaves the device, and private tabs are never recorded.
enum PrivacyReport {
    enum Event: String, CaseIterable {
        case linkCleaned
        case httpsUpgrade
        case cookieBannerDismissed
        case trackerBlocked
    }

    static let storageKey = "privacyReportCounts"
    static let maxHosts = 300
    /// Blocked resources can arrive in bursts. Totals stay in memory and land on disk together.
    static let persistDelay: TimeInterval = 0.45

    struct Counts: Codable, Equatable {
        var linkCleaned = 0
        var httpsUpgrade = 0
        var cookieBannerDismissed = 0
        var trackerBlocked = 0

        enum CodingKeys: String, CodingKey {
            case linkCleaned, httpsUpgrade, cookieBannerDismissed, trackerBlocked
        }

        init(
            linkCleaned: Int = 0,
            httpsUpgrade: Int = 0,
            cookieBannerDismissed: Int = 0,
            trackerBlocked: Int = 0
        ) {
            self.linkCleaned = linkCleaned
            self.httpsUpgrade = httpsUpgrade
            self.cookieBannerDismissed = cookieBannerDismissed
            self.trackerBlocked = trackerBlocked
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            linkCleaned = try container.decodeIfPresent(Int.self, forKey: .linkCleaned) ?? 0
            httpsUpgrade = try container.decodeIfPresent(Int.self, forKey: .httpsUpgrade) ?? 0
            cookieBannerDismissed = try container.decodeIfPresent(Int.self, forKey: .cookieBannerDismissed) ?? 0
            trackerBlocked = try container.decodeIfPresent(Int.self, forKey: .trackerBlocked) ?? 0
        }

        subscript(event: Event) -> Int {
            get {
                switch event {
                case .linkCleaned: return linkCleaned
                case .httpsUpgrade: return httpsUpgrade
                case .cookieBannerDismissed: return cookieBannerDismissed
                case .trackerBlocked: return trackerBlocked
                }
            }
            set {
                switch event {
                case .linkCleaned: linkCleaned = newValue
                case .httpsUpgrade: httpsUpgrade = newValue
                case .cookieBannerDismissed: cookieBannerDismissed = newValue
                case .trackerBlocked: trackerBlocked = newValue
                }
            }
        }

        var total: Int { linkCleaned + httpsUpgrade + cookieBannerDismissed + trackerBlocked }
        /// Everything Zalla counted: blocked trackers, cleaned links, secure upgrades, and closed cookie banners.
        var blocks: Int { total }
    }

    /// Counts since this launch. Not written to disk.
    private static var sessionCounts = Counts()
    static var session: Counts { sessionCounts }

    struct Store: Codable, Equatable {
        var overall = Counts()
        var byHost: [String: Counts] = [:]
    }

    private static let lock = NSLock()
    private static var memory: [ObjectIdentifier: Store] = [:]
    private static var dirty: Set<ObjectIdentifier> = []
    private static var persistWork: [ObjectIdentifier: DispatchWorkItem] = [:]
    private static let persistQueue = DispatchQueue(label: "zalla.privacyReport.persist", qos: .utility)

    static func load(from defaults: UserDefaults = .standard) -> Store {
        let id = ObjectIdentifier(defaults)
        lock.lock()
        if let cached = memory[id] {
            let isDirty = dirty.contains(id)
            lock.unlock()
            // Tests wipe the suite defaults between cases. Keep unsaved totals, otherwise trust disk.
            if defaults.data(forKey: storageKey) == nil, !isDirty {
                lock.lock()
                memory[id] = Store()
                lock.unlock()
                return Store()
            }
            return cached
        }
        lock.unlock()
        let store = readDisk(from: defaults)
        lock.lock()
        if memory[id] == nil { memory[id] = store }
        let result = memory[id] ?? store
        lock.unlock()
        return result
    }

    static func save(_ store: Store, to defaults: UserDefaults = .standard) {
        let id = ObjectIdentifier(defaults)
        lock.lock()
        memory[id] = store
        dirty.insert(id)
        lock.unlock()
        write(store, to: defaults)
        lock.lock()
        dirty.remove(id)
        persistWork[id]?.cancel()
        persistWork[id] = nil
        lock.unlock()
        notifyChanged()
    }

    static func record(_ event: Event, host: String?, in defaults: UserDefaults = .standard) {
        sessionCounts[event] += 1
        var store = load(from: defaults)
        store.overall[event] += 1
        if let key = siteKey(host) {
            if store.byHost[key] == nil, store.byHost.count >= maxHosts {
                remember(store, defaults: defaults, persistNow: true)
                notifyChanged()
                return
            }
            store.byHost[key, default: Counts()][event] += 1
        }
        remember(store, defaults: defaults, persistNow: false)
        notifyChanged()
    }

    static func counts(forHost host: String?, in defaults: UserDefaults = .standard) -> Counts {
        guard let key = siteKey(host) else { return Counts() }
        return load(from: defaults).byHost[key] ?? Counts()
    }

    /// Lifetime ads and trackers blocked, including counts from earlier launches.
    static func lifetimeBlocked(in defaults: UserDefaults = .standard) -> Int {
        load(from: defaults).overall.trackerBlocked
    }

    static func reset(in defaults: UserDefaults = .standard) {
        let id = ObjectIdentifier(defaults)
        lock.lock()
        persistWork[id]?.cancel()
        persistWork[id] = nil
        memory[id] = Store()
        dirty.remove(id)
        lock.unlock()
        defaults.removeObject(forKey: storageKey)
        notifyChanged()
    }

    /// Forgets which sites the counts belong to but keeps the overall totals. Used by Burn It All and Clear Browsing Data.
    static func clearHosts(in defaults: UserDefaults = .standard) {
        var store = load(from: defaults)
        store.byHost = [:]
        save(store, to: defaults)
    }

    /// Writes any delayed totals. Call when Zalla leaves the foreground.
    static func flush(in defaults: UserDefaults = .standard) {
        let id = ObjectIdentifier(defaults)
        lock.lock()
        persistWork[id]?.cancel()
        persistWork[id] = nil
        let store = memory[id]
        let needsWrite = dirty.contains(id)
        dirty.remove(id)
        lock.unlock()
        if needsWrite, let store {
            write(store, to: defaults)
        }
    }

    /// Host without www, lowercased.
    static func siteKey(_ host: String?) -> String? {
        guard var key = host?.lowercased(), !key.isEmpty else { return nil }
        if key.hasPrefix("www.") { key.removeFirst(4) }
        return key
    }

    /// Hosts in a list of resource addresses that are not the page's own site, without repeats.
    /// "Own site" means the page host or any subdomain of it (or the reverse), a simple test that avoids a public suffix list.
    static func thirdPartyHosts(pageHost: String?, resourceURLs: [String]) -> [String] {
        guard let page = siteKey(pageHost) else { return [] }
        var seen = Set<String>()
        var result: [String] = []
        for raw in resourceURLs {
            guard let host = siteKey(URL(string: raw)?.host), !host.isEmpty else { continue }
            if host == page || host.hasSuffix("." + page) || page.hasSuffix("." + host) { continue }
            if sameRegistrableGuess(host, page) { continue }
            if seen.insert(host).inserted { result.append(host) }
        }
        return result
    }

    /// Two hosts that share their last two labels (three for common two-part endings) count as one site.
    static func sameRegistrableGuess(_ a: String, _ b: String) -> Bool {
        registrableGuess(a) == registrableGuess(b)
    }

    static func registrableGuess(_ host: String) -> String {
        let labels = host.split(separator: ".").map(String.init)
        guard labels.count > 2 else { return host }
        let twoPartEndings: Set<String> = ["co.uk", "org.uk", "ac.uk", "com.au", "co.jp", "co.nz", "com.br", "co.in"]
        let lastTwo = labels.suffix(2).joined(separator: ".")
        let take = twoPartEndings.contains(lastTwo) ? 3 : 2
        return labels.suffix(take).joined(separator: ".")
    }

    private static func remember(_ store: Store, defaults: UserDefaults, persistNow: Bool) {
        let id = ObjectIdentifier(defaults)
        lock.lock()
        memory[id] = store
        dirty.insert(id)
        persistWork[id]?.cancel()
        if persistNow {
            persistWork[id] = nil
            dirty.remove(id)
            lock.unlock()
            write(store, to: defaults)
            return
        }
        let work = DispatchWorkItem {
            PrivacyReport.flush(in: defaults)
        }
        persistWork[id] = work
        lock.unlock()
        persistQueue.asyncAfter(deadline: .now() + persistDelay, execute: work)
    }

    private static func readDisk(from defaults: UserDefaults) -> Store {
        guard let data = defaults.data(forKey: storageKey),
              let store = try? JSONDecoder().decode(Store.self, from: data) else { return Store() }
        return store
    }

    private static func write(_ store: Store, to defaults: UserDefaults) {
        guard let data = try? JSONEncoder().encode(store) else { return }
        defaults.set(data, forKey: storageKey)
    }

    private static func notifyChanged() {
        if Thread.isMainThread {
            NotificationCenter.default.post(name: .zallaPrivacyReportChanged, object: nil)
        } else {
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .zallaPrivacyReportChanged, object: nil)
            }
        }
    }
}
