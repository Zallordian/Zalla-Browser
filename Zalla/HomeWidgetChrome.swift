import SwiftUI

/// RGB tokens for the shared new tab widget card. Unit tests check contrast without rendering.
struct HomeWidgetRGB: Equatable {
    var red: Double
    var green: Double
    var blue: Double

    static let white = HomeWidgetRGB(red: 1, green: 1, blue: 1)

    var color: Color { Color(red: red, green: green, blue: blue) }

    func mixed(with other: HomeWidgetRGB, amount: Double) -> HomeWidgetRGB {
        let t = min(1, max(0, amount))
        return HomeWidgetRGB(
            red: red + (other.red - red) * t,
            green: green + (other.green - green) * t,
            blue: blue + (other.blue - blue) * t
        )
    }

    func darkened(by amount: Double) -> HomeWidgetRGB {
        mixed(with: HomeWidgetRGB(red: 0, green: 0, blue: 0), amount: amount)
    }

    var relativeLuminance: Double {
        func channel(_ value: Double) -> Double {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(red) + 0.7152 * channel(green) + 0.0722 * channel(blue)
    }

    var contrastAgainstWhite: Double {
        (1.05) / (relativeLuminance + 0.05)
    }

    /// Darken until white type meets a readable contrast ratio.
    func ensuringWhiteContrast(_ minimum: Double = 4.5) -> HomeWidgetRGB {
        var color = self
        var steps = 0
        while color.contrastAgainstWhite < minimum, steps < 16 {
            color = color.darkened(by: 0.08)
            steps += 1
        }
        return color
    }

    static func hex(_ value: String) -> HomeWidgetRGB {
        let cleaned = ZallaTheme.normalizeHex(value) ?? "E33B4F"
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        return HomeWidgetRGB(
            red: Double((int >> 16) & 0xFF) / 255,
            green: Double((int >> 8) & 0xFF) / 255,
            blue: Double(int & 0xFF) / 255
        )
    }
}

struct HomeWidgetPalette: Equatable {
    var start: HomeWidgetRGB
    var end: HomeWidgetRGB
    var glow: HomeWidgetRGB
}

/// Theme-matched card colors for every new tab widget, including future ones that use HomeWidgetCard.
enum HomeWidgetChrome {
    static let cornerRadius: CGFloat = 22
    static let whiteContrastMinimum = 4.5

    static func themePrimaryHex(
        themeID: String,
        useCustom: Bool,
        customHex: String,
        unlocked: Bool = ZallaUnlockCache.load()
    ) -> String {
        if useCustom {
            return ZallaTheme.normalizeHex(customHex) ?? "E33B4F"
        }
        let id = ZallaThemeID(rawValue: themeID) ?? .zallaRed
        if id.requiresUnlock, !unlocked { return ZallaThemeID.zallaRed.primaryHex }
        return id.primaryHex
    }

    static func themePalette(primaryHex: String) -> HomeWidgetPalette {
        let primary = HomeWidgetRGB.hex(primaryHex)
        let start = primary.darkened(by: 0.28).ensuringWhiteContrast(whiteContrastMinimum)
        let end = primary.mixed(with: HomeWidgetRGB(red: 1, green: 1, blue: 1), amount: 0.12)
            .darkened(by: 0.18)
            .ensuringWhiteContrast(whiteContrastMinimum)
        return HomeWidgetPalette(start: start, end: end, glow: primary)
    }

    static func weatherPalette(look: HomeWeatherLook, primaryHex: String) -> HomeWidgetPalette {
        let theme = themePalette(primaryHex: primaryHex)
        let conditionStart = HomeWidgetRGB(red: look.gradientStart.red, green: look.gradientStart.green, blue: look.gradientStart.blue)
        let conditionEnd = HomeWidgetRGB(red: look.gradientEnd.red, green: look.gradientEnd.green, blue: look.gradientEnd.blue)
        let start = theme.start.mixed(with: conditionStart, amount: 0.22).ensuringWhiteContrast(whiteContrastMinimum)
        let end = theme.end.mixed(with: conditionEnd, amount: 0.22).ensuringWhiteContrast(whiteContrastMinimum)
        let glow = theme.glow.mixed(
            with: HomeWidgetRGB(red: look.glow.red, green: look.glow.green, blue: look.glow.blue),
            amount: 0.22
        )
        return HomeWidgetPalette(start: start, end: end, glow: glow)
    }

    static func resolvedPalette(
        themeID: String,
        useCustom: Bool,
        customHex: String,
        weatherLook: HomeWeatherLook? = nil,
        unlocked: Bool = ZallaUnlockCache.load()
    ) -> HomeWidgetPalette {
        let hex = themePrimaryHex(themeID: themeID, useCustom: useCustom, customHex: customHex, unlocked: unlocked)
        if let weatherLook {
            return weatherPalette(look: weatherLook, primaryHex: hex)
        }
        return themePalette(primaryHex: hex)
    }
}

/// Full-bleed rounded card used by every new tab widget. Reads the installed theme so future widgets inherit the look.
struct HomeWidgetCardSurface<Content: View>: View {
    var weatherLook: HomeWeatherLook? = nil
    @ViewBuilder var content: Content
    @AppStorage("themeID") private var themeID = ZallaThemeID.zallaRed.rawValue
    @AppStorage("useCustomAccent") private var useCustomAccent = false
    @AppStorage("customAccentHex") private var customAccentHex = "E33B4F"
    @ObservedObject private var unlock = ZallaUnlock.shared

    private var palette: HomeWidgetPalette {
        HomeWidgetChrome.resolvedPalette(
            themeID: themeID,
            useCustom: useCustomAccent,
            customHex: customAccentHex,
            weatherLook: weatherLook,
            unlocked: unlock.isUnlocked
        )
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HomeWidgetChrome.cornerRadius, style: .continuous)
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                LinearGradient(
                    colors: [palette.start.color, palette.end.color],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(Color.white.opacity(0.2), lineWidth: 1)
            }
            .shadow(color: palette.glow.color.opacity(0.36), radius: 16, y: 8)
            .environment(\.homeWidgetInk, .white)
            .foregroundStyle(.white)
    }
}

private struct HomeWidgetInkKey: EnvironmentKey {
    static let defaultValue = Color.white
}

extension EnvironmentValues {
    var homeWidgetInk: Color {
        get { self[HomeWidgetInkKey.self] }
        set { self[HomeWidgetInkKey.self] = newValue }
    }
}
