import XCTest
@testable import Zalla

final class PolishPackTests: XCTestCase {
    func testWinterHolidaysIsFreeAndInSeasonInDecember() {
        XCTAssertFalse(ZallaThemeID.winterHolidays.requiresUnlock)
        XCTAssertFalse(AppIconPreference.winterHolidays.requiresUnlock)
        XCTAssertTrue(ZallaThemeID.winterHolidays.isSeasonal)
        XCTAssertEqual(ZallaThemeID.winterHolidays.displayName, "Winter Holidays")
        XCTAssertEqual(AppIconPreference.winterHolidays.displayName, "Winter Holidays")
        XCTAssertEqual(AppIconPreference.winterHolidays.alternateIconName, "AppIconWinterHolidays")
        XCTAssertEqual(ZallaThemeID.winterHolidays.suggestedAppIcon, .winterHolidays)
        let december = SeasonDay(year: 2026, month: 12, day: 11)
        XCTAssertTrue(SeasonalWindows.isAvailable(.winterHolidays, on: december))
        XCTAssertTrue(SeasonalWindows.canPick(.winterHolidays, on: december))
        XCTAssertEqual(SeasonalFlair.kind(for: .winterHolidays), .snowfall)
        let theme = ZallaTheme.theme(for: .winterHolidays)
        XCTAssertEqual(theme.id, .winterHolidays)
        XCTAssertEqual(ZallaThemeID.winterHolidays.primaryHex, "1F8A4C")
    }

    func testWinterHolidaysEndsAfterJanuarySixth() {
        XCTAssertTrue(SeasonalWindows.isAvailable(.winterHolidays, on: SeasonDay(year: 2027, month: 1, day: 6)))
        XCTAssertFalse(SeasonalWindows.isAvailable(.winterHolidays, on: SeasonDay(year: 2027, month: 1, day: 7)))
        XCTAssertFalse(SeasonalWindows.isAvailable(.winterHolidays, on: SeasonDay(year: 2026, month: 11, day: 30)))
    }

    func testReviewPromptWaitsForRealUseAndAsksOncePerVersion() {
        XCTAssertFalse(ReviewPrompt.shouldAsk(sessions: 2, pages: 20, askedVersion: nil, currentVersion: "1.0.1", isPrivate: false, isOnboarding: false, suppressed: false))
        XCTAssertFalse(ReviewPrompt.shouldAsk(sessions: 3, pages: 9, askedVersion: nil, currentVersion: "1.0.1", isPrivate: false, isOnboarding: false, suppressed: false))
        XCTAssertTrue(ReviewPrompt.shouldAsk(sessions: 3, pages: 10, askedVersion: nil, currentVersion: "1.0.1", isPrivate: false, isOnboarding: false, suppressed: false))
        XCTAssertFalse(ReviewPrompt.shouldAsk(sessions: 5, pages: 20, askedVersion: "1.0.1", currentVersion: "1.0.1", isPrivate: false, isOnboarding: false, suppressed: false))
        XCTAssertTrue(ReviewPrompt.shouldAsk(sessions: 5, pages: 20, askedVersion: "1.0", currentVersion: "1.0.1", isPrivate: false, isOnboarding: false, suppressed: false))
        XCTAssertFalse(ReviewPrompt.shouldAsk(sessions: 5, pages: 20, askedVersion: nil, currentVersion: "1.0.1", isPrivate: true, isOnboarding: false, suppressed: false))
        XCTAssertFalse(ReviewPrompt.shouldAsk(sessions: 5, pages: 20, askedVersion: nil, currentVersion: "1.0.1", isPrivate: false, isOnboarding: true, suppressed: false))
        XCTAssertFalse(ReviewPrompt.shouldAsk(sessions: 5, pages: 20, askedVersion: nil, currentVersion: "1.0.1", isPrivate: false, isOnboarding: false, suppressed: true))
    }

    func testTabSearchStaysInsideOneKind() {
        let tabs = [
            TabSearchItem(title: "Zalla", url: "https://zalla.example", isPrivate: false),
            TabSearchItem(title: "Notes", url: "https://example.com/notes", isPrivate: false),
            TabSearchItem(title: "Secret Zalla", url: "https://private.example", isPrivate: true)
        ]
        XCTAssertEqual(TabSearch.filter(tabs, query: "", isPrivate: false).map(\.title), ["Zalla", "Notes"])
        XCTAssertEqual(TabSearch.filter(tabs, query: "zalla", isPrivate: false).map(\.title), ["Zalla"])
        XCTAssertEqual(TabSearch.filter(tabs, query: "zalla", isPrivate: true).map(\.title), ["Secret Zalla"])
        XCTAssertEqual(TabSearch.filter(tabs, query: "notes", isPrivate: true).map(\.title), [])
        XCTAssertEqual(TabSearch.filter(tabs, query: "example.com", isPrivate: false).map(\.title), ["Notes"])
    }

    func testCalculatorAndConversionsStayOnDevice() {
        XCTAssertEqual(InstantAnswer.parse("45*3")?.text, "135")
        XCTAssertEqual(InstantAnswer.parse("(12 + 8) / 4")?.text, "5")
        XCTAssertEqual(InstantAnswer.parse("15% of 80")?.text, "12")
        XCTAssertEqual(InstantAnswer.parse("12 oz to g")?.text, "340.19 g")
        XCTAssertEqual(InstantAnswer.parse("68 f to c")?.text, "20 °C")
        XCTAssertEqual(InstantAnswer.parse("5 mi to km")?.text, "8.05 km")
        XCTAssertEqual(InstantAnswer.parse("10 lb to kg")?.text, "4.54 kg")
        XCTAssertEqual(InstantAnswer.parse("100 cm to in")?.text, "39.37 in")
        XCTAssertEqual(InstantAnswer.parse("60 mph to km/h")?.text, "96.56 km/h")
        XCTAssertEqual(InstantAnswer.parse("1 mb to kb")?.text, "1000 KB")
        XCTAssertNil(InstantAnswer.parse("zalla browser"))
        XCTAssertNil(InstantAnswer.parse("1/0"))
    }
}
