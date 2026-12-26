import CoreGraphics
import Foundation

/// Vertical spacing for the Home and New Tab page. The carousel used to stay 336 points tall, which
/// left a large empty band above the Zalla mark and pushed View library under the floating bar.
enum HomeLayout {
    static let outerPadding: CGFloat = 16
    static let stackSpacing: CGFloat = 14
    static let headerTopPadding: CGFloat = 4
    static let headerHeight: CGFloat = 44
    static let searchHeight: CGFloat = 52
    static let shortcutRowHeight: CGFloat = 84
    static let shortcutRowSpacing: CGFloat = 14
    static let shortcutColumnMinimum: CGFloat = 96
    static let libraryHeight: CGFloat = 24
    static let dotsBlockHeight: CGFloat = 20
    static let heroInnerSpacing: CGFloat = 8
    static let welcomeSpacing: CGFloat = 12
    static let reminderHeight: CGFloat = 56
    static let welcomeBlockHeight: CGFloat = 120
    static let bottomGap: CGFloat = 8
    /// Smallest carousel that still shows a widget header, the main reading, and the card corners.
    static let minimumHero: CGFloat = 200
    /// Comfortable carousel for Clock, Weather, Tools, and the other home cards at the default text size.
    static let preferredHero: CGFloat = 248
    /// Used until the floating bar reports its height, so the first frame already clears the controls.
    static let fallbackBottomChrome: CGFloat = 56

    enum TypeScale: Equatable {
        case regular
        case large
        case accessibility
        case accessibilityLarge
        case accessibilityMax
    }

    static func preferredHero(for scale: TypeScale) -> CGFloat {
        switch scale {
        case .accessibilityMax: return 300
        case .accessibilityLarge: return 320
        case .accessibility: return 280
        case .large: return 268
        case .regular: return preferredHero
        }
    }

    static func minimumHero(for scale: TypeScale) -> CGFloat {
        switch scale {
        case .accessibilityMax, .accessibilityLarge: return 240
        case .accessibility: return 220
        case .large: return 208
        case .regular: return minimumHero
        }
    }

    static func bottomExtra(for scale: TypeScale) -> CGFloat {
        switch scale {
        case .accessibilityMax: return 0
        case .accessibilityLarge: return 72
        case .accessibility: return 40
        case .large: return 24
        case .regular: return 16
        }
    }

    /// Room under the home page so View library and the last shortcut row stay above the toolbar.
    static func bottomReserve(chromeInset: CGFloat, typeScale: TypeScale) -> CGFloat {
        let inset = chromeInset > 1 ? chromeInset : fallbackBottomChrome
        return inset + bottomExtra(for: typeScale)
    }

    static func shortcutColumnCount(width: CGFloat) -> Int {
        let inner = max(width - outerPadding * 2, shortcutColumnMinimum)
        let columns = Int((inner + stackSpacing) / (shortcutColumnMinimum + stackSpacing))
        return max(columns, 2)
    }

    /// Shortcut tiles plus the Add tile. An empty list still shows one add tile.
    static func shortcutRows(shortcutCount: Int, width: CGFloat) -> Int {
        let tiles = shortcutCount <= 0 ? 1 : shortcutCount + 1
        let columns = shortcutColumnCount(width: width)
        return (tiles + columns - 1) / columns
    }

    /// Height of the home stack without the carousel card. Used to fit the hero on the first screen.
    static func chromeWithoutHero(
        shortcutRows: Int,
        showsSlider: Bool,
        showsReminder: Bool,
        typeScale: TypeScale
    ) -> CGFloat {
        var height = outerPadding * 2
        height += headerTopPadding + headerHeight
        height += stackSpacing
        if showsReminder {
            height += reminderHeight + stackSpacing
        }
        if showsSlider {
            height += heroInnerSpacing + dotsBlockHeight
        } else {
            height += welcomeBlockHeight
        }
        height += stackSpacing + searchHeight
        height += stackSpacing
        let rows = max(shortcutRows, 1)
        height += CGFloat(rows) * shortcutRowHeight + CGFloat(max(rows - 1, 0)) * shortcutRowSpacing
        height += stackSpacing + libraryHeight
        height += bottomGap
        if typeScale != .regular {
            height += 16
        }
        return height
    }

    /// Carousel height that keeps View library on the first screen when there is room, without
    /// stretching the card on a tall phone and without crushing widgets on a short one.
    static func heroHeight(
        availableHeight: CGFloat,
        availableWidth: CGFloat,
        bottomReserve: CGFloat,
        shortcutCount: Int,
        showsSlider: Bool,
        showsReminder: Bool,
        typeScale: TypeScale
    ) -> CGFloat {
        let preferred = preferredHero(for: typeScale)
        guard showsSlider, availableHeight > 1 else { return preferred }
        let rows = shortcutRows(shortcutCount: shortcutCount, width: availableWidth)
        let usable = max(availableHeight - bottomReserve, 0)
        let leftover = usable - chromeWithoutHero(
            shortcutRows: rows,
            showsSlider: true,
            showsReminder: showsReminder,
            typeScale: typeScale
        )
        let fitted = min(preferred, leftover)
        return max(fitted, minimumHero(for: typeScale))
    }

    /// True when header, carousel, search, shortcuts, and View library fit above the reserved bar.
    static func libraryFitsWithoutScrolling(
        availableHeight: CGFloat,
        availableWidth: CGFloat,
        bottomReserve: CGFloat,
        shortcutCount: Int,
        showsSlider: Bool,
        showsReminder: Bool,
        typeScale: TypeScale
    ) -> Bool {
        let rows = shortcutRows(shortcutCount: shortcutCount, width: availableWidth)
        let hero = showsSlider
            ? heroHeight(
                availableHeight: availableHeight,
                availableWidth: availableWidth,
                bottomReserve: bottomReserve,
                shortcutCount: shortcutCount,
                showsSlider: true,
                showsReminder: showsReminder,
                typeScale: typeScale
            )
            : 0
        let total = chromeWithoutHero(
            shortcutRows: rows,
            showsSlider: showsSlider,
            showsReminder: showsReminder,
            typeScale: typeScale
        ) + hero + bottomReserve
        return total <= availableHeight + 0.5
    }
}
