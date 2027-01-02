import XCTest

/// Real keyboard checks for the address bar. Unit tests cannot see a main-thread freeze.
final class AddressBarFocusUITests: XCTestCase {
    private var app: XCUIApplication!

    /// Local page with no network. about:blank is a document the browser will show; a top-level data URL is a download.
    private static let localPage = "about:blank"

    override func setUpWithError() throws {
        continueAfterFailure = false
        executionTimeAllowance = 90
        app = XCUIApplication()
    }

    override func tearDownWithError() throws {
        app?.terminate()
        app = nil
    }

    func testHomeSearchKeepsKeyboardWhileTypingAndDeleting() {
        launchApp()
        dismissDefaultBrowserPromptIfNeeded()

        let search = homeSearchField()
        XCTAssertTrue(search.waitForExistence(timeout: 8), "Home search field did not appear")
        search.tap()

        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 5),
            "Keyboard did not appear within 5s after tapping Home search"
        )
        XCTAssertEqual(app.state, .runningForeground, "Zalla stopped running after Home search focused")

        search.typeText("a")
        search.typeText(XCUIKeyboardKey.delete.rawValue)

        XCTAssertTrue(app.keyboards.firstMatch.exists, "Keyboard closed after typing a letter and deleting it")
        XCTAssertEqual(app.state, .runningForeground, "Zalla stopped running after editing Home search")
    }

    func testPageAddressBarSelectsAndKeepsKeyboard() {
        launchApp(openURL: Self.localPage)
        dismissDefaultBrowserPromptIfNeeded()

        XCTAssertTrue(waitForLoadedPage(timeout: 15), "The local page did not load")
        tapAddressBar()

        XCTAssertTrue(
            app.keyboards.firstMatch.waitForExistence(timeout: 5),
            "Keyboard did not appear within 5s after tapping the address bar"
        )
        XCTAssertEqual(app.state, .runningForeground, "Zalla stopped running after the address bar focused")

        let field = app.textFields["Search or website address"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "The address field did not appear")
        let before = (field.value as? String) ?? ""
        XCTAssertFalse(before.isEmpty, "The address field had no URL to replace")
        XCTAssertTrue(
            before.contains("about:blank") || before.contains("data:"),
            "The address field did not show the local page URL"
        )

        let replacement = "zalla-focus"
        field.typeText(replacement)
        let after = (field.value as? String) ?? ""
        XCTAssertEqual(after, replacement, "Typing did not replace the selected address")
        XCTAssertTrue(app.keyboards.firstMatch.exists, "Keyboard closed after replacing the address")
        XCTAssertEqual(app.state, .runningForeground, "Zalla stopped running after editing the address")
    }

    private func launchApp(openURL: String? = nil) {
        var args = [
            "-zallaSkipOnboarding",
            "-zallaSkipRestore",
            "-zallaResetDefaults",
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US"
        ]
        if let openURL {
            args.append("-zallaOpenURL")
            args.append(openURL)
        }
        app.launchArguments = args
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10), "Zalla did not launch")
    }

    private func homeSearchField() -> XCUIElement {
        let field = app.textFields["Search or enter a website"]
        if field.waitForExistence(timeout: 4) { return field }
        return app.descendants(matching: .any)["Search or enter a website"]
    }

    /// A loaded page shows the web view and the Reload control. The address pill is ready once either is on screen.
    private func waitForLoadedPage(timeout: TimeInterval) -> Bool {
        if app.webViews.firstMatch.waitForExistence(timeout: timeout) { return true }
        if app.buttons["Reload"].waitForExistence(timeout: 2) { return true }
        return app.buttons["Stop loading"].exists
    }

    private func tapAddressBar() {
        let bar = app.descendants(matching: .any)["address.bar"]
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "The address bar did not appear")
        if bar.isHittable {
            bar.tap()
        } else {
            bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
    }

    private func dismissDefaultBrowserPromptIfNeeded() {
        let prompt = app.descendants(matching: .any)["defaultBrowser.prompt"]
        guard prompt.waitForExistence(timeout: 1.5) else { return }
        let notNow = app.buttons["Not now"]
        if notNow.exists { notNow.tap() }
    }
}
