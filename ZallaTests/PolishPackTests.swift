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
        XCTAssertEqual(SeasonalFlair.kind(for: .winterHolidays), .holiday)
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
        XCTAssertFalse(ask(sessions: 2, days: 2, pages: 20, wins: 3))
        XCTAssertFalse(ask(sessions: 3, days: 1, pages: 4, wins: 0))
        XCTAssertTrue(ask(sessions: 3, days: 2, pages: 1, wins: 0))
        XCTAssertTrue(ask(sessions: 1, days: 1, pages: 10, wins: 1))
        XCTAssertFalse(ask(sessions: 1, days: 1, pages: 10, wins: 0))
        XCTAssertFalse(ask(sessions: 5, days: 3, pages: 20, wins: 2, asked: "1.0.2"))
        XCTAssertTrue(ask(sessions: 5, days: 3, pages: 20, wins: 2, asked: "1.0.1"))
        XCTAssertFalse(ask(sessions: 5, days: 3, pages: 20, wins: 2, isPrivate: true))
        XCTAssertFalse(ask(sessions: 5, days: 3, pages: 20, wins: 2, onboarding: true))
        XCTAssertFalse(ask(sessions: 5, days: 3, pages: 20, wins: 2, editing: true))
        XCTAssertFalse(ask(sessions: 5, days: 3, pages: 20, wins: 2, error: true))
        XCTAssertFalse(ask(sessions: 5, days: 3, pages: 20, wins: 2, burned: true))
        XCTAssertFalse(ask(sessions: 5, days: 3, pages: 20, wins: 2, suppressed: true))
    }

    func testReviewPromptCountsSeparateDaysAndHoldsAfterBurn() {
        let defaults = UserDefaults(suiteName: "ReviewPromptTests")!
        defaults.removePersistentDomain(forName: "ReviewPromptTests")
        let day1 = Date(timeIntervalSince1970: 1_800_000_000)
        let day2 = day1.addingTimeInterval(60 * 60 * 26)
        ReviewPrompt.noteSession(in: defaults, now: day1)
        ReviewPrompt.noteSession(in: defaults, now: day1.addingTimeInterval(60))
        XCTAssertEqual(ReviewPrompt.distinctDays(in: defaults), 1)
        ReviewPrompt.noteSession(in: defaults, now: day2)
        XCTAssertEqual(defaults.integer(forKey: ReviewPrompt.sessionsKey), 3)
        XCTAssertEqual(ReviewPrompt.distinctDays(in: defaults), 2)
        ReviewPrompt.noteBurn(in: defaults)
        XCTAssertTrue(defaults.bool(forKey: ReviewPrompt.burnHoldKey))
        ReviewPrompt.noteSession(in: defaults, now: day2.addingTimeInterval(60))
        XCTAssertFalse(defaults.bool(forKey: ReviewPrompt.burnHoldKey))
    }

    private func ask(
        sessions: Int,
        days: Int,
        pages: Int,
        wins: Int,
        asked: String? = nil,
        isPrivate: Bool = false,
        onboarding: Bool = false,
        editing: Bool = false,
        error: Bool = false,
        burned: Bool = false,
        suppressed: Bool = false
    ) -> Bool {
        ReviewPrompt.shouldAsk(
            sessions: sessions,
            days: days,
            pages: pages,
            privacyWins: wins,
            askedVersion: asked,
            currentVersion: "1.0.2",
            isPrivate: isPrivate,
            isOnboarding: onboarding,
            isEditingAddress: editing,
            hasPageError: error,
            burnedThisSession: burned,
            suppressed: suppressed
        )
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
