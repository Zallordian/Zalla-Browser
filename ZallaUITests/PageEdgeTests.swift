import XCTest

/// The pages used to judge the black strips: real sites, plus a local page with a fixed header.
final class PageEdgeTests: ZallaUITestCase {
    private let sites: [(String, String)] = [
        ("discord", "https://discord.com/login"),
        ("brave", "https://search.brave.com/search?q=zalla"),
        ("google", "https://www.google.com"),
        ("youtube", "https://www.youtube.com"),
        ("reddit", "https://www.reddit.com"),
        ("wikipedia", "https://en.wikipedia.org/wiki/Web_browser"),
        ("amazon", "https://www.amazon.com"),
        ("bambulab", "https://bambulab.com")
    ]

    func test01_pageEdgesDarkAndLight() {
        executionTimeAllowance = 2400
        for appearance in ["dark", "light"] {
            newTab(appearance)
            for (name, url) in sites {
                capture(name, url: url, appearance: appearance)
            }
            capture("fixed", url: Shots.fixtureBase + "/fixed-dark.html", appearance: appearance)
        }
    }

    private func newTab(_ appearance: String) {
        session.notes.line("page new tab \(appearance)")
        session.launch(appearance: appearance)
        session.pause(1)
        session.shot("browsing", "\(appearance)-new-tab")
    }

    private func capture(_ name: String, url: String, appearance: String) {
        session.notes.line("page \(name) \(appearance) \(url)")
        session.launch(appearance: appearance, url: url)
        _ = session.waitForWeb(timeout: 16)
        session.pause(5)
        session.shot("browsing", "\(appearance)-\(name)-top")
        if name == "discord" {
            session.shot("fixes", "10-painted-\(appearance)")
        }
        session.swipePage(up: true, times: 3)
        session.shot("browsing", "\(appearance)-\(name)-bottom")
        if name == "discord" {
            session.shot("fixes", "1-bottom-band-\(appearance)")
        }
        session.swipePage(up: false, times: 3)
        session.shot("browsing", "\(appearance)-\(name)-back-to-top")
        if name == "discord" || name == "wikipedia" || name == "youtube" || name == "fixed" {
            session.rotateLandscape()
            session.shot("browsing", "\(appearance)-\(name)-landscape")
            session.rotatePortrait()
            session.shot("browsing", "\(appearance)-\(name)-portrait")
        }
    }
}
