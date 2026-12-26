import XCTest

/// Best effort screenshots for the premium upgrade batch. Failures here should not hide a green unit test run
/// if the simulator cannot reach a page, but the suite still records what it can.
final class PremiumUpgradeUITests: ZallaUITestCase {
    func testBurnReaderDarkAndTranslateShots() {
        session.launch(appearance: "light")
        session.pause(0.5)

        if session.tap("Browser menu", timeout: 3) || session.tap("Menu", timeout: 2) {
            session.pause(0.4)
            if session.app.buttons["Translate Page"].waitForExistence(timeout: 2) {
                session.shot("premium", "menu-translate")
            }
            if session.app.buttons["Dark Mode for This Site"].exists {
                session.shot("premium", "menu-dark-mode")
            }
            if session.app.buttons["Reader Mode"].exists {
                session.tap("Reader Mode", timeout: 2)
                session.pause(0.8)
                if session.app.buttons["Reader settings"].waitForExistence(timeout: 3) {
                    session.shot("premium", "reader")
                    session.tap("Reader settings", timeout: 2)
                    session.pause(0.4)
                    session.shot("premium", "reader-settings")
                }
            }
        }

        session.launch(appearance: "dark")
        session.pause(0.4)
        if session.tap("Burn It All", timeout: 3) || session.tap("Browser menu", timeout: 2) {
            if session.app.buttons["Burn It All"].exists {
                session.tap("Burn It All", timeout: 2)
            }
            let confirm = session.app.alerts.buttons["Burn It All"]
            if confirm.waitForExistence(timeout: 3) {
                confirm.tap()
                session.pause(1.1)
                session.shot("premium", "burn-mid")
                session.pause(1.6)
                session.shot("premium", "burn-finish")
            }
        }
    }
}
