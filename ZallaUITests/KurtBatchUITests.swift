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

        if logo.exists {
            logo.press(forDuration: 0.9)
            session.pause(0.6)
            if session.tap("Google", timeout: 3) {
                _ = session.tap("Done", timeout: 2)
                session.pause(0.5)
            } else {
                session.dismissSheet()
            }
        }
        session.shot("kurt", "newtab-google-bottom-bar")
    }

    func testHomeWidgetsToolsWeatherAndCustomize() {
        session.launch(appearance: "light")
        session.pause(0.6)
        session.shot("kurt", "newtab-welcome")

        // Swipe the hero to later widgets. Tools is on by default after Welcome and Tabs.
        for _ in 0..<4 {
            session.app.swipeLeft()
            session.pause(0.4)
        }
        if session.app.staticTexts["Tools"].waitForExistence(timeout: 2) || session.exists("Tools") {
            session.shot("kurt", "widget-tools")
            XCTAssertTrue(session.exists("Burn It All") || session.app.buttons["Burn It All"].exists)
        } else {
            session.notes.line("miss Tools widget")
            session.shot("kurt", "widget-tools-miss")
        }

        XCTAssertTrue(session.tap("Edit new tab", timeout: 3))
        session.pause(0.4)
        XCTAssertTrue(session.tap("Home widgets", timeout: 3))
        session.pause(0.5)
        session.shot("kurt", "widget-customize")
        if session.app.switches["Weather"].exists {
            session.app.switches["Weather"].tap()
            session.pause(0.3)
        } else {
            _ = session.tap("Weather", timeout: 2)
        }
        session.dismissSheet()
        session.pause(0.5)
        for _ in 0..<5 {
            session.app.swipeLeft()
            session.pause(0.35)
        }
        session.shot("kurt", "widget-weather")
        session.dismissSheet()
    }

    func testPrivacyAtAGlanceAndSettingsPages() {
        session.launch(appearance: "light")
        XCTAssertTrue(session.openMenu())
        session.pause(0.5)
        XCTAssertTrue(session.app.staticTexts["Privacy at a glance"].waitForExistence(timeout: 4)
                      || session.exists("Privacy at a glance"))
        session.shot("kurt", "privacy-at-a-glance")
        session.dismissSheet()

        XCTAssertTrue(session.openSettings())
        session.shot("kurt", "settings-home")
        let pages = ["Library", "Appearance", "Toolbar and Tabs", "Home and New Tab", "Search",
                     "Privacy and Security", "Websites", "Tools", "About and Support"]
        for page in pages {
            if session.tap(page, timeout: 3) {
                session.pause(0.4)
                session.shot("kurt", "settings-\(page.replacingOccurrences(of: " ", with: "-").lowercased())")
                session.back()
            } else {
                session.notes.line("miss settings page \(page)")
            }
        }
        session.dismissSheet()
    }
}
