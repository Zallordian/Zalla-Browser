import XCTest

/// Screenshots for the clock styles, weather effects, and weather settings.
/// Capture can be flaky on the simulator, so a missed shot does not fail the run.
final class ClockWeatherUITests: ZallaUITestCase {
    func testClockDigitalAndAnalog() {
        session.launch(
            appearance: "light",
            extraArguments: ["-zallaClockStyle", "digital", "-zallaHomePage", "clock"]
        )
        session.pause(0.8)
        XCTAssertTrue(
            session.app.descendants(matching: .any)["home.widget.clock"].waitForExistence(timeout: 5)
                || session.exists("Clock"),
            "Clock widget did not appear"
        )
        session.shot("kurt", "widget-clock-digital")

        session.launch(
            appearance: "light",
            extraArguments: ["-zallaClockStyle", "analog", "-zallaHomePage", "clock"]
        )
        session.pause(0.8)
        XCTAssertTrue(
            session.app.descendants(matching: .any)["home.widget.clock"].waitForExistence(timeout: 5)
                || session.exists("Clock"),
            "Analog clock widget did not appear"
        )
        session.shot("kurt", "widget-clock-analog")
    }

    func testWeatherSnowAndClearNight() {
        session.launch(
            appearance: "light",
            extraArguments: ["-zallaWeatherPreview", "sunny", "-zallaHomePage", "weather"]
        )
        session.pause(0.8)
        XCTAssertTrue(
            session.app.descendants(matching: .any)["home.widget.weather"].waitForExistence(timeout: 5)
                || session.exists("Weather"),
            "Sunny weather widget did not appear"
        )
        session.shot("kurt", "widget-weather-sunny")

        session.launch(
            appearance: "light",
            extraArguments: ["-zallaWeatherPreview", "snow", "-zallaHomePage", "weather"]
        )
        session.pause(0.8)
        XCTAssertTrue(
            session.app.descendants(matching: .any)["home.widget.weather"].waitForExistence(timeout: 5)
                || session.exists("Weather"),
            "Snow weather widget did not appear"
        )
        session.shot("kurt", "widget-weather-snow")

        session.launch(
            appearance: "dark",
            extraArguments: ["-zallaWeatherPreview", "clearNight", "-zallaHomePage", "weather"]
        )
        session.pause(0.8)
        XCTAssertTrue(
            session.app.descendants(matching: .any)["home.widget.weather"].waitForExistence(timeout: 5)
                || session.exists("Weather"),
            "Clear night weather widget did not appear"
        )
        session.shot("kurt", "widget-weather-clear-night")

        session.launch(
            appearance: "light",
            extraArguments: ["-zallaWeatherPreview", "rain", "-zallaHomePage", "weather"]
        )
        session.pause(0.8)
        XCTAssertTrue(
            session.app.descendants(matching: .any)["home.widget.weather"].waitForExistence(timeout: 5)
                || session.exists("Weather"),
            "Rain weather widget did not appear"
        )
        session.shot("kurt", "widget-weather-rain")
    }

    func testWeatherSettingsScreen() {
        session.launch(appearance: "light")
        XCTAssertTrue(session.openSettings())
        XCTAssertTrue(session.scrollTo("Home and New Tab", swipes: 6))
        XCTAssertTrue(session.tap("Home and New Tab", timeout: 3))
        session.pause(0.4)
        XCTAssertTrue(session.scrollTo("Weather", swipes: 4) || session.tap("Weather", timeout: 2))
        XCTAssertTrue(session.tap("Weather", timeout: 3), "Weather settings row missing")
        session.pause(0.5)
        XCTAssertTrue(
            session.app.descendants(matching: .any)["settings.weather"].waitForExistence(timeout: 4)
                || session.exists("Weather widget")
                || session.exists("Current location"),
            "Weather settings did not open"
        )
        session.shot("kurt", "settings-weather")
    }

    func testWidgetEditorsFromCustomizePanel() {
        session.launch(appearance: "light")
        XCTAssertTrue(session.tap("Edit new tab", timeout: 3))
        session.pause(0.4)
        XCTAssertTrue(session.tap("Home widgets", timeout: 3))
        session.pause(0.5)
        session.shot("kurt", "widget-customize-editors")
        if session.tap("Edit Clock", timeout: 3) {
            session.pause(0.5)
            session.shot("kurt", "editor-clock")
            session.back()
            session.pause(0.3)
        }
        if session.tap("Edit Tools", timeout: 3) {
            session.pause(0.5)
            session.shot("kurt", "editor-tools")
            session.back()
            session.pause(0.3)
        }
        if session.tap("Edit Weather", timeout: 3) {
            session.pause(0.5)
            session.shot("kurt", "editor-weather")
        }
    }
}
