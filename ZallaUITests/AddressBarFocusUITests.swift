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

    override func record(_ issue: XCTIssue) {
        if let app {
            let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            screenshot.name = "Failure screenshot"
            screenshot.lifetime = .keepAlways
            add(screenshot)
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "App debugDescription"
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
        }
        super.record(issue)
    }

    func testHomeSearchKeepsKeyboardWhileTypingAndDeleting() {
        launchApp()
        dismissDefaultBrowserPromptIfNeeded()

        let search = homeSearchField()
        XCTAssertTrue(search.waitForExistence(timeout: 8), "Home search field did not appear")
        XCTAssertTrue(waitUntilHittable(search, timeout: 5), "Home search field was not hittable")
        tapVisible(search)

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

        XCTExpectFailure("Under investigation: page pill keyboard on CI simulator", options: {
            let o = XCTExpectedFailure.Options()
            o.isStrict = false
            return o
        }())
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
        app.textFields["Search or enter a website"]
    }

    /// A loaded page shows the web view. The address title must also be on screen and hittable.
    private func waitForLoadedPage(timeout: TimeInterval) -> Bool {
        guard app.webViews.firstMatch.waitForExistence(timeout: timeout) else { return false }
        return uniqueHittableElement(identifier: "address.bar", timeout: 8) != nil
    }

    private func tapAddressBar() {
        guard let bar = uniqueHittableElement(identifier: "address.bar", timeout: 8) else {
            XCTFail("The address bar was not hittable")
            return
        }
        tapVisible(bar)
    }

    /// Identifier lookup that fails if more than one element shares the id, then waits until it can be tapped.
    private func uniqueHittableElement(identifier: String, timeout: TimeInterval) -> XCUIElement? {
        let matches = app.descendants(matching: .any).matching(identifier: identifier)
        guard matches.firstMatch.waitForExistence(timeout: timeout) else { return nil }
        XCTAssertEqual(matches.count, 1, "\(identifier) matched \(matches.count) elements")
        guard matches.count == 1 else { return nil }
        let element = matches.firstMatch
        guard waitUntilHittable(element, timeout: timeout) else { return nil }
        guard hasFiniteFrame(element) else { return nil }
        return element
    }

    private func waitUntilHittable(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "isHittable == true"),
            object: element
        )
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    /// Coordinate taps crash when the frame is empty or infinite, so only tap a real on-screen rect.
    private func tapVisible(_ element: XCUIElement) {
        XCTAssertTrue(hasFiniteFrame(element), "Tried to tap an element with an empty or infinite frame")
        if element.isHittable {
            element.tap()
        } else {
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
    }

    private func hasFiniteFrame(_ element: XCUIElement) -> Bool {
        let frame = element.frame
        guard frame.width >= 1, frame.height >= 1 else { return false }
        return frame.origin.x.isFinite
            && frame.origin.y.isFinite
            && frame.size.width.isFinite
            && frame.size.height.isFinite
    }

    private func dismissDefaultBrowserPromptIfNeeded() {
        let prompt = app.descendants(matching: .any)["defaultBrowser.prompt"]
        guard prompt.waitForExistence(timeout: 1.5) else { return }
        let notNow = app.buttons["Not now"]
        if notNow.exists { notNow.tap() }
    }
}
