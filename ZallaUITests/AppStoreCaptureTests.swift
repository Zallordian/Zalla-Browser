import UIKit
import XCTest

/// App Store captures for the simulator preview. Test-only: it drives the shipping UI and writes PNGs.
/// The preview script runs this class on its own, after the status bar is set to 9:41.
final class AppStoreCaptureTests: ZallaUITestCase {
    private static let burnFrames = (1...8).map { "burn-sample-\($0)" }

    override func setUpWithError() throws {
        try super.setUpWithError()
        // Keep going after a miss so one screen does not hide the rest of the set.
        continueAfterFailure = true
        executionTimeAllowance = 840
    }

    func testCaptureAppStoreScreens() {
        captureSite()
        captureThemedNewTab(theme: "Space", file: "newtab-space")
        captureThemedNewTab(theme: "Volcano", file: "newtab-volcano")
        captureThemePacks()
        captureAppIcon()
        captureBurn()
        captureThemeList()
        captureSettingsHome()
        capturePrivacy()
        captureMenu()
        capturePaywall()
    }

    private func captureSite() {
        session.launch(appearance: "dark", url: "https://zalla.gg")
        XCTAssertTrue(session.waitForWeb(timeout: 20), "zalla.gg did not load")
        session.swipePage(up: false, times: 2)
        session.pause(0.6)
        save("zalla-gg")
    }

    private func captureThemedNewTab(theme: String, file: String) {
        session.launch(appearance: "dark", unlock: true, allThemes: true)
        XCTAssertTrue(applyTheme(theme), "Could not apply \(theme)")
        guard closeSettings() else {
            XCTFail("Settings stayed open after applying \(theme)")
            return
        }
        // Pack transitions play for about a second. Wait until the new tab is still again.
        session.pause(2.0)
        guard newTabIsShowing() else {
            XCTFail("The \(theme) new tab is not showing")
            return
        }
        save(file)
    }

    private func captureThemePacks() {
        session.launch(appearance: "dark", unlock: true, allThemes: true)
        XCTAssertTrue(openThemeList(), "Theme list did not open")
        XCTAssertTrue(openThemePacks(), "Theme packs did not open")
        session.pause(0.6)
        XCTAssertTrue(session.app.navigationBars["Theme packs"].waitForExistence(timeout: 4))
        for _ in 0..<3 { session.app.swipeDown() }
        session.pause(0.3)
        XCTAssertTrue(session.app.staticTexts["Space"].waitForExistence(timeout: 3), "Space pack is missing")
        XCTAssertTrue(session.app.staticTexts["Jungle"].exists, "Jungle pack is missing")
        XCTAssertTrue(session.app.staticTexts["Volcano"].exists, "Volcano pack is missing")
        save("theme-packs")
    }

    private func captureAppIcon() {
        session.launch(appearance: "dark", unlock: true, allThemes: true)
        XCTAssertTrue(session.openSettings(), "Settings did not open")
        XCTAssertTrue(openPage("Appearance"), "Appearance did not open")
        XCTAssertTrue(session.tap("Change App Icon", timeout: 4) || session.reveal("Change App Icon", swipes: 4) && session.tap("Change App Icon", timeout: 3), "App Icon did not open")
        session.pause(0.5)
        XCTAssertTrue(session.app.navigationBars["App Icon"].waitForExistence(timeout: 4))
        for _ in 0..<3 { session.app.swipeDown() }
        session.pause(0.3)
        save("app-icon")
    }

    private func captureBurn() {
        session.launch(appearance: "dark", unlock: true, allThemes: true)
        XCTAssertTrue(applyTheme("Volcano"), "Could not apply Volcano before Burn It All")
        guard closeSettings() else {
            XCTFail("Settings stayed open before Burn It All")
            return
        }
        session.pause(2.0)
        guard newTabIsShowing() else {
            XCTFail("The Volcano new tab is not showing before Burn It All")
            return
        }
        XCTAssertTrue(session.tapContains("Tabs,", timeout: 4) || session.tap("Tabs", timeout: 2), "Tabs did not open")
        session.pause(0.6)
        guard session.tap("Burn It All", timeout: 4) else {
            XCTFail("Burn It All is missing")
            return
        }
        let confirm = session.app.alerts.buttons["Burn It All"]
        guard confirm.waitForExistence(timeout: 3) else {
            XCTFail("Burn confirmation did not appear")
            return
        }
        // confirm.tap() waits until the app is idle, and the 2.4s fire keeps it busy until
        // the flames are gone. The preview script watches for this marker and captures the
        // simulator while the tap is still waiting.
        let marker = Shots.root.appendingPathComponent("appstore/burn-ready")
        try? FileManager.default.createDirectory(at: marker.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data("ready".utf8).write(to: marker)
        confirm.tap()
        XCTAssertTrue(keepBestBurn(), "No burn frame showed flames over the Volcano tab")
    }

    private func captureThemeList() {
        session.launch(appearance: "dark", unlock: true, allThemes: true)
        XCTAssertTrue(openThemeList(), "Theme list did not open")
        for _ in 0..<8 {
            if visibleTheme("Sahara"), visibleTheme("Lantern"), visibleTheme("Monsoon") { break }
            session.app.swipeUp()
            session.pause(0.25)
        }
        XCTAssertTrue(visibleTheme("Sahara") && visibleTheme("Lantern") && visibleTheme("Monsoon"), "Sahara, Lantern, and Monsoon are not all on screen")
        save("theme-list")
    }

    private func captureSettingsHome() {
        session.launch(appearance: "dark")
        XCTAssertTrue(session.openSettings(), "Settings did not open")
        session.pause(0.4)
        save("settings-home")
    }

    private func capturePrivacy() {
        session.launch(appearance: "dark")
        XCTAssertTrue(session.openSettings(), "Settings did not open")
        XCTAssertTrue(openPage("Privacy and Security"), "Privacy and Security did not open")
        session.pause(0.4)
        save("privacy-security")
    }

    private func captureMenu() {
        session.launch(appearance: "dark")
        session.pause(0.6)
        XCTAssertTrue(session.openMenu(), "The Safari-style menu did not open")
        session.pause(0.4)
        XCTAssertTrue(session.app.buttons["Settings"].waitForExistence(timeout: 3) || session.app.staticTexts["Settings"].exists, "Settings is not at the top of the menu")
        save("menu-bottom")
    }

    private func capturePaywall() {
        session.launch(appearance: "dark")
        XCTAssertTrue(session.openSettings(), "Settings did not open")
        XCTAssertTrue(openPage("About and Support"), "About and Support did not open")
        XCTAssertTrue(session.tap("Zalla Unlock", timeout: 4), "Zalla Unlock did not open")
        let buy = session.app.buttons["Unlock for $1.99"]
        XCTAssertTrue(buy.waitForExistence(timeout: 8), "Unlock for $1.99 is missing")
        session.pause(0.4)
        save("paywall")
    }

    private func openThemeList() -> Bool {
        guard session.openSettings(), openPage("Appearance") else { return false }
        guard session.tap("Theme and Accent", timeout: 4) else { return false }
        session.pause(0.5)
        return session.app.navigationBars["Theme and Accent"].waitForExistence(timeout: 4)
    }

    private func applyTheme(_ name: String) -> Bool {
        guard openThemeList() else { return false }
        let predicate = NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, name + ",")
        session.pause(0.6)
        for _ in 0..<3 {
            session.app.swipeDown()
            session.pause(0.15)
        }
        // Look on the way down the form, then back up. A miss on the first pass used to
        // keep swiping away from a theme that was already above the fold.
        for directionUp in [true, false] {
            for _ in 0..<8 {
                let match = session.app.buttons.matching(predicate).allElementsBoundByIndex.first { $0.exists && $0.isHittable }
                if let match {
                    match.tap()
                    session.pause(0.6)
                    _ = session.tap("Keep current icon", timeout: 2)
                    session.dismissAlerts()
                    return true
                }
                if directionUp {
                    session.app.swipeUp()
                } else {
                    session.app.swipeDown()
                }
                session.pause(0.2)
            }
        }
        return false
    }

    /// Done is only on the Settings home screen. Nested pages, including Theme and Accent, use Back.
    private func closeSettings() -> Bool {
        let keep = session.app.alerts.buttons["Keep current icon"]
        if keep.waitForExistence(timeout: 1) {
            keep.tap()
            session.pause(0.3)
        }
        // The theme transition can cover the navigation bar for about a second.
        session.pause(0.8)
        for _ in 0..<5 {
            if session.app.buttons["Done"].exists { break }
            guard settingsSheetIsOpen() else { break }
            session.back()
        }
        let done = session.app.buttons["Done"]
        guard done.waitForExistence(timeout: 3) else { return false }
        if done.isHittable {
            done.tap()
        } else {
            done.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        session.pause(0.6)
        return !settingsSheetIsOpen()
    }

    private func settingsSheetIsOpen() -> Bool {
        session.app.navigationBars["Settings"].exists
            || session.app.navigationBars["Appearance"].exists
            || session.app.navigationBars["Theme and Accent"].exists
            || session.app.navigationBars["Theme packs"].exists
            || session.app.navigationBars["App Icon"].exists
    }

    private func newTabIsShowing() -> Bool {
        session.app.staticTexts["Search or enter a website"].waitForExistence(timeout: 3)
            || session.app.buttons["Search or website address"].exists
            || session.app.textFields["Search or website address"].exists
    }

    /// Explore theme packs sits under the seasonal row, below the first screen.
    private func openThemePacks() -> Bool {
        if session.tap("Explore theme packs", timeout: 1.2) { return true }
        for _ in 0..<6 {
            session.app.swipeUp()
            session.pause(0.3)
            if session.tap("Explore theme packs", timeout: 1.5) { return true }
        }
        return false
    }

    private func openPage(_ title: String) -> Bool {
        if session.tap(title, timeout: 2) { return true }
        for _ in 0..<6 {
            session.app.swipeUp()
            session.pause(0.3)
            if session.tap(title, timeout: 1.5) { return true }
        }
        return false
    }

    private func visibleTheme(_ name: String) -> Bool {
        let predicate = NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, name + ",")
        let match = session.app.buttons.matching(predicate).firstMatch
        return match.exists && match.isHittable
    }

    private func save(_ name: String) {
        session.shot("appstore", name)
        let file = Shots.root.appendingPathComponent("appstore/\(name).png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), "\(name).png was not written")
    }

    /// Picks the burn frame whose flame front is nearest the middle of the screen.
    private func keepBestBurn() -> Bool {
        let folder = Shots.root.appendingPathComponent("appstore", isDirectory: true)
        // The script writes the samples while the confirmation tap is waiting for the fire to finish.
        let lastSample = folder.appendingPathComponent("burn-sample-8.png")
        let deadline = Date().addingTimeInterval(8)
        while Date() < deadline, !FileManager.default.fileExists(atPath: lastSample.path) {
            session.pause(0.2)
        }
        var bestName: String?
        var bestScore = Double.greatestFiniteMagnitude
        for name in Self.burnFrames {
            let file = folder.appendingPathComponent("\(name).png")
            guard let data = try? Data(contentsOf: file), let score = burnScore(data) else { continue }
            if score < bestScore {
                bestScore = score
                bestName = name
            }
        }
        guard let bestName else { return false }
        let source = folder.appendingPathComponent("\(bestName).png")
        let dest = folder.appendingPathComponent("burn-volcano.png")
        try? FileManager.default.removeItem(at: dest)
        do {
            try FileManager.default.copyItem(at: source, to: dest)
        } catch {
            return false
        }
        for name in Self.burnFrames {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent("\(name).png"))
        }
        try? FileManager.default.removeItem(at: folder.appendingPathComponent("burn-ready"))
        return FileManager.default.fileExists(atPath: dest.path)
    }

    private func burnScore(_ data: Data) -> Double? {
        guard let image = UIImage(data: data), let cg = image.cgImage else { return nil }
        let width = cg.width
        let height = cg.height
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
        context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
        func flame(at y: Int) -> Bool {
            var hits = 0
            let samples = 24
            for i in 0..<samples {
                let x = (i * width) / samples
                let o = y * rowBytes + x * 4
                let r = Int(buffer[o]), g = Int(buffer[o + 1]), b = Int(buffer[o + 2])
                if r > 170 && g > 40 && g < 190 && b < 90 && r > g { hits += 1 }
            }
            return hits >= 4
        }
        var flameTop: Int?
        let start = Int(Double(height) * 0.28)
        for y in start..<height {
            if flame(at: y) {
                flameTop = y
                break
            }
        }
        // A clearing screen has no flame front. Do not treat that as a usable frame.
        guard let flameTop else { return nil }
        // The Volcano tab should still be visible above the flames.
        var lit = 0
        let topBand = Int(Double(height) * 0.82)
        for y in stride(from: topBand, to: height, by: 12) {
            let o = y * rowBytes + (width / 2) * 4
            if Int(buffer[o]) + Int(buffer[o + 1]) + Int(buffer[o + 2]) > 40 { lit += 1 }
        }
        guard lit >= 3 else { return nil }
        // Bitmap rows from CGContext.draw are bottom-up, so convert to a top-origin fraction.
        let fromTop = 1 - (Double(flameTop) / Double(height))
        return abs(fromTop - 0.50)
    }
}
