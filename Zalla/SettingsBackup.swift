import Foundation

/// A local file of the settings a person would miss on a new iPhone: toolbar, search shortcuts,
/// custom block and allow rules, and the theme. Nothing is uploaded. Zalla Unlock is required to use it.
enum SettingsBackup {
    static let format = 1
    static let maxBytes = 512 * 1024
    static let filename = "zalla-settings.json"

    struct Document: Codable, Equatable {
        var format: Int
        var toolbar: ToolbarLayout
        var shortcuts: [SearchShortcut]
        var allowedHosts: [String]
        var customBlockedHosts: [String]
        var hiddenElements: [HiddenElementRule]
        var themeID: String
        var useCustomAccent: Bool
        var customAccentHex: String
        var customAccentGradient: Bool
        var appIcon: String
        var newTabBackground: String
        var themeTransitions: Bool
        var themeTransitionSpeed: String
        var quickThemeFullLook: Bool
        var homeWidgets: HomeWidgetBackup?
    }

    enum Failure: Error, Equatable {
        case tooLarge
        case unreadable
        case wrongFormat
        case invalidShortcut
        case invalidHost
        case invalidSelector
        case invalidTheme
        case invalidIcon
        case invalidBackground
        case invalidSpeed
    }

    enum Copy {
        static let title = "Settings Backup"
        static let footer = "Export writes a file on this iPhone. Import reads a file you pick. The file holds your toolbar, search shortcuts, custom block and allow rules, theme, and home widgets. Bookmarks and history stay where they are."
        static let locked = "Settings backup is part of Zalla Unlock."
        static let export = "Export Settings"
        static let `import` = "Import Settings"
        static let exported = "Your settings file is ready to save or send."
        static let imported = "Those settings are in place."
    }

    static func capture(from defaults: UserDefaults = .standard) -> Document {
        let blocking = ContentBlockingSettings.load(from: defaults)
        let background = defaults.string(forKey: NewTabBackground.storageKey) ?? NewTabBackground.standard.storageValue
        return Document(
            format: format,
            toolbar: ToolbarLayout.decode(defaults.data(forKey: ToolbarLayout.storageKey) ?? Data()),
            shortcuts: SearchShortcuts.load(from: defaults),
            allowedHosts: blocking.allowedHosts,
            customBlockedHosts: blocking.customBlockedHosts,
            hiddenElements: blocking.hiddenElements,
            themeID: defaults.string(forKey: "themeID") ?? ZallaThemeID.zallaRed.rawValue,
            useCustomAccent: defaults.bool(forKey: "useCustomAccent"),
            customAccentHex: defaults.string(forKey: "customAccentHex") ?? "E33B4F",
            customAccentGradient: defaults.object(forKey: "customAccentGradient") as? Bool ?? true,
            appIcon: defaults.string(forKey: "appIconPreference") ?? AppIconPreference.default.rawValue,
            newTabBackground: background,
            themeTransitions: defaults.object(forKey: ThemePacks.transitionsKey) as? Bool ?? true,
            themeTransitionSpeed: defaults.string(forKey: ThemeTransitionSpeed.storageKey) ?? ThemeTransitionSpeed.normal.rawValue,
            quickThemeFullLook: defaults.object(forKey: QuickTheme.storageKey) as? Bool ?? QuickTheme.defaultEnabled,
            homeWidgets: HomeWidgetBackup.capture(from: defaults)
        )
    }

    static func exportData(from defaults: UserDefaults = .standard) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(capture(from: defaults))
    }

    /// Checks the file and returns a document that is safe to apply. A bad file changes nothing.
    static func validate(_ data: Data) -> Result<Document, Failure> {
        guard data.count <= maxBytes, !data.isEmpty else { return .failure(.tooLarge) }
        guard let document = try? JSONDecoder().decode(Document.self, from: data) else { return .failure(.unreadable) }
        guard document.format == format else { return .failure(.wrongFormat) }
        if ZallaThemeID(rawValue: document.themeID) == nil { return .failure(.invalidTheme) }
        if document.useCustomAccent, ZallaTheme.normalizeHex(document.customAccentHex) == nil {
            return .failure(.invalidTheme)
        }
        if AppIconPreference(rawValue: document.appIcon) == nil { return .failure(.invalidIcon) }
        if !acceptableBackground(document.newTabBackground) { return .failure(.invalidBackground) }
        if ThemeTransitionSpeed(rawValue: document.themeTransitionSpeed) == nil { return .failure(.invalidSpeed) }
        if document.shortcuts.count > SearchShortcuts.maxCustom { return .failure(.invalidShortcut) }
        var seenBangs: [SearchShortcut] = []
        for shortcut in document.shortcuts {
            if SearchShortcuts.validate(bang: shortcut.bang, name: shortcut.name, template: shortcut.template, existing: seenBangs) != nil {
                return .failure(.invalidShortcut)
            }
            seenBangs.append(SearchShortcuts.normalized(bang: shortcut.bang, name: shortcut.name, template: shortcut.template))
        }
        let hosts = document.allowedHosts + document.customBlockedHosts + document.hiddenElements.map(\.host)
        if hosts.count > 500 { return .failure(.invalidHost) }
        for host in hosts {
            if ContentBlockingSettings.normalizedHost(fromUserInput: host) == nil { return .failure(.invalidHost) }
        }
        if document.hiddenElements.count > 200 { return .failure(.invalidSelector) }
        for rule in document.hiddenElements {
            if !ContentBlockingSettings.isAcceptableSelector(rule.selector) { return .failure(.invalidSelector) }
        }
        return .success(document)
    }

    /// Writes a validated document. Returns the failure and leaves settings alone when the file is bad.
    @discardableResult
    static func importData(_ data: Data, to defaults: UserDefaults = .standard) -> Result<Document, Failure> {
        let result = validate(data)
        guard case .success(let document) = result else { return result }
        apply(document, to: defaults)
        return result
    }

    static func apply(_ document: Document, to defaults: UserDefaults = .standard) {
        defaults.set(document.toolbar.encoded(), forKey: ToolbarLayout.storageKey)
        SearchShortcuts.save(document.shortcuts.map {
            SearchShortcuts.normalized(bang: $0.bang, name: $0.name, template: $0.template)
        }, to: defaults)
        var blocking = ContentBlockingSettings.load(from: defaults)
        blocking.allowedHosts = uniqueHosts(document.allowedHosts)
        blocking.customBlockedHosts = uniqueHosts(document.customBlockedHosts)
        blocking.hiddenElements = document.hiddenElements
        blocking.save(to: defaults)
        defaults.set(document.themeID, forKey: "themeID")
        defaults.set(document.useCustomAccent, forKey: "useCustomAccent")
        if let hex = ZallaTheme.normalizeHex(document.customAccentHex) {
            defaults.set(hex, forKey: "customAccentHex")
        }
        defaults.set(document.customAccentGradient, forKey: "customAccentGradient")
        defaults.set(document.appIcon, forKey: "appIconPreference")
        defaults.set(document.newTabBackground, forKey: NewTabBackground.storageKey)
        defaults.set(document.themeTransitions, forKey: ThemePacks.transitionsKey)
        defaults.set(document.themeTransitionSpeed, forKey: ThemeTransitionSpeed.storageKey)
        defaults.set(document.quickThemeFullLook, forKey: QuickTheme.storageKey)
        document.homeWidgets?.apply(to: defaults)
    }

    static func message(for failure: Failure) -> String {
        switch failure {
        case .tooLarge: return "That file is too large to import."
        case .unreadable: return "That file could not be read as a Zalla settings backup."
        case .wrongFormat: return "That backup is from a newer Zalla. Update Zalla, then try again."
        case .invalidShortcut: return "A search shortcut in that file is not usable, so nothing was changed."
        case .invalidHost: return "A site rule in that file is not a real address, so nothing was changed."
        case .invalidSelector: return "A hide-element rule in that file is not usable, so nothing was changed."
        case .invalidTheme: return "The theme in that file is not one Zalla knows, so nothing was changed."
        case .invalidIcon: return "The app icon in that file is not one Zalla knows, so nothing was changed."
        case .invalidBackground: return "The new tab background in that file is not one Zalla knows, so nothing was changed."
        case .invalidSpeed: return "The theme speed in that file is not one Zalla knows, so nothing was changed."
        }
    }

    private static func acceptableBackground(_ value: String) -> Bool {
        if value == NewTabBackground.standard.storageValue || value == NewTabBackground.photo.storageValue { return true }
        guard value.hasPrefix("preset:") else { return false }
        let id = String(value.dropFirst("preset:".count))
        return NewTabCatalog.preset(id: id) != nil
    }

    private static func uniqueHosts(_ hosts: [String]) -> [String] {
        var seen: [String] = []
        for host in hosts {
            guard let key = ContentBlockingSettings.normalizedHost(fromUserInput: host), !seen.contains(key) else { continue }
            seen.append(key)
        }
        return seen.sorted()
    }
}
