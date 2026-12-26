import XCTest
@testable import Zalla

final class HomeWidgetChromeTests: XCTestCase {
    func testEveryThemeCardKeepsWhiteTextReadable() {
        for id in ZallaThemeID.allCases {
            let palette = HomeWidgetChrome.themePalette(primaryHex: id.primaryHex)
            XCTAssertGreaterThanOrEqual(
                palette.start.contrastAgainstWhite,
                HomeWidgetChrome.whiteContrastMinimum,
                id.rawValue
            )
            XCTAssertGreaterThanOrEqual(
                palette.end.contrastAgainstWhite,
                HomeWidgetChrome.whiteContrastMinimum,
                id.rawValue
            )
        }
    }

    func testCustomAccentAndLockedPacksResolveSafely() {
        XCTAssertEqual(
            HomeWidgetChrome.themePrimaryHex(themeID: "jungle", useCustom: false, customHex: "E33B4F", unlocked: false),
            ZallaThemeID.zallaRed.primaryHex
        )
        XCTAssertEqual(
            HomeWidgetChrome.themePrimaryHex(themeID: "jungle", useCustom: false, customHex: "E33B4F", unlocked: true),
            ZallaThemeID.jungle.primaryHex
        )
        XCTAssertEqual(
            HomeWidgetChrome.themePrimaryHex(themeID: "space", useCustom: false, customHex: "E33B4F", unlocked: false),
            ZallaThemeID.space.primaryHex
        )
        XCTAssertEqual(
            HomeWidgetChrome.themePrimaryHex(themeID: "zallaRed", useCustom: true, customHex: "#1f8a9e", unlocked: true),
            "1F8A9E"
        )
        let custom = HomeWidgetChrome.resolvedPalette(
            themeID: "zallaRed",
            useCustom: true,
            customHex: "14A3B8",
            unlocked: true
        )
        XCTAssertGreaterThanOrEqual(custom.start.contrastAgainstWhite, HomeWidgetChrome.whiteContrastMinimum)
    }

    func testWeatherCardsStayDistinctAndReadableOnATheme() {
        let sunny = HomeWidgetChrome.weatherPalette(look: .sunny, primaryHex: ZallaThemeID.deepOcean.primaryHex)
        let rain = HomeWidgetChrome.weatherPalette(look: .rain, primaryHex: ZallaThemeID.deepOcean.primaryHex)
        let night = HomeWidgetChrome.weatherPalette(look: .night, primaryHex: ZallaThemeID.deepOcean.primaryHex)
        XCTAssertNotEqual(sunny.start, rain.start)
        XCTAssertNotEqual(rain.start, night.start)
        let redTheme = HomeWidgetChrome.themePalette(primaryHex: ZallaThemeID.zallaRed.primaryHex)
        let redSunny = HomeWidgetChrome.weatherPalette(look: .sunny, primaryHex: ZallaThemeID.zallaRed.primaryHex)
        let sky = HomeWidgetRGB(red: HomeWeatherLook.sunny.gradientStart.red, green: HomeWeatherLook.sunny.gradientStart.green, blue: HomeWeatherLook.sunny.gradientStart.blue)
        XCTAssertLessThan(
            abs(redSunny.start.red - redTheme.start.red) + abs(redSunny.start.blue - redTheme.start.blue),
            abs(redSunny.start.red - sky.red) + abs(redSunny.start.blue - sky.blue)
        )
        for look in HomeWeatherLook.allCases {
            let palette = HomeWidgetChrome.weatherPalette(look: look, primaryHex: ZallaThemeID.arcade.primaryHex)
            XCTAssertGreaterThanOrEqual(palette.start.contrastAgainstWhite, HomeWidgetChrome.whiteContrastMinimum, look.rawValue)
            XCTAssertGreaterThanOrEqual(palette.end.contrastAgainstWhite, HomeWidgetChrome.whiteContrastMinimum, look.rawValue)
        }
        XCTAssertEqual(HomeWidgetChrome.cornerRadius, 22)
    }
}
