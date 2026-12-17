import Foundation

/// A short code typed in the address bar, such as `!w cats`, that opens one site.
/// Built-in codes are always there. Custom codes are stored on this device and need Zalla Unlock.
struct SearchShortcut: Codable, Equatable, Identifiable {
    var bang: String
    var name: String
    var template: String
    /// Opened when there are no search words. Nil means the template's own site.
    var home: String?
    var id: String { bang }
}

enum SearchShortcuts {
    static let storageKey = "searchShortcuts"
    static let maxCustom = 30
    static let maxBangLength = 12
    static let maxNameLength = 40
    static let maxTemplateLength = 300

    static let builtIn: [SearchShortcut] = [
        SearchShortcut(
            bang: "w",
            name: "Wikipedia",
            template: "https://en.wikipedia.org/w/index.php?search=%s",
            home: "https://www.wikipedia.org"
        ),
        SearchShortcut(
            bang: "yt",
            name: "YouTube",
            template: "https://www.youtube.com/results?search_query=%s",
            home: "https://www.youtube.com"
        ),
        SearchShortcut(
            bang: "a",
            name: "Amazon",
            template: "https://www.amazon.com/s?k=%s",
            home: "https://www.amazon.com"
        )
    ]

    enum Copy {
        static let title = "Search Shortcuts"
        static let footer = "Type a code in the address bar, then your words. !w cats opens Wikipedia. !yt opens YouTube. !a opens Amazon. Add your own with %s where the words go, or leave %s out to open a site directly."
        static let locked = "Search shortcuts are part of Zalla Unlock."
        static let add = "Add shortcut"
        static let bang = "Code"
        static let name = "Name"
        static let template = "Address"
    }

    /// Built-ins plus the codes saved on this device. Empty when Zalla Unlock is off, so normal search is unchanged.
    static func active(unlocked: Bool, custom: [SearchShortcut]? = nil, defaults: UserDefaults = .standard) -> [SearchShortcut] {
        guard unlocked else { return [] }
        return builtIn + (custom ?? load(from: defaults))
    }

    static func load(from defaults: UserDefaults = .standard) -> [SearchShortcut] {
        guard let data = defaults.data(forKey: storageKey),
              let stored = try? JSONDecoder().decode([SearchShortcut].self, from: data) else { return [] }
        return stored.filter { validate(bang: $0.bang, name: $0.name, template: $0.template) == nil }
    }

    static func save(_ shortcuts: [SearchShortcut], to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(shortcuts) else { return }
        defaults.set(data, forKey: storageKey)
    }

    struct Parsed: Equatable {
        var bang: String
        var query: String
    }

    /// `!yt cats` becomes bang `yt` and query `cats`. Anything else is nil, including plain searches and web addresses.
    static func parse(_ input: String) -> Parsed? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasPrefix("!"), text.count > 1 else { return nil }
        let rest = text.dropFirst()
        let parts = rest.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard let first = parts.first else { return nil }
        let bang = String(first).lowercased()
        guard isBang(bang) else { return nil }
        let query = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""
        return Parsed(bang: bang, query: query)
    }

    /// The address to open, or nil when this is not a known code. Nil lets the normal search and address rules run.
    static func resolve(_ input: String, shortcuts: [SearchShortcut]) -> URL? {
        guard let parsed = parse(input),
              let shortcut = shortcuts.first(where: { $0.bang == parsed.bang }) else { return nil }
        if parsed.query.isEmpty {
            if let home = httpsURL(shortcut.home) { return home }
            return siteRoot(of: shortcut.template)
        }
        return filled(shortcut.template, query: parsed.query)
    }

    enum Validation: Equatable {
        case emptyCode
        case badCode
        case reservedCode
        case duplicateCode
        case emptyName
        case longName
        case badAddress
        case tooMany
    }

    static func validate(bang: String, name: String, template: String, existing: [SearchShortcut] = []) -> Validation? {
        let code = bang.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if code.isEmpty { return .emptyCode }
        if !isBang(code) { return .badCode }
        if builtIn.contains(where: { $0.bang == code }) { return .reservedCode }
        if existing.contains(where: { $0.bang == code }) { return .duplicateCode }
        let cleanedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanedName.isEmpty { return .emptyName }
        if cleanedName.count > maxNameLength || cleanedName.contains("\n") { return .longName }
        if !acceptableTemplate(template) { return .badAddress }
        if existing.count >= maxCustom { return .tooMany }
        return nil
    }

    static func message(for issue: Validation) -> String {
        switch issue {
        case .emptyCode: return "Add a short code, like maps."
        case .badCode: return "Use letters and numbers, up to \(maxBangLength)."
        case .reservedCode: return "That code is already one of the built-in shortcuts."
        case .duplicateCode: return "You already have a shortcut with that code."
        case .emptyName: return "Add a name."
        case .longName: return "Use a shorter name."
        case .badAddress: return "Use an https address. Put %s where the search words should go."
        case .tooMany: return "You can save up to \(maxCustom) shortcuts."
        }
    }

    static func normalized(bang: String, name: String, template: String) -> SearchShortcut {
        SearchShortcut(
            bang: bang.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            template: template.trimmingCharacters(in: .whitespacesAndNewlines),
            home: nil
        )
    }

    private static func isBang(_ bang: String) -> Bool {
        guard (1...maxBangLength).contains(bang.count) else { return false }
        return bang.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) }
    }

    private static func acceptableTemplate(_ raw: String) -> Bool {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= maxTemplateLength, !text.contains("\n") else { return false }
        if text.contains("%s") {
            return filled(text, query: "test") != nil
        }
        return httpsURL(text) != nil
    }

    private static func filled(_ template: String, query: String) -> URL? {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=#?/%;")
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        return httpsURL(template.replacingOccurrences(of: "%s", with: encoded))
    }

    private static func httpsURL(_ raw: String?) -> URL? {
        guard let raw, let url = URL(string: raw),
              url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty,
              url.user == nil else { return nil }
        return url
    }

    /// The site itself, used when a code is typed with no search words and no home address was saved.
    private static func siteRoot(of template: String) -> URL? {
        guard let url = URL(string: template.replacingOccurrences(of: "%s", with: "test")),
              let host = url.host, url.scheme?.lowercased() == "https" else { return nil }
        return httpsURL("https://\(host)")
    }
}
