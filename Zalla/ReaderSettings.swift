import Foundation

/// Reader look, saved on this iPhone. Defaults match the original Reader page.
enum ReaderFont: String, CaseIterable, Identifiable {
    case sans
    case serif
    case rounded

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sans: return "Sans"
        case .serif: return "Serif"
        case .rounded: return "Rounded"
        }
    }

    var cssFamily: String {
        switch self {
        case .sans:
            return "-apple-system, BlinkMacSystemFont, \"SF Pro Text\", \"Helvetica Neue\", sans-serif"
        case .serif:
            return "\"New York\", \"Iowan Old Style\", Palatino, \"Palatino Linotype\", Georgia, serif"
        case .rounded:
            return "ui-rounded, \"SF Pro Rounded\", -apple-system, BlinkMacSystemFont, sans-serif"
        }
    }
}

enum ReaderBackground: String, CaseIterable, Identifiable {
    case theme
    case sepia
    case white
    case black

    var id: String { rawValue }

    var title: String {
        switch self {
        case .theme: return "Theme"
        case .sepia: return "Sepia"
        case .white: return "White"
        case .black: return "Black"
        }
    }
}

struct ReaderSettings: Equatable {
    static let fontKey = "readerFont"
    static let sizeKey = "readerTextSize"
    static let spacingKey = "readerLineSpacing"
    static let backgroundKey = "readerBackground"

    static let defaultSize = 1.0
    static let minSize = 0.85
    static let maxSize = 1.45
    static let defaultSpacing = 1.55
    static let minSpacing = 1.25
    static let maxSpacing = 2.0

    var font: ReaderFont
    var textSize: Double
    var lineSpacing: Double
    var background: ReaderBackground

    static let `default` = ReaderSettings(
        font: .sans,
        textSize: defaultSize,
        lineSpacing: defaultSpacing,
        background: .theme
    )

    static func clampSize(_ value: Double) -> Double {
        min(max(value, minSize), maxSize)
    }

    static func clampSpacing(_ value: Double) -> Double {
        min(max(value, minSpacing), maxSpacing)
    }

    static func load(from defaults: UserDefaults = .standard) -> ReaderSettings {
        let font = ReaderFont(rawValue: defaults.string(forKey: fontKey) ?? "") ?? .sans
        let size = defaults.object(forKey: sizeKey) as? Double ?? defaultSize
        let spacing = defaults.object(forKey: spacingKey) as? Double ?? defaultSpacing
        let background = ReaderBackground(rawValue: defaults.string(forKey: backgroundKey) ?? "") ?? .theme
        return ReaderSettings(
            font: font,
            textSize: clampSize(size),
            lineSpacing: clampSpacing(spacing),
            background: background
        )
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(font.rawValue, forKey: Self.fontKey)
        defaults.set(Self.clampSize(textSize), forKey: Self.sizeKey)
        defaults.set(Self.clampSpacing(lineSpacing), forKey: Self.spacingKey)
        defaults.set(background.rawValue, forKey: Self.backgroundKey)
    }

    static func clear(in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: fontKey)
        defaults.removeObject(forKey: sizeKey)
        defaults.removeObject(forKey: spacingKey)
        defaults.removeObject(forKey: backgroundKey)
    }

    func colors(themeDark: Bool) -> (background: String, text: String, muted: String, code: String, scheme: String) {
        switch background {
        case .theme:
            if themeDark {
                return ("#111111", "#F2F2F2", "#A0A0A5", "#1C1C1E", "dark")
            }
            return ("#F7F5F2", "#1C1C1E", "#6C6C70", "#EBE7E1", "light")
        case .sepia:
            return ("#F4ECD8", "#3B2F2F", "#7A6A58", "#E7DCC4", "light")
        case .white:
            return ("#FFFFFF", "#1C1C1E", "#6C6C70", "#F2F2F7", "light")
        case .black:
            return ("#000000", "#F2F2F2", "#A0A0A5", "#1C1C1E", "dark")
        }
    }
}
