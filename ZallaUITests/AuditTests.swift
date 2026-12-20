import XCTest

/// The seven items from the code audit. Screenshots and notes are the record. Nothing here changes the app.
final class AuditTests: ZallaUITestCase {
    func test08_auditFindings() {
        executionTimeAllowance = 2200
        popupGutters()
        privateDownload()
        readerBack()
        faceIDAudio()
        pullToRefreshInset()
        toolbarColorFlip()
    }

    func test09_largeImageHold() {
        executionTimeAllowance = 180
        session.notes.line("AUDIT 5 large image hold")
        let url = Shots.fixtureBase + "/huge.html"
        session.launch(appearance: "dark", url: url)
        guard session.waitForWeb(timeout: 12) else {
            session.notes.line("AUDIT 5 couldn't test: huge image page did not load")
            session.shot("audits", "5-huge-missing")
            return
        }
        session.pause(2)
        session.shot("audits", "5-before-hold")
        let web = session.app.webViews.firstMatch
        web.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).press(forDuration: 1.2)
        let export = session.app.navigationBars["Export image"]
        let appeared = export.waitForExistence(timeout: 8) || session.exists("Export image") || session.exists("Save to Photos")
        session.shot("audits", "5-after-hold")
        if session.app.state != .runningForeground {
            session.notes.line("AUDIT 5 app left the foreground after the hold, possible freeze or crash")
        } else if appeared {
            session.notes.line("AUDIT 5 export sheet appeared. Visual check still needed for a freeze.")
            session.dismissSheet()
        } else {
            session.notes.line("AUDIT 5 export sheet did not appear within 8s")
        }
    }

    private func popupGutters() {
        session.notes.line("AUDIT 1 popup gutters")
        let parent = Shots.fixtureBase + "/popup-parent.html"
        session.launch(appearance: "dark", url: parent)
        guard session.waitForWeb(timeout: 12) else {
            session.notes.line("AUDIT 1 couldn't test: parent page did not load")
            return
        }
        session.pause(2)
        session.shot("audits", "1-parent-before")
        let web = session.app.webViews.firstMatch
        web.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.28)).tap()
        session.pause(3)
        session.shot("audits", "1-after-blank-tap")
        if session.tapContains("Tabs,", timeout: 3) {
            session.pause(0.5)
            session.shot("audits", "1-tab-grid")
            session.dismissSheet()
        }
        web.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.48)).tap()
        session.pause(3)
        session.shot("audits", "1-after-window-open")
        session.shot("fixes", "3-popup-parent")
        if session.tapContains("Tabs,", timeout: 3) {
            session.pause(0.6)
            session.shot("audits", "1-tabs-after-open")
            if session.tapContains("PARENT", timeout: 2) || session.tapContains("127.0.0.1", timeout: 2) {
                session.pause(2)
                session.shot("audits", "1-original-tab-after")
            }
            session.dismissSheet()
        }
        session.notes.line("AUDIT 1 also tries a Google result link")
        session.launch(appearance: "dark", url: "https://www.google.com/search?q=zalla+browser&hl=en")
        if session.waitForWeb(timeout: 16) {
            session.pause(4)
            session.shot("audits", "1-google-results")
            let page = session.app.webViews.firstMatch
            let link = page.links.firstMatch
            if page.exists && link.exists && link.isHittable {
                link.tap()
                session.pause(4)
                session.shot("audits", "1-google-after-link")
            } else {
                session.notes.line("AUDIT 1 no hittable link on the Google results page")
            }
        }
    }

    private func privateDownload() {
        session.notes.line("AUDIT 2 private download")
        let url = Shots.fixtureBase + "/sample.txt?download=1"
        session.launch(appearance: "dark", url: url, privateTab: true)
        session.pause(6)
        session.shot("audits", "2-after-download-navigation")
        openDownloads(named: "2-downloads-in-private")
        if session.tapContains("Tabs,", timeout: 3) || session.tap("Tabs", timeout: 2) {
            session.pause(0.5)
            // "Close All" sits in the toolbar. The cards are "Close" plus the tab title.
            let cards = session.app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Close "))
            for _ in 0..<4 {
                let button = cards.firstMatch
                guard button.exists, button.isHittable else { break }
                button.tap()
                session.pause(0.45)
            }
            if session.app.alerts.firstMatch.exists { _ = session.tap("Cancel", timeout: 1) }
            session.shot("audits", "2-after-close-private-tab")
            session.dismissSheet()
        }
        openDownloads(named: "2-downloads-after-close-private")
        if session.openSettings(), session.tap("Privacy and Security") {
            session.scrollTo("Clear Browsing Data", swipes: 5)
            if session.tap("Clear Browsing Data") {
                session.pause(0.4)
                session.shot("audits", "2-clear-confirm")
                if session.tap("Clear browsing data") {
                    session.pause(2)
                    session.shot("audits", "2-after-clear")
                }
            }
        }
        openDownloads(named: "2-downloads-after-clear")
        session.app.terminate()
        session.launch(appearance: "dark", reset: false)
        session.pause(1.5)
        openDownloads(named: "2-downloads-after-relaunch")
    }

    private func openDownloads(named name: String) {
        if session.openMenu(), session.tap("Downloads", timeout: 4) {
            session.pause(0.6)
            session.shot("audits", name)
            let marker = session.exists("private-note.txt") || session.exists("sample.txt") || session.app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "private")).firstMatch.exists
            session.notes.line("AUDIT 2 \(name) file visible=\(marker)")
            if name == "2-downloads-after-close-private" || name == "2-downloads-after-relaunch" {
                session.shot("fixes", "2-private-download")
            }
            session.dismissSheet()
        } else {
            session.notes.line("AUDIT 2 couldn't open Downloads for \(name)")
        }
    }

    private func readerBack() {
        session.notes.line("AUDIT 3 reader back")
        session.launch(appearance: "light", url: "https://en.wikipedia.org/wiki/Web_browser")
        guard session.waitForWeb(timeout: 16) else {
            session.notes.line("AUDIT 3 couldn't test: Wikipedia did not load")
            return
        }
        session.pause(3)
        session.swipePage(up: true, times: 2)
        session.shot("audits", "3-article-scrolled")
        guard session.openMenu(), session.tap("Reader Mode") else {
            session.notes.line("AUDIT 3 couldn't test: Reader Mode was not offered")
            return
        }
        session.pause(2.5)
        session.shot("audits", "3-reader-top")
        session.shot("fixes", "7-reader")
        session.swipePage(up: true, times: 4)
        session.shot("audits", "3-reader-scrolled")
        guard session.openMenu(), session.tap("Exit Reader") else {
            session.notes.line("AUDIT 3 Exit Reader was not offered")
            return
        }
        session.pause(3)
        session.shot("audits", "3-after-exit-reader")
        if session.app.buttons["Back"].waitForExistence(timeout: 3) {
            session.app.buttons["Back"].tap()
            session.pause(2)
            session.shot("audits", "3-after-back")
            if session.app.buttons["Back"].exists {
                session.app.buttons["Back"].tap()
                session.pause(2)
                session.shot("audits", "3-after-second-back")
            }
        } else {
            session.notes.line("AUDIT 3 Back was not on screen after leaving reader")
        }
    }

    private func faceIDAudio() {
        session.notes.line("AUDIT 4 face id audio. Biometry is enrolled by the workflow before the tests.")
        session.launch(appearance: "dark", url: Shots.fixtureBase + "/video.html", privateTab: true, unlock: true)
        _ = session.waitForWeb(timeout: 12)
        session.pause(2)
        _ = session.tap("Play video", timeout: 2)
        let web = session.app.webViews.firstMatch
        if web.exists {
            web.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)).tap()
        }
        session.pause(1)
        session.shot("audits", "4-video-before-lock")
        guard session.openSettings(), session.tap("Privacy and Security") else {
            session.notes.line("AUDIT 4 couldn't test: settings did not open")
            return
        }
        session.scrollTo("Face ID for Private Tabs", swipes: 4)
        if session.tap("Face ID for Private Tabs") {
            session.pause(0.5)
            session.shot("audits", "4-face-id-toggle")
        } else {
            session.notes.line("AUDIT 4 couldn't test: Face ID row was not on screen")
            session.shot("audits", "4-privacy-no-face-id-row")
            return
        }
        session.dismissSheet()
        session.pause(0.5)
        XCUIDevice.shared.press(.home)
        session.pause(1.5)
        session.app.activate()
        session.pause(1.5)
        session.shot("audits", "4-after-return")
        session.notes.line("AUDIT 4 audio itself is not visible in a screenshot. The lock screen shot is 4-after-return.")
    }

    private func pullToRefreshInset() {
        session.notes.line("AUDIT 6 pull to refresh inset")
        session.launch(appearance: "dark", url: Shots.fixtureBase + "/fixed-dark.html")
        guard session.waitForWeb(timeout: 12) else {
            session.notes.line("AUDIT 6 couldn't test: fixed page did not load")
            return
        }
        session.pause(2)
        session.shot("audits", "6-before-pull")
        session.pullToRefresh()
        session.pause(2)
        session.shot("audits", "6-after-pull-local")
        session.launch(appearance: "dark", url: "https://en.wikipedia.org/wiki/Web_browser")
        if session.waitForWeb(timeout: 16) {
            session.pause(3)
            session.shot("audits", "6-wiki-before-pull")
            session.pullToRefresh()
            session.pause(3)
            session.shot("audits", "6-wiki-after-pull")
        }
        session.launch(appearance: "dark", url: "https://bambulab.com")
        if session.waitForWeb(timeout: 16) {
            session.pause(4)
            session.shot("audits", "6-bambulab-before-pull")
            session.pullToRefresh()
            session.pause(3)
            session.shot("audits", "6-bambulab-after-pull")
        }
    }

    private func toolbarColorFlip() {
        session.notes.line("AUDIT 7 toolbar color follows the page while Appearance is System. The simulator is left on Light by the workflow.")
        session.launch(appearance: "light", url: Shots.fixtureBase + "/fixed-dark.html", interfaceStyle: "System")
        _ = session.waitForWeb(timeout: 12)
        session.pause(3)
        session.shot("audits", "7-system-light-on-dark-page")
        if session.openAddress(Shots.fixtureBase + "/fixed-light.html") {
            _ = session.waitForWeb(timeout: 10)
            session.pause(3)
            session.shot("audits", "7-system-light-on-light-page")
        }
        session.launch(appearance: "light", url: "https://discord.com/login", interfaceStyle: "System")
        if session.waitForWeb(timeout: 16) {
            session.pause(5)
            session.shot("audits", "7-discord-system-light")
        }
        if session.openAddress("https://www.google.com") {
            _ = session.waitForWeb(timeout: 14)
            session.pause(4)
            session.shot("audits", "7-google-after-discord")
        }
    }
}
