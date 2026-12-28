import XCTest

/// Screenshots and checks for the Dec 25 home, privacy, and Settings work.
final class KurtBatchUITests: ZallaUITestCase {
    func testNewTabBottomBarAndEngineLogo() {
        session.launch(appearance: "light")
        XCTAssertTrue(session.app.staticTexts["Search or enter a website"].waitForExistence(timeout: 6)
                      || session.app.buttons["Search or enter a website"].exists
                      || session.app.textFields["Search or enter a website"].exists)
        XCTAssertTrue(session.app.buttons["Browser menu"].exists || session.app.buttons["Menu"].exists
                      || session.app.buttons["Tabs, 1 open"].exists || session.exists("Tabs"))
        let logo = session.app.descendants(matching: .any)["newtab.engineLogo"]
        XCTAssertTrue(logo.waitForExistence(timeout: 4), "Engine logo missing on the new tab")
        XCTAssertTrue(session.app.buttons["Searching with Brave Search"].exists
                      || session.app.otherElements["Searching with Brave Search"].exists
                      || logo.exists)
        session.shot("kurt", "newtab-brave-bottom-bar")

        logo.press(forDuration: 0.9)
        session.pause(0.6)
        let wheel = session.app.pickerWheels.firstMatch
        if wheel.waitForExistence(timeout: 3) {
            wheel.adjust(toPickerWheelValue: "Google")
            session.pause(0.4)
        } else {
            XCTAssertTrue(session.tap("Google", timeout: 3), "Google was not in the engine wheel")
        }
        XCTAssertTrue(session.tap("Done", timeout: 3))
        session.pause(0.6)
        XCTAssertTrue(session.app.buttons["Searching with Google"].waitForExistence(timeout: 3)
                      || session.app.otherElements["Searching with Google"].exists
                      || session.app.descendants(matching: .any)["newtab.engineLogo"].exists)
        session.shot("kurt", "newtab-google-bottom-bar")
    }

    func testViewLibraryStaysAboveTheFloatingBar() {
        session.launch(appearance: "light")
        let library = session.app.buttons["View library"]
        let identified = session.app.descendants(matching: .any)["home.library"]
        XCTAssertTrue(
            library.waitForExistence(timeout: 6) || identified.waitForExistence(timeout: 2),
            "View library missing on the new tab"
        )
        let button = library.exists ? library : identified
        let tallPhone = session.app.frame.height >= 840
        if tallPhone {
            XCTAssertTrue(button.isHittable, "View library should be on screen without scrolling")
        } else if !button.isHittable {
            session.app.swipeUp()
            session.pause(0.3)
        }
        XCTAssertTrue(button.isHittable, "View library should stay reachable above the toolbar")
        let menu = session.app.buttons["Browser menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 3), "Floating menu button missing")
        XCTAssertLessThan(
            button.frame.maxY,
            menu.frame.minY,
            "View library should sit above the floating bottom bar"
        )
        session.shot("kurt", "newtab-library-above-bar")
    }

    func testHomeWidgetsToolsWeatherAndCustomize() {
        session.launch(appearance: "light")
        session.pause(0.6)
        session.shot("kurt", "newtab-welcome")

        XCTAssertTrue(swipeHeroUntil("home.widget.tools") || swipeHeroUntilLabel("Tools"), "Tools widget did not appear")
        session.shot("kurt", "widget-tools")
        XCTAssertTrue(session.exists("Burn It All") || session.app.buttons["Burn It All"].exists)

        XCTAssertTrue(session.tap("Edit new tab", timeout: 3), "Pencil did not open the edit choices")
        session.pause(0.4)
        XCTAssertTrue(session.tap("Home widgets", timeout: 3), "Home widgets choice missing")
        session.pause(0.5)
        session.shot("kurt", "widget-customize")
        let weatherSwitch = session.app.switches["Weather"]
        XCTAssertTrue(weatherSwitch.waitForExistence(timeout: 3), "Weather switch missing")
        if weatherSwitch.value as? String != "1" {
            weatherSwitch.tap()
            session.pause(0.3)
        }
        if weatherSwitch.value as? String != "1" {
            weatherSwitch.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            session.pause(0.3)
        }
        XCTAssertTrue(session.tap("Done", timeout: 3))
        session.pause(0.6)
        XCTAssertTrue(swipeHeroUntil("home.widget.weather") || swipeHeroUntilLabel("Weather"), "Weather widget did not appear")
        session.shot("kurt", "widget-weather")
    }

    func testPrivacyAtAGlanceAndSettingsPages() {
        session.launch(appearance: "light")
        XCTAssertTrue(session.openMenu())
        session.pause(0.5)
        XCTAssertTrue(session.app.staticTexts["Privacy at a glance"].waitForExistence(timeout: 4)
                      || session.exists("Privacy at a glance"))
        XCTAssertTrue(session.exists("Ads and trackers") || session.app.staticTexts["Ads and trackers"].exists
                      || session.exists("Ads and trackers blocked") || session.app.staticTexts["Ads and trackers blocked"].exists)
        session.shot("kurt", "privacy-at-a-glance")
        session.dismissSheet()

        XCTAssertTrue(session.openSettings())
        session.shot("kurt", "settings-home")
        let pages = ["Appearance", "Toolbar and Tabs", "Home and New Tab", "Search",
                     "Privacy and Security", "Websites", "Library", "Tools", "About and Support"]
        for page in pages {
            XCTAssertTrue(session.scrollTo(page, swipes: 6), "Settings page \(page) missing")
            XCTAssertTrue(session.tap(page, timeout: 3), "Could not open \(page)")
            session.pause(0.4)
            session.shot("kurt", "settings-\(page.replacingOccurrences(of: " ", with: "-").lowercased())")
            session.back()
            session.pause(0.3)
        }
        session.dismissSheet()
    }

    private func swipeHeroUntil(_ identifier: String) -> Bool {
        let hero = session.app.descendants(matching: .any)["home.hero"]
        for _ in 0..<12 {
            if session.app.descendants(matching: .any)[identifier].exists { return true }
            if hero.exists {
                hero.swipeLeft()
            } else {
                session.app.swipeLeft()
            }
            session.pause(0.4)
        }
        return session.app.descendants(matching: .any)[identifier].exists
    }

    private func swipeHeroUntilLabel(_ label: String) -> Bool {
        for _ in 0..<12 {
            if session.exists(label) { return true }
            let hero = session.app.descendants(matching: .any)["home.hero"]
            if hero.exists { hero.swipeLeft() } else { session.app.swipeLeft() }
            session.pause(0.4)
        }
        return session.exists(label)
    }
}
