import CoreGraphics
import ImageIO
import XCTest

/// Where screenshots and the QA notes go. `#filePath` is the path on the machine that compiled the tests.
enum Shots {
    static let root: URL = {
        if let env = ProcessInfo.processInfo.environment["ZALLA_SCREENSHOT_DIR"], !env.isEmpty {
            return URL(fileURLWithPath: env, isDirectory: true)
        }
        return URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("artifacts/ios-screenshots", isDirectory: true)
    }()

    static var fixtureBase: String {
        let file = root.deletingLastPathComponent().appendingPathComponent("ios-preview-base.txt")
        if let text = try? String(contentsOf: file, encoding: .utf8) {
            let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.hasPrefix("http") { return line }
        }
        return "http://127.0.0.1:8765"
    }
}

final class Notes {
    static let shared = Notes()
    private let url: URL

    private init() {
        try? FileManager.default.createDirectory(at: Shots.root, withIntermediateDirectories: true)
        url = Shots.root.appendingPathComponent("qa-notes.txt")
        if !FileManager.default.fileExists(atPath: url.path) {
            try? Data("Zalla iOS QA notes\n".utf8).write(to: url)
        }
    }

    func line(_ text: String) {
        let row = text + "\n"
        guard let data = row.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            handle.seekToEndOfFile()
            handle.write(data)
        } else {
            try? data.write(to: url)
        }
        print("QA \(text)")
    }
}

struct RGB {
    var r: Double
    var g: Double
    var b: Double
    var text: String { String(format: "%.0f,%.0f,%.0f", r, g, b) }
}

enum Pixels {
    /// Average color of a rectangle. Fractions are 0...1 of the screenshot, origin at the top left.
    static func average(_ data: Data, x0: CGFloat, x1: CGFloat, y0: CGFloat, y1: CGFloat) -> RGB? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let width = image.width
        let height = image.height
        guard width > 8, height > 8 else { return nil }
        let rowBytes = width * 4
        var buffer = [UInt8](repeating: 0, count: height * rowBytes)
        guard let context = CGContext(
            data: &buffer,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: rowBytes,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let left = min(max(Int(CGFloat(width) * x0), 0), width - 1)
        let right = min(max(Int(CGFloat(width) * x1), left + 1), width)
        let top = min(max(Int(CGFloat(height) * y0), 0), height - 1)
        let bottom = min(max(Int(CGFloat(height) * y1), top + 1), height)
        var r = 0.0, g = 0.0, b = 0.0, n = 0.0
        let stepX = max((right - left) / 16, 1)
        let stepY = max((bottom - top) / 8, 1)
        var y = top
        while y < bottom {
            var x = left
            while x < right {
                let i = y * rowBytes + x * 4
                r += Double(buffer[i])
                g += Double(buffer[i + 1])
                b += Double(buffer[i + 2])
                n += 1
                x += stepX
            }
            y += stepY
        }
        guard n > 0 else { return nil }
        return RGB(r: r / n, g: g / n, b: b / n)
    }
}

final class ZallaSession {
    let app = XCUIApplication()
    let notes = Notes.shared
    private(set) var appearance = "dark"

    func launch(
        appearance: String,
        onboarding: Bool = false,
        url: String? = nil,
        privateTab: Bool = false,
        unlock: Bool = false,
        allThemes: Bool = false,
        reset: Bool = true,
        dynamicType: Bool = false,
        interfaceStyle: String? = nil,
        forcePrivateLock: Bool = false,
        clearWebsiteData: Bool = false,
        extraArguments: [String] = []
    ) {
        self.appearance = appearance
        if app.state == .runningForeground || app.state == .runningBackground {
            app.terminate()
        }
        var args = [
            "-zallaSkipRestore",
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US"
        ]
        if reset { args.append("-zallaResetDefaults") }
        if onboarding {
            args.append("-zallaShowOnboarding")
        } else {
            args.append("-zallaSkipOnboarding")
        }
        if unlock || forcePrivateLock { args.append("-zallaDebugUnlock") }
        if forcePrivateLock { args.append("-zallaForcePrivateLock") }
        if clearWebsiteData { args.append("-zallaClearWebsiteData") }
        if allThemes { args.append("-zallaShowAllThemes") }
        if let url {
            args.append(privateTab ? "-zallaOpenPrivateURL" : "-zallaOpenURL")
            args.append(url)
        }
        if dynamicType {
            args.append(contentsOf: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        }
        let style = interfaceStyle ?? (appearance == "dark" ? "Dark" : "Light")
        args.append(contentsOf: ["-zallaAppearance", style])
        args.append(contentsOf: extraArguments)
        app.launchArguments = args
        app.launch()
        _ = app.wait(for: .runningForeground, timeout: 20)
        pause(unlock ? 2.2 : 1.2)
        dismissSystemAlerts()
    }

    func shot(_ area: String, _ name: String) {
        let folder = Shots.root.appendingPathComponent(area, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let safe = name.replacingOccurrences(of: " ", with: "-")
        let file = folder.appendingPathComponent(safe + ".png")
        let screenshot = XCUIScreen.main.screenshot()
        let data = screenshot.pngRepresentation
        do {
            try data.write(to: file)
        } catch {
            notes.line("shot failed \(area)/\(safe): \(error)")
            return
        }
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "\(area)-\(safe)"
        attachment.lifetime = .keepAlways
        XCTContext.runActivity(named: attachment.name ?? safe) { activity in
            activity.add(attachment)
        }
        if let topL = Pixels.average(data, x0: 0.04, x1: 0.22, y0: 0.012, y1: 0.045),
           let topR = Pixels.average(data, x0: 0.78, x1: 0.96, y0: 0.012, y1: 0.045),
           let mid = Pixels.average(data, x0: 0.2, x1: 0.8, y0: 0.42, y1: 0.52),
           let low = Pixels.average(data, x0: 0.15, x1: 0.85, y0: 0.88, y1: 0.93),
           let bot = Pixels.average(data, x0: 0.15, x1: 0.85, y0: 0.965, y1: 0.992) {
            notes.line("EDGE \(area)/\(safe) topL=\(topL.text) topR=\(topR.text) mid=\(mid.text) low=\(low.text) bot=\(bot.text)")
        }
    }

    @discardableResult
    func tap(_ label: String, timeout: TimeInterval = 3) -> Bool {
        if wait(label, timeout: min(timeout, 1.2)) == nil, app.sheets.firstMatch.exists || app.navigationBars["Menu"].exists {
            _ = reveal(label)
        }
        guard let element = wait(label, timeout: timeout) else {
            notes.line("miss tap \(label)")
            return false
        }
        if element.isHittable {
            element.tap()
        } else {
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        return true
    }

    @discardableResult
    func tapContains(_ text: String, timeout: TimeInterval = 3) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        while Date() < end {
            for query in [app.buttons, app.staticTexts, app.cells, app.otherElements, app.switches] {
                let match = query.matching(predicate).firstMatch
                if match.exists {
                    if match.isHittable { match.tap() }
                    else { match.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
                    return true
                }
            }
            pause(0.25)
        }
        notes.line("miss contains \(text)")
        return false
    }

    func exists(_ label: String) -> Bool {
        element(label) != nil
    }

    func element(_ label: String) -> XCUIElement? {
        // A subscript query throws when several controls share a label. firstMatch does not.
        let predicate = NSPredicate(format: "label == %@", label)
        let queries: [XCUIElementQuery] = [
            app.buttons, app.staticTexts, app.textFields, app.switches,
            app.cells, app.links, app.otherElements, app.images
        ]
        for query in queries {
            let match = query.matching(predicate).firstMatch
            if match.exists { return match }
        }
        return nil
    }

    func wait(_ label: String, timeout: TimeInterval) -> XCUIElement? {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if let found = element(label) { return found }
            pause(0.25)
        }
        return nil
    }

    func pause(_ seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }

    func openMenu() -> Bool {
        if app.navigationBars["Menu"].exists { return true }
        // Safari, Classic, and Compact call it Browser menu. Quick Action calls it Menu.
        for label in ["Browser menu", "Menu"] {
            if tap(label, timeout: 3) {
                pause(0.7)
                if app.navigationBars["Menu"].waitForExistence(timeout: 6) { return true }
            }
        }
        return false
    }

    /// Rows near the bottom of a sheet are not in the tree until the list moves.
    func reveal(_ label: String, swipes: Int = 4) -> Bool {
        if element(label) != nil { return true }
        let sheet = app.sheets.firstMatch
        let base: XCUIElement = sheet.exists ? sheet : app
        for _ in 0..<swipes {
            let start = base.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.78))
            let end = base.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.38))
            start.press(forDuration: 0.05, thenDragTo: end)
            pause(0.35)
            if element(label) != nil { return true }
        }
        return false
    }

    func openSettings() -> Bool {
        guard openMenu() else { return false }
        // The header Settings button is on screen as soon as the menu opens, in every toolbar layout.
        if tap("Settings", timeout: 2), app.navigationBars["Settings"].waitForExistence(timeout: 5) {
            pause(0.4)
            return true
        }
        guard reveal("All Settings"), tap("All Settings", timeout: 2) else {
            notes.line("miss All Settings")
            return false
        }
        pause(0.8)
        return app.navigationBars["Settings"].waitForExistence(timeout: 5)
    }

    func back() {
        let nav = app.navigationBars.buttons.firstMatch
        if nav.exists && nav.isHittable {
            nav.tap()
            pause(0.4)
            return
        }
        let back = app.buttons.matching(NSPredicate(format: "label == %@", "Back")).firstMatch
        if back.exists { back.tap(); pause(0.4) }
    }

    func dismissSheet() {
        dismissAlerts()
        // A page can expose a Close control that is covered by the toolbar. Only tap one that can actually be hit,
        // or the test fails on a button the person could not press.
        for title in ["Done", "Cancel", "Close"] {
            let matches = app.buttons.matching(NSPredicate(format: "label == %@", title))
            let count = min(matches.count, 8)
            for index in 0..<count {
                let button = matches.element(boundBy: index)
                guard button.exists, button.isHittable else { continue }
                button.tap()
                pause(0.4)
                return
            }
        }
    }

    func dismissAlerts() {
        let alert = app.alerts.firstMatch
        if alert.exists {
            for title in ["Keep current icon", "Cancel", "OK", "Not Now", "Close", "Later"] {
                let button = alert.buttons.matching(NSPredicate(format: "label == %@", title)).firstMatch
                if button.exists { button.tap(); pause(0.3); return }
            }
            if alert.buttons.firstMatch.exists { alert.buttons.firstMatch.tap() }
        }
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for title in ["Allow", "OK", "Not Now"] {
            let button = springboard.buttons[title]
            if button.exists { button.tap(); pause(0.3) }
        }
    }

    func dismissSystemAlerts() {
        dismissAlerts()
    }

    /// Taps the address pill, replaces the text, and submits.
    @discardableResult
    func openAddress(_ text: String) -> Bool {
        if !tap("Search or website address", timeout: 1) && !tap("Search or enter a website", timeout: 1) {
            // A loaded page shows its title in the pill, not the placeholder.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.92)).tap()
            pause(0.4)
        }
        let field = app.textFields["Search or website address"]
        guard field.waitForExistence(timeout: 4) else {
            notes.line("miss address field for \(text)")
            return false
        }
        field.tap()
        pause(0.3)
        field.typeText(text)
        let go = app.keyboards.buttons["Go"]
        if go.waitForExistence(timeout: 2) {
            go.tap()
        } else if app.buttons["Go"].exists {
            app.buttons["Go"].tap()
        } else {
            field.typeText("\n")
        }
        return true
    }

    @discardableResult
    func waitForWeb(timeout: TimeInterval) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if app.webViews.firstMatch.exists {
                pause(4)
                return true
            }
            pause(0.4)
        }
        notes.line("web view did not appear")
        return false
    }

    func swipePage(up: Bool, times: Int) {
        let web = app.webViews.firstMatch
        let base: XCUIElement = web.exists ? web : app
        for _ in 0..<times {
            let start = base.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.72 : 0.32))
            let end = base.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.28 : 0.78))
            start.press(forDuration: 0.05, thenDragTo: end)
            pause(0.4)
        }
    }

    func pullToRefresh() {
        let web = app.webViews.firstMatch
        guard web.exists else {
            notes.line("pull to refresh: no web view")
            return
        }
        let start = web.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.22))
        let end = web.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.82))
        start.press(forDuration: 0.2, thenDragTo: end)
        pause(3)
    }

    func rotateLandscape() {
        XCUIDevice.shared.orientation = .landscapeLeft
        pause(1.2)
    }

    func rotatePortrait() {
        XCUIDevice.shared.orientation = .portrait
        pause(0.8)
    }

    func scrollTo(_ label: String, swipes: Int = 5) -> Bool {
        if exists(label) { return true }
        for _ in 0..<swipes {
            app.swipeUp()
            pause(0.3)
            if exists(label) { return true }
        }
        return false
    }

    func audit(_ place: String) {
        do {
            try app.performAccessibilityAudit { issue in
                self.notes.line("a11y \(place): \(issue)")
                return true
            }
            notes.line("a11y \(place): audit finished")
        } catch {
            notes.line("a11y \(place) could not run: \(error)")
        }
    }
}

class ZallaUITestCase: XCTestCase {
    let session = ZallaSession()

    override func setUpWithError() throws {
        continueAfterFailure = true
        executionTimeAllowance = 2400
    }

    override func tearDownWithError() throws {
        session.rotatePortrait()
        session.app.terminate()
    }
}
