import XCTest
@testable import Zalla

final class HomeLayoutTests: XCTestCase {
    /// GeometryReader height inside the safe area, with the address bar at the bottom.
    private let se = CGSize(width: 375, height: 647)
    private let phone16 = CGSize(width: 393, height: 759)
    private let phone17 = CGSize(width: 402, height: 781)
    private let proMax = CGSize(width: 440, height: 860)

    private func reserve(scale: HomeLayout.TypeScale = .regular) -> CGFloat {
        HomeLayout.bottomReserve(chromeInset: 60, typeScale: scale)
    }

    func testStandardPhoneKeepsLibraryOnScreenWithTwoShortcutRows() {
        for canvas in [phone16, phone17, proMax] {
            XCTAssertTrue(
                HomeLayout.libraryFitsWithoutScrolling(
                    availableHeight: canvas.height,
                    availableWidth: canvas.width,
                    bottomReserve: reserve(),
                    shortcutCount: 3,
                    showsSlider: true,
                    showsReminder: false,
                    typeScale: .regular
                ),
                "View library should stay on screen at \(canvas)"
            )
        }
    }

    func testHeroShrinksOnAShortPhoneAndNeverExceedsThePreferredHeight() {
        let seHero = HomeLayout.heroHeight(
            availableHeight: se.height,
            availableWidth: se.width,
            bottomReserve: reserve(),
            shortcutCount: 3,
            showsSlider: true,
            showsReminder: false,
            typeScale: .regular
        )
        let phoneHero = HomeLayout.heroHeight(
            availableHeight: phone17.height,
            availableWidth: phone17.width,
            bottomReserve: reserve(),
            shortcutCount: 3,
            showsSlider: true,
            showsReminder: false,
            typeScale: .regular
        )
        let maxHero = HomeLayout.heroHeight(
            availableHeight: proMax.height,
            availableWidth: proMax.width,
            bottomReserve: reserve(),
            shortcutCount: 3,
            showsSlider: true,
            showsReminder: false,
            typeScale: .regular
        )
        XCTAssertEqual(phoneHero, HomeLayout.preferredHero)
        XCTAssertEqual(maxHero, HomeLayout.preferredHero, "A tall phone should not stretch the empty welcome band")
        XCTAssertLessThan(seHero, phoneHero)
        XCTAssertGreaterThanOrEqual(seHero, HomeLayout.minimumHero)
        XCTAssertLessThan(HomeLayout.preferredHero, 336, "The old 336 point carousel left View library under the bar")
    }

    func testWidgetsKeepAUsableCardOnEveryPhone() {
        for canvas in [se, phone16, phone17, proMax] {
            let hero = HomeLayout.heroHeight(
                availableHeight: canvas.height,
                availableWidth: canvas.width,
                bottomReserve: reserve(),
                shortcutCount: 3,
                showsSlider: true,
                showsReminder: false,
                typeScale: .regular
            )
            XCTAssertGreaterThanOrEqual(hero, HomeLayout.minimumHero, "\(canvas)")
            XCTAssertLessThanOrEqual(hero, HomeLayout.preferredHero, "\(canvas)")
        }
    }

    func testBottomReserveClearsTheFloatingBar() {
        XCTAssertEqual(HomeLayout.bottomReserve(chromeInset: 0, typeScale: .regular), HomeLayout.fallbackBottomChrome + 16)
        XCTAssertEqual(HomeLayout.bottomReserve(chromeInset: 60, typeScale: .regular), 76)
        XCTAssertGreaterThan(
            HomeLayout.bottomReserve(chromeInset: 60, typeScale: .accessibility),
            HomeLayout.bottomReserve(chromeInset: 60, typeScale: .regular)
        )
    }

    func testThreeShortcutsPlusAddMakeTwoRowsOnAPhone() {
        XCTAssertEqual(HomeLayout.shortcutRows(shortcutCount: 3, width: 402), 2)
        XCTAssertEqual(HomeLayout.shortcutRows(shortcutCount: 0, width: 402), 1)
        XCTAssertEqual(HomeLayout.shortcutRows(shortcutCount: 2, width: 402), 1)
    }
}
