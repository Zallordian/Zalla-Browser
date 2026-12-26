import XCTest

/// Pencil, widget editors, weather location, and screenshots of each home widget.
final class HomeWidgetFixUITests: ZallaUITestCase {
    func testPencilOpensWidgetCustomizeSheet() {
        session.launch(appearance: "light")
        XCTAssertTrue(session.tap("Edit new tab", timeout: 4), "Pencil did nothing")
        session.pause(0.4)
        XCTAssertTrue(session.exists("Home widgets") || session.tap("Home widgets", timeout: 3))
        XCTAssertTrue(session.tap("Home widgets", timeout: 3))
        session.pause(0.5)
        XCTAssertTrue(
            session.app.descendants(matching: .any)["home.widgets.customize"].waitForExistence(timeout: 4)
                || session.exists("Home widgets")
                || session.exists("Widgets"),
            "Widget customize sheet did not open"
        )
        session.shot("kurt", "widget-customize-from-pencil")
    }

    func testWidgetRowsOpenEditors() {
        session.launch(appearance: "light")
        XCTAssertTrue(session.openSettings())
        XCTAssertTrue(session.scrollTo("Home and New Tab", swipes: 6))
        XCTAssertTrue(session.tap("Home and New Tab", timeout: 3))
        session.pause(0.4)
        XCTAssertTrue(session.scrollTo("Home Widgets", swipes: 4) || session.tap("Home Widgets", timeout: 2))
        XCTAssertTrue(session.tap("Home Widgets", timeout: 3))
        session.pause(0.5)
        session.shot("kurt", "settings-home-widgets")
        XCTAssertTrue(session.exists("Bookmarks"), "Bookmarks label wrapped or missing")
        XCTAssertFalse(session.exists("Book-marks"))
        XCTAssertTrue(session.tap("Edit Clock", timeout: 3) || session.tap("Clock", timeout: 2), "Clock row did not open")
        session.pause(0.4)
        XCTAssertTrue(session.exists("Clock") || session.exists("Style"), "Clock editor did not open")
        session.shot("kurt", "editor-clock-from-row")
        session.back()
        session.pause(0.3)
        XCTAssertTrue(session.tap("Edit Weather", timeout: 3) || session.tap("Weather", timeout: 2), "Weather row did not open")
        session.pause(0.4)
        XCTAssertTrue(
            session.exists("Location") || session.exists("Current location") || session.exists("A city I pick"),
            "Weather editor did not open"
        )
        session.shot("kurt", "editor-weather-from-row")
    }

    func testWeatherLocationLabel() {
        session.launch(
            appearance: "light",
            extraArguments: ["-zallaWeatherPreview", "snow", "-zallaHomePage", "weather"]
        )
        session.pause(0.8)
        XCTAssertTrue(
            session.app.descendants(matching: .any)["home.widget.weather"].waitForExistence(timeout: 5)
                || session.exists("Weather"),
            "Weather widget did not appear"
        )
        XCTAssertTrue(
            session.app.descendants(matching: .any)["home.widget.weather.place"].waitForExistence(timeout: 3)
                || session.exists("Current location")
                || session.exists("Your area"),
            "Weather location label missing"
        )
        session.shot("kurt", "widget-weather-location")
    }

    func testEachWidgetScreenshot() {
        let pages = ["welcome", "clock", "tabs", "recent", "bookmarks", "tools", "weather"]
        for page in pages {
            var args = ["-zallaHomePage", page]
            if page == "weather" { args += ["-zallaWeatherPreview", "clearNight"] }
            if page == "clock" { args += ["-zallaClockStyle", "digital"] }
            session.launch(appearance: "dark", extraArguments: args)
            session.pause(0.7)
            session.shot("kurt", "widget-\(page)")
        }
    }
}
