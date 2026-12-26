import CoreGraphics
import Foundation

enum HomeWidgetLayout: String, CaseIterable, Identifiable, Codable {
    case list
    case grid

    var id: String { rawValue }

    var title: String {
        switch self {
        case .list: return "List"
        case .grid: return "Grid"
        }
    }
}

enum HomeIconSize: String, CaseIterable, Identifiable, Codable {
    case small
    case medium
    case large

    var id: String { rawValue }

    var title: String {
        switch self {
        case .small: return "Small"
        case .medium: return "Medium"
        case .large: return "Large"
        }
    }

    var points: CGFloat {
        switch self {
        case .small: return 18
        case .medium: return 24
        case .large: return 32
        }
    }
}

/// Real tools the Tools widget can show. Unlock-only tools stay locked until Zalla Unlock is on.
enum HomeToolID: String, CaseIterable, Identifiable, Codable {
    case burn
    case privateTab
    case privacyReport
    case reader
    case find
    case desktop
    case listen
    case downloads
    case bookmarks
    case history
    case settings
    case newTab
    case share
    case tabGroups
    case howTo
    case networkSpeed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .burn: return "Burn It All"
        case .privateTab: return "New Private Tab"
        case .privacyReport: return "Privacy Report"
        case .reader: return "Reader"
        case .find: return "Find on Page"
        case .desktop: return "Request Desktop Site"
        case .listen: return "Listen to Page"
        case .downloads: return "Downloads"
        case .bookmarks: return "Bookmarks"
        case .history: return "History"
        case .settings: return "Settings"
        case .newTab: return "New Tab"
        case .share: return "Share"
        case .tabGroups: return "Tab Groups"
        case .howTo: return "How To"
        case .networkSpeed: return "Network Speed"
        }
    }

    var symbol: String {
        switch self {
        case .burn: return "flame"
        case .privateTab: return "eye.slash"
        case .privacyReport: return "checklist"
        case .reader: return "doc.plaintext"
        case .find: return "text.magnifyingglass"
        case .desktop: return "desktopcomputer"
        case .listen: return "speaker.wave.2"
        case .downloads: return "arrow.down.circle"
        case .bookmarks: return "book"
        case .history: return "clock.arrow.circlepath"
        case .settings: return "gearshape"
        case .newTab: return "plus"
        case .share: return "square.and.arrow.up"
        case .tabGroups: return "rectangle.stack"
        case .howTo: return "questionmark.bubble"
        case .networkSpeed: return "gauge.with.dots.needle.67percent"
        }
    }

    var needsUnlock: Bool {
        switch self {
        case .listen, .tabGroups: return true
        default: return false
        }
    }

    var needsPage: Bool {
        switch self {
        case .reader, .find, .desktop, .listen, .share: return true
        default: return false
        }
    }

    static let defaultOrder: [HomeToolID] = [.burn, .privateTab, .privacyReport, .reader, .find, .desktop]
}

enum HomeToolsSettings {
    static let orderKey = "homeToolsOrder"

    static func load(from defaults: UserDefaults = .standard) -> [HomeToolID] {
        guard let raw = defaults.array(forKey: orderKey) as? [String] else { return HomeToolID.defaultOrder }
        var tools = raw.compactMap(HomeToolID.init(rawValue:))
        var seen = Set<HomeToolID>()
        tools = tools.filter { seen.insert($0).inserted }
        return tools
    }

    static func save(_ tools: [HomeToolID], in defaults: UserDefaults = .standard) {
        defaults.set(tools.map(\.rawValue), forKey: orderKey)
    }

    static func resetToDefaults(in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: orderKey)
    }

    @discardableResult
    static func add(_ tool: HomeToolID, to tools: inout [HomeToolID]) -> Bool {
        guard !tools.contains(tool) else { return false }
        tools.append(tool)
        return true
    }

    @discardableResult
    static func remove(_ tool: HomeToolID, from tools: inout [HomeToolID]) -> Bool {
        guard let index = tools.firstIndex(of: tool) else { return false }
        tools.remove(at: index)
        return true
    }

    static func move(_ tools: inout [HomeToolID], from source: IndexSet, to destination: Int) {
        tools.move(fromOffsets: source, toOffset: destination)
    }

    static func available(excluding tools: [HomeToolID]) -> [HomeToolID] {
        HomeToolID.allCases.filter { !tools.contains($0) }
    }
}

struct HomeTabsSettings: Equatable, Codable {
    var itemCount: Int
    var layout: HomeWidgetLayout
    var showFavicons: Bool
    var excludedHosts: [String]

    static let defaults = HomeTabsSettings(itemCount: 4, layout: .list, showFavicons: true, excludedHosts: [])
    static let storageKey = "homeTabsSettings"

    static func load(from defaults: UserDefaults = .standard) -> HomeTabsSettings {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(HomeTabsSettings.self, from: data) else {
            return .defaults
        }
        return decoded.clamped()
    }

    static func save(_ settings: HomeTabsSettings, in defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(settings.clamped()) {
            defaults.set(data, forKey: storageKey)
        }
    }

    static func resetToDefaults(in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }

    func clamped() -> HomeTabsSettings {
        var copy = self
        copy.itemCount = min(8, max(1, itemCount))
        copy.excludedHosts = HomeHostList.normalized(excludedHosts)
        return copy
    }
}

struct HomeRecentSettings: Equatable, Codable {
    var itemCount: Int
    var layout: HomeWidgetLayout
    var showFavicons: Bool
    var excludedHosts: [String]
    var clearedAt: Date?

    static let defaults = HomeRecentSettings(
        itemCount: 3, layout: .list, showFavicons: true, excludedHosts: [], clearedAt: nil
    )
    static let storageKey = "homeRecentSettings"

    static func load(from defaults: UserDefaults = .standard) -> HomeRecentSettings {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(HomeRecentSettings.self, from: data) else {
            return .defaults
        }
        return decoded.clamped()
    }

    static func save(_ settings: HomeRecentSettings, in defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(settings.clamped()) {
            defaults.set(data, forKey: storageKey)
        }
    }

    static func resetToDefaults(in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }

    func clamped() -> HomeRecentSettings {
        var copy = self
        copy.itemCount = min(8, max(1, itemCount))
        copy.excludedHosts = HomeHostList.normalized(excludedHosts)
        return copy
    }
}

struct HomeBookmarksSettings: Equatable, Codable {
    var pinnedURLs: [String]
    var layout: HomeWidgetLayout
    var iconSize: HomeIconSize
    var itemCount: Int

    static let defaults = HomeBookmarksSettings(pinnedURLs: [], layout: .grid, iconSize: .medium, itemCount: 6)
    static let storageKey = "homeBookmarksSettings"
    static let enabledKey = "homeBookmarksEnabled"
    static let defaultEnabled = true

    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: enabledKey) as? Bool ?? defaultEnabled
    }

    static func setEnabled(_ on: Bool, in defaults: UserDefaults = .standard) {
        defaults.set(on, forKey: enabledKey)
    }

    static func load(from defaults: UserDefaults = .standard) -> HomeBookmarksSettings {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(HomeBookmarksSettings.self, from: data) else {
            return .defaults
        }
        return decoded.clamped()
    }

    static func save(_ settings: HomeBookmarksSettings, in defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(settings.clamped()) {
            defaults.set(data, forKey: storageKey)
        }
    }

    static func resetToDefaults(in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
        defaults.removeObject(forKey: enabledKey)
    }

    func clamped() -> HomeBookmarksSettings {
        var copy = self
        copy.itemCount = min(12, max(1, itemCount))
        var seen = Set<String>()
        copy.pinnedURLs = pinnedURLs.filter { seen.insert($0).inserted }
        return copy
    }

    /// Pinned bookmarks first, in pin order, then the rest. Caps at itemCount.
    func visible(from bookmarks: [SavedPage]) -> [SavedPage] {
        var result: [SavedPage] = []
        var used = Set<URL>()
        for raw in pinnedURLs {
            guard let url = URL(string: raw), let page = bookmarks.first(where: { $0.url == url }) else { continue }
            result.append(page)
            used.insert(page.url)
        }
        for page in bookmarks where !used.contains(page.url) {
            result.append(page)
        }
        return Array(result.prefix(itemCount))
    }
}

enum HomeHostList {
    static func normalized(_ hosts: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for host in hosts {
            let key = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !key.isEmpty, seen.insert(key).inserted else { continue }
            result.append(key)
        }
        return result.sorted()
    }

    static func contains(_ hosts: [String], url: URL?) -> Bool {
        guard let host = url?.host?.lowercased() else { return false }
        return hosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }
}

/// Snapshot of every home widget choice, for the settings backup file.
struct HomeWidgetBackup: Codable, Equatable {
    var clockEnabled: Bool
    var clockStyle: String
    var clockHour24: Bool
    var clockSeconds: Bool
    var clockDate: Bool
    var clockDateFormat: String
    var clockWorldOn: Bool
    var clockWorldCity: String
    var clockWorldZone: String
    var weatherEnabled: Bool
    var weatherLocationMode: String
    var weatherCity: String
    var weatherLatitude: Double?
    var weatherLongitude: Double?
    var weatherUnits: String
    var weatherHourly: Bool
    var weatherHighLow: Bool
    var weatherFeelsLike: Bool
    var weatherEffects: Bool
    var weatherClock: Bool
    var toolsEnabled: Bool
    var tools: [String]
    var tabs: HomeTabsSettings
    var recent: HomeRecentSettings
    var bookmarksEnabled: Bool
    var bookmarks: HomeBookmarksSettings
    var order: [String]
    var hidden: [String]
    var sliderEnabled: Bool
    var showRecentHistory: Bool

    static func capture(from defaults: UserDefaults = .standard) -> HomeWidgetBackup {
        let clock = HomeClock.load(from: defaults)
        let weather = HomeWeatherSettings.load(from: defaults)
        return HomeWidgetBackup(
            clockEnabled: HomeClock.isEnabled(in: defaults),
            clockStyle: clock.style.rawValue,
            clockHour24: clock.hour24,
            clockSeconds: clock.showSeconds,
            clockDate: clock.showDate,
            clockDateFormat: clock.dateFormat.rawValue,
            clockWorldOn: clock.worldOn,
            clockWorldCity: clock.worldCity,
            clockWorldZone: clock.worldZoneID,
            weatherEnabled: HomeWeather.isEnabled(in: defaults),
            weatherLocationMode: weather.locationMode.rawValue,
            weatherCity: weather.city,
            weatherLatitude: weather.latitude,
            weatherLongitude: weather.longitude,
            weatherUnits: weather.units.rawValue,
            weatherHourly: weather.showHourly,
            weatherHighLow: weather.showHighLow,
            weatherFeelsLike: weather.showFeelsLike,
            weatherEffects: weather.showEffects,
            weatherClock: weather.showClock,
            toolsEnabled: HomeWidgets.toolsEnabled(in: defaults),
            tools: HomeToolsSettings.load(from: defaults).map(\.rawValue),
            tabs: HomeTabsSettings.load(from: defaults),
            recent: HomeRecentSettings.load(from: defaults),
            bookmarksEnabled: HomeBookmarksSettings.isEnabled(in: defaults),
            bookmarks: HomeBookmarksSettings.load(from: defaults),
            order: HomeWidgets.storedOrder(in: defaults).map(\.rawValue),
            hidden: HomeWidgets.hiddenPages(in: defaults).map(\.rawValue).sorted(),
            sliderEnabled: defaults.object(forKey: HomeShortcuts.showSliderKey) as? Bool ?? true,
            showRecentHistory: defaults.object(forKey: HomeShortcuts.showRecentHistoryKey) as? Bool ?? true
        )
    }

    func apply(to defaults: UserDefaults = .standard) {
        HomeClock.setEnabled(clockEnabled, in: defaults)
        var clock = HomeClock.Settings.defaults
        clock.style = HomeClock.Style(rawValue: clockStyle) ?? .digital
        clock.hour24 = clockHour24
        clock.showSeconds = clockSeconds
        clock.showDate = clockDate
        clock.dateFormat = HomeClock.DateFormat(rawValue: clockDateFormat) ?? .weekdayMonthDay
        clock.worldOn = clockWorldOn
        clock.worldCity = clockWorldCity
        clock.worldZoneID = clockWorldZone
        HomeClock.save(clock, in: defaults)

        HomeWeather.setEnabled(weatherEnabled, in: defaults)
        var weather = HomeWeatherSettings.Snapshot.defaults
        weather.locationMode = HomeWeatherSettings.LocationMode(rawValue: weatherLocationMode) ?? .current
        weather.city = weatherCity
        weather.latitude = weatherLatitude
        weather.longitude = weatherLongitude
        weather.units = HomeWeatherSettings.Units(rawValue: weatherUnits) ?? .auto
        weather.showHourly = weatherHourly
        weather.showHighLow = weatherHighLow
        weather.showFeelsLike = weatherFeelsLike
        weather.showEffects = weatherEffects
        weather.showClock = weatherClock
        HomeWeatherSettings.save(weather, in: defaults)

        defaults.set(toolsEnabled, forKey: HomeWidgets.toolsEnabledKey)
        HomeToolsSettings.save(tools.compactMap(HomeToolID.init(rawValue:)), in: defaults)
        HomeTabsSettings.save(tabs, in: defaults)
        HomeRecentSettings.save(recent, in: defaults)
        HomeBookmarksSettings.setEnabled(bookmarksEnabled, in: defaults)
        HomeBookmarksSettings.save(bookmarks, in: defaults)
        HomeWidgets.saveOrder(order.compactMap(HomeWidgets.Page.init(rawValue:)), in: defaults)
        HomeWidgets.saveHidden(Set(hidden.compactMap(HomeWidgets.Page.init(rawValue:))), in: defaults)
        defaults.set(sliderEnabled, forKey: HomeShortcuts.showSliderKey)
        defaults.set(showRecentHistory, forKey: HomeShortcuts.showRecentHistoryKey)
    }
}
