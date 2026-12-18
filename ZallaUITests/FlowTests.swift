import XCTest

/// Walks the rest of the app in Dark and Light. Missing controls are noted and the run continues.
final class FlowTests: ZallaUITestCase {
    func test02_onboarding() {
        for appearance in ["dark", "light"] {
            session.notes.line("onboarding \(appearance)")
            session.launch(appearance: appearance, onboarding: true)
            session.shot("onboarding", "\(appearance)-welcome")
            if !session.tap("Get started") { continue }
            session.pause(0.6)
            session.shot("onboarding", "\(appearance)-look")
            _ = session.tap("Dark", timeout: 2)
            _ = session.tap("Ocean", timeout: 2)
            session.shot("onboarding", "\(appearance)-look-ocean-dark")
            _ = session.tap("Light", timeout: 2)
            _ = session.tapContains("Compact", timeout: 2)
            session.shot("onboarding", "\(appearance)-look-compact")
            _ = session.tapContains("Safari Style", timeout: 2)
            guard session.tap("Continue") else { continue }
            session.pause(0.5)
            session.shot("onboarding", "\(appearance)-search")
            _ = session.tap("DuckDuckGo", timeout: 2)
            session.shot("onboarding", "\(appearance)-search-duckduckgo")
            _ = session.tap("Brave Search", timeout: 2)
            guard session.tap("Continue") else { continue }
            session.pause(0.5)
            session.shot("onboarding", "\(appearance)-bring-stuff")
            guard session.tap("Continue") else { continue }
            session.pause(0.5)
            session.shot("onboarding", "\(appearance)-unlock")
            if !session.tap("Not right now") {
                _ = session.tap("Continue", timeout: 2)
            }
            session.pause(0.5)
            session.shot("onboarding", "\(appearance)-farewell")
            _ = session.tap("Start browsing")
            session.pause(1)
            session.shot("onboarding", "\(appearance)-first-new-tab")
        }
    }

    func test03_homeAndAddress() {
        for appearance in ["dark", "light"] {
            session.notes.line("home \(appearance)")
            session.launch(appearance: appearance)
            session.pause(0.8)
            session.shot("home", "\(appearance)-new-tab")
            if appearance == "dark" { session.shot("fixes", "4-new-tab") }
            if session.tap("Edit new tab", timeout: 3) {
                session.pause(0.4)
                session.shot("home", "\(appearance)-edit-menu")
                if session.tap("Background") {
                    session.pause(0.6)
                    session.shot("home", "\(appearance)-backgrounds")
                    session.dismissSheet()
                }
            }
            if session.tap("Edit new tab", timeout: 2) {
                session.pause(0.3)
                if session.tap("Shortcuts") {
                    session.pause(0.5)
                    session.shot("home", "\(appearance)-shortcuts")
                    _ = session.tap("Done", timeout: 2)
                }
            }
            if session.openSettings() {
                session.shot("home", "\(appearance)-settings-home-row")
                if session.tap("Home and New Tab") {
                    session.pause(0.4)
                    session.shot("home", "\(appearance)-home-settings")
                    if session.tap("New Tab Page") {
                        session.pause(0.4)
                        session.shot("home", "\(appearance)-logo-and-welcome")
                        _ = session.tap("Logo style", timeout: 2)
                        session.shot("home", "\(appearance)-logo-style")
                        _ = session.tap("White", timeout: 2)
                        session.shot("home", "\(appearance)-logo-white")
                        _ = session.tap("Welcome", timeout: 2)
                        session.shot("home", "\(appearance)-welcome-picker")
                        session.dismissSheet()
                    }
                }
                session.dismissSheet()
            }

            session.notes.line("address \(appearance)")
            session.launch(appearance: appearance)
            _ = session.tap("Search or enter a website", timeout: 3)
            session.pause(0.6)
            session.shot("address", "\(appearance)-focused")
            let field = session.app.textFields["Search or website address"]
            if field.waitForExistence(timeout: 3) {
                field.typeText("zalla")
                session.pause(0.8)
                session.shot("address", "\(appearance)-typed-zalla")
            }
            let chip = session.app.buttons["Searching with Brave Search"]
            let chipOther = session.app.otherElements["Searching with Brave Search"]
            let chipEl = chip.exists ? chip : chipOther
            if chipEl.exists {
                chipEl.press(forDuration: 0.9)
                session.pause(0.6)
                session.shot("address", "\(appearance)-engine-wheel")
                session.dismissSheet()
            } else {
                session.notes.line("miss search engine chip")
            }
            session.swipePage(up: false, times: 1)
            session.pause(0.6)
            session.shot("address", "\(appearance)-after-swipe-down")
        }
    }

    func test04_toolbarTabsAndMenu() {
        for appearance in ["dark", "light"] {
            session.notes.line("toolbar \(appearance)")
            session.launch(appearance: appearance, url: "https://en.wikipedia.org/wiki/Web_browser")
            _ = session.waitForWeb(timeout: 16)
            session.pause(3)
            session.shot("toolbar", "\(appearance)-safari-bar")
            if session.openAddress("https://www.google.com") {
                _ = session.waitForWeb(timeout: 12)
                session.pause(3)
            }
            let back = session.app.buttons["Back"]
            if back.waitForExistence(timeout: 3) {
                back.press(forDuration: 0.7)
                session.pause(0.6)
                session.shot("toolbar", "\(appearance)-hold-back-history")
                session.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
                session.pause(0.3)
            } else {
                session.notes.line("miss Back for hold history")
            }
            if session.openMenu() {
                session.shot("toolbar", "\(appearance)-menu")
                session.app.swipeUp()
                session.shot("toolbar", "\(appearance)-menu-scrolled")
                session.dismissSheet()
            }
            if session.openSettings(), session.tap("Toolbar and Tabs") {
                session.pause(0.4)
                session.shot("toolbar", "\(appearance)-toolbar-settings")
                if session.tap("Customize Toolbar") {
                    session.pause(0.4)
                    session.shot("toolbar", "\(appearance)-customize-toolbar")
                    session.back()
                }
                if session.tap("Customize My Actions") {
                    session.pause(0.4)
                    session.shot("toolbar", "\(appearance)-customize-actions")
                    session.back()
                }
                if session.tap("Layout") || session.tapContains("Safari Style", timeout: 2) {
                    session.pause(0.4)
                    session.shot("toolbar", "\(appearance)-layout-picker")
                    _ = session.tapContains("Quick Action", timeout: 2)
                    session.shot("toolbar", "\(appearance)-layout-quick-action")
                    session.dismissSheet()
                }
                session.dismissSheet()
                session.pause(0.6)
                session.shot("toolbar", "\(appearance)-quick-action-bar")
                if session.tap("Quick actions", timeout: 3) {
                    session.pause(0.7)
                    session.shot("toolbar", "\(appearance)-quick-action-fan")
                    if appearance == "dark" {
                        session.shot("fixes", "9-fan")
                        session.shot("fixes", "12-fan")
                        session.shot("polish", "fan")
                    }
                    _ = session.tap("Close quick actions", timeout: 2)
                }
            }

            session.notes.line("tabs \(appearance)")
            session.launch(appearance: appearance, url: "https://en.wikipedia.org/wiki/Web_browser")
            _ = session.waitForWeb(timeout: 14)
            session.pause(2)
            if session.tapContains("Tabs,", timeout: 4) || session.tap("Tabs", timeout: 2) {
                session.pause(0.7)
                session.shot("tabs", "\(appearance)-grid")
                if session.tap("New tab", timeout: 2) || session.tapContains("New tab", timeout: 2) {
                    session.pause(0.3)
                    session.shot("tabs", "\(appearance)-new-tab-menu")
                    _ = session.tap("Private tab", timeout: 2)
                    session.pause(0.6)
                    session.shot("tabs", "\(appearance)-private-new-tab")
                }
                if session.tapContains("Tabs,", timeout: 3) || session.tap("Tabs", timeout: 2) {
                    session.pause(0.5)
                    if session.tap("Burn It All", timeout: 3) {
                        session.pause(0.5)
                        let alert = session.app.alerts.firstMatch
                        session.shot("tabs", "\(appearance)-burn-confirm")
                        let confirm = alert.buttons["Burn It All"]
                        if confirm.waitForExistence(timeout: 2) {
                            confirm.tap()
                            session.pause(0.35)
                            session.shot("tabs", "\(appearance)-burn-fire")
                            session.pause(2.2)
                            session.shot("tabs", "\(appearance)-burn-after")
                        } else {
                            session.notes.line("burn confirm button was not shown")
                        }
                    }
                }
            } else {
                session.notes.line("miss tabs button")
            }
        }
    }

    func test05_libraryToolsBlockerPrivacy() {
        for appearance in ["dark", "light"] {
            session.notes.line("library \(appearance)")
            session.launch(appearance: appearance, url: "https://en.wikipedia.org/wiki/Web_browser")
            _ = session.waitForWeb(timeout: 16)
            session.pause(3)
            if session.openMenu() {
                _ = session.tap("Bookmark", timeout: 3)
                session.pause(0.6)
                session.shot("library", "\(appearance)-after-bookmark")
                session.dismissSheet()
            }
            if session.openMenu(), session.tap("Bookmarks and History") {
                session.pause(0.6)
                session.shot("library", "\(appearance)-bookmarks")
                _ = session.tap("History", timeout: 2)
                session.shot("library", "\(appearance)-history")
                _ = session.tap("Bookmarks", timeout: 2)
                if session.tap("Export bookmarks") {
                    session.pause(0.8)
                    session.shot("library", "\(appearance)-export-share")
                    session.dismissSheet()
                }
                if session.tap("Import bookmarks from Safari or Chrome") {
                    session.pause(0.8)
                    session.shot("library", "\(appearance)-import-picker")
                    session.dismissSheet()
                    let cancel = session.app.buttons.matching(NSPredicate(format: "label == %@", "Cancel")).firstMatch
                    if cancel.exists, cancel.isHittable { cancel.tap() }
                }
                session.dismissSheet()
            }
            if session.openMenu(), session.tap("Downloads") {
                session.pause(0.5)
                session.shot("library", "\(appearance)-downloads-empty")
                session.dismissSheet()
            }
            if session.openMenu(), session.tap("Reader Mode") {
                session.pause(2.5)
                session.shot("library", "\(appearance)-reader-top")
                session.swipePage(up: true, times: 3)
                session.shot("library", "\(appearance)-reader-scrolled")
                if session.openMenu() {
                    if session.tap("Exit Reader") {
                        session.pause(2)
                        session.shot("library", "\(appearance)-reader-exit")
                    } else {
                        session.dismissSheet()
                    }
                }
                if session.app.buttons["Back"].exists {
                    session.app.buttons["Back"].tap()
                    session.pause(2)
                    session.shot("library", "\(appearance)-reader-back")
                }
            } else {
                session.notes.line("reader mode did not open")
            }
            if session.openMenu(), session.tap("Find on Page") {
                session.pause(1)
                session.shot("library", "\(appearance)-find")
                let findField = session.app.textFields.firstMatch
                if findField.exists { findField.typeText("browser") }
                session.pause(0.6)
                session.shot("library", "\(appearance)-find-typed")
                session.dismissSheet()
            }
            let web = session.app.webViews.firstMatch
            if web.exists {
                web.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)).press(forDuration: 1.1)
                session.pause(1)
                session.shot("tools", "\(appearance)-image-hold")
                if session.app.navigationBars["Export image"].exists || session.exists("Export image") {
                    session.shot("tools", "\(appearance)-export-image")
                    session.dismissSheet()
                } else {
                    session.notes.line("image hold did not open export")
                }
            }
            if session.openSettings(), session.tap("Downloads and Tools") {
                session.pause(0.4)
                session.shot("tools", "\(appearance)-downloads-tools")
                session.scrollTo("Network Speed", swipes: 4)
                if session.tap("Network Speed") {
                    session.pause(0.4)
                    session.shot("tools", "\(appearance)-speed-ready")
                    if session.tap("Start") {
                        session.pause(2)
                        session.shot("tools", "\(appearance)-speed-running")
                        session.pause(8)
                        session.shot("tools", "\(appearance)-speed-later")
                        _ = session.tap("Cancel", timeout: 1)
                    }
                    session.back()
                }
                session.dismissSheet()
            }

            session.notes.line("blocker \(appearance)")
            session.launch(appearance: appearance, url: "https://en.wikipedia.org/wiki/Web_browser")
            _ = session.waitForWeb(timeout: 14)
            session.pause(2)
            if session.openMenu() {
                session.shot("blocker", "\(appearance)-menu-counts")
                if session.tap("Show All...") {
                    session.pause(0.4)
                    session.shot("blocker", "\(appearance)-page-blocking")
                    _ = session.tap("Blocking on this Site", timeout: 2)
                    session.shot("blocker", "\(appearance)-per-site-toggled")
                    if appearance == "dark" {
                        session.shot("fixes", "5-menu-bottom")
                        _ = session.reveal("Site CSS", swipes: 4)
                        session.app.swipeUp()
                        session.pause(0.35)
                        session.shot("fixes", "13-menu")
                    }
                    session.dismissSheet()
                } else {
                    session.dismissSheet()
                }
            }
            if session.openSettings(), session.tap("Privacy and Security") {
                session.pause(0.4)
                session.shot("privacy", "\(appearance)-privacy-page")
                if session.tap("Content Blocking") {
                    session.pause(0.4)
                    session.shot("blocker", "\(appearance)-content-blocking")
                    _ = session.tap("Block Trackers", timeout: 2)
                    session.shot("blocker", "\(appearance)-trackers-toggle")
                    session.back()
                }
                if session.tap("Privacy Shield") {
                    session.pause(0.4)
                    session.shot("privacy", "\(appearance)-shield")
                    session.app.swipeUp()
                    session.shot("privacy", "\(appearance)-shield-scrolled")
                    session.back()
                }
                session.scrollTo("Privacy Report", swipes: 3)
                if session.tap("Privacy Report") {
                    session.pause(0.4)
                    session.shot("privacy", "\(appearance)-report")
                    session.back()
                }
                session.dismissSheet()
            }
            if session.openSettings(), session.tap("Websites") {
                session.pause(0.4)
                session.shot("privacy", "\(appearance)-websites")
                if session.tap("Website Location") {
                    session.pause(0.4)
                    session.shot("privacy", "\(appearance)-website-location")
                    session.back()
                }
                session.dismissSheet()
            }
            if session.openSettings(), session.tap("Search") {
                session.pause(0.4)
                session.shot("privacy", "\(appearance)-search-settings")
                if session.tap("Location") {
                    session.pause(0.4)
                    session.shot("privacy", "\(appearance)-search-location")
                    session.back()
                }
                session.dismissSheet()
            }
        }
    }

    func test06_themesAndSettings() {
        let themes = [
            "Zalla Red", "Orange", "Yellow", "Green", "Blue", "Indigo", "Violet", "Ocean", "Forest", "Space",
            "Jungle", "Volcano", "Deep Ocean", "Retro Arcade", "Neon City", "Arctic", "Cherry Blossom",
            "Sahara", "Lantern", "Monsoon",
            "Northwoods", "Lake Superior", "Midnight Ember", "Aurora", "OLED Void",
            "New Year's", "Winter", "Valentine's Day", "Saint Patrick's Day", "Easter", "Spring",
            "Memorial Day", "Summer", "Fourth of July", "Halloween", "Fall Harvest", "Christmas", "Winter Holidays"
        ]
        for appearance in ["dark", "light"] {
            session.notes.line("themes \(appearance)")
            session.launch(appearance: appearance, unlock: true, allThemes: true)
            guard session.openSettings() else { continue }
            session.shot("settings", "\(appearance)-main")
            guard session.tap("Appearance") else { continue }
            session.pause(0.4)
            session.shot("themes", "\(appearance)-appearance")
            guard session.tap("Theme and Accent") else { continue }
            session.pause(0.5)
            session.shot("themes", "\(appearance)-theme-list")
            if session.tap("Explore theme packs") {
                session.pause(0.5)
                session.shot("themes", "\(appearance)-theme-packs")
                session.back()
            }
            _ = session.tap("More accents", timeout: 2)
            session.pause(0.3)
            for name in themes {
                if tapTheme(name) {
                    session.pause(0.8)
                    session.dismissAlerts()
                    session.shot("themes", "\(appearance)-\(themeFile(name))")
                }
            }
            _ = session.tap("Custom accent", timeout: 2)
            session.shot("themes", "\(appearance)-custom-accent")
            session.back()
            if session.tap("Change App Icon") {
                session.pause(0.5)
                session.shot("themes", "\(appearance)-app-icons")
                _ = session.tapContains("Ocean", timeout: 2)
                session.pause(0.8)
                session.dismissAlerts()
                session.shot("themes", "\(appearance)-app-icon-tapped")
                session.back()
            }
            session.dismissSheet()

            session.launch(appearance: appearance)
            guard session.openSettings() else { continue }
            let pages = [
                "General", "Appearance", "Toolbar and Tabs", "Home and New Tab", "Search",
                "Privacy and Security", "Websites", "Downloads and Tools", "About and Support"
            ]
            for page in pages {
                if session.tap(page, timeout: 3) {
                    session.pause(0.4)
                    session.shot("settings", "\(appearance)-\(themeFile(page))")
                    session.app.swipeUp()
                    session.shot("settings", "\(appearance)-\(themeFile(page))-scrolled")
                    if page == "About and Support" {
                        if session.tap("Zalla Unlock") {
                            session.pause(0.8)
                            session.shot("settings", "\(appearance)-zalla-unlock")
                            session.dismissSheet()
                        }
                        if session.tap("Support Zalla") {
                            session.pause(0.6)
                            session.shot("settings", "\(appearance)-tip-jar")
                            session.back()
                        }
                        if session.tap("Acknowledgements") {
                            session.pause(0.4)
                            session.shot("settings", "\(appearance)-acknowledgements")
                            session.back()
                        }
                        if session.tap("About Zalla") {
                            session.pause(0.4)
                            session.shot("settings", "\(appearance)-about")
                            session.app.swipeUp()
                            session.shot("settings", "\(appearance)-about-safety-and-whats-new")
                            session.back()
                        }
                    }
                    session.back()
                    session.pause(0.3)
                }
            }
            session.dismissSheet()

            session.notes.line("paywall \(appearance)")
            session.launch(appearance: appearance)
            guard session.openSettings(), session.tap("Appearance"), session.tap("Theme and Accent") else { continue }
            session.pause(0.4)
            if session.tapContains("Jungle", timeout: 3) {
                session.pause(0.6)
                session.shot("settings", "\(appearance)-paywall")
                session.dismissSheet()
            }
            session.dismissSheet()
        }
    }

    func test07_accessibility() {
        session.notes.line("dynamic type")
        session.launch(appearance: "light", dynamicType: true)
        session.pause(0.8)
        session.shot("accessibility", "xxx-large-new-tab")
        session.shot("fixes", "8-dynamic-type")
        session.app.swipeUp()
        session.pause(0.3)
        session.app.swipeUp()
        session.pause(0.4)
        session.shot("fixes", "11-shortcut")
        session.audit("new-tab-xxx")
        if session.openMenu() {
            session.shot("accessibility", "xxx-large-menu")
            session.audit("menu-xxx")
            session.dismissSheet()
        }
        if session.openSettings() {
            session.shot("accessibility", "xxx-large-settings")
            session.audit("settings-xxx")
            if session.tap("Privacy and Security") {
                session.pause(0.3)
                session.shot("accessibility", "xxx-large-privacy")
                session.back()
            }
            session.dismissSheet()
        }
        session.launch(appearance: "dark")
        session.audit("new-tab-dark")
        session.shot("accessibility", "dark-new-tab-after-audit")
    }

    func test10_extraCoverage() {
        executionTimeAllowance = 800
        session.notes.line("extra coverage")
        session.launch(appearance: "dark")
        session.pause(0.8)
        let chip = session.app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Searching with")).firstMatch
        if chip.waitForExistence(timeout: 4) {
            chip.press(forDuration: 1.0)
            session.pause(0.6)
            session.shot("tools", "engine-wheel")
            session.dismissSheet()
        } else {
            session.notes.line("miss search engine chip")
        }
        session.launch(appearance: "dark", url: "https://en.wikipedia.org/wiki/Web_browser")
        _ = session.waitForWeb(timeout: 16)
        session.pause(2)
        if session.openMenu(), session.reveal("Find on Page"), session.tap("Find on Page", timeout: 3) {
            session.pause(1)
            session.shot("tools", "find-on-page")
            session.dismissSheet()
        }
        if session.openSettings(), session.tap("Privacy and Security", timeout: 4) {
            session.pause(0.4)
            if session.tap("Content Blocking", timeout: 3) {
                session.pause(0.5)
                session.shot("blocker", "content-blocking-settings")
                session.back()
            }
            _ = session.scrollTo("Clear Browsing Data", swipes: 5)
            if session.tap("Clear Browsing Data", timeout: 3) {
                session.pause(0.4)
                session.shot("settings", "clear-browsing-confirm")
                if session.tap("Clear browsing data", timeout: 2) {
                    session.pause(1.5)
                    session.shot("settings", "after-clear-browsing")
                }
            } else {
                session.dismissSheet()
            }
        }
        session.launch(appearance: "dark", unlock: true)
        if session.openSettings(), session.tap("Downloads and Tools", timeout: 4) {
            _ = session.scrollTo("Network Speed", swipes: 5)
            if session.tap("Network Speed", timeout: 3) {
                session.pause(0.4)
                session.shot("tools", "speed-ready")
                if session.tap("Start", timeout: 2) {
                    session.pause(2)
                    session.shot("tools", "speed-running")
                    _ = session.tap("Cancel", timeout: 2)
                }
                session.back()
            }
            session.dismissSheet()
        }
        if session.openSettings(), session.tap("Privacy and Security", timeout: 4) {
            _ = session.scrollTo("Face ID", swipes: 5)
            if session.tapContains("Face ID", timeout: 4) {
                session.pause(0.5)
                session.shot("privacy", "face-id-row")
            } else {
                session.notes.line("miss Face ID row")
            }
            session.dismissSheet()
        }
    }

    func test11_missedScreens() {
        executionTimeAllowance = 900
        session.notes.line("missed screens")
        session.launch(appearance: "dark")
        let search = session.app.textFields["Search or enter a website"]
        if search.waitForExistence(timeout: 5) {
            search.tap()
            _ = session.app.keyboards.firstMatch.waitForExistence(timeout: 4)
            search.typeText("zalla")
            session.pause(4)
            session.shot("tools", "search-suggestions")
            session.shot("fixes", "suggestions")
        } else {
            session.notes.line("miss search field")
        }

        session.launch(appearance: "dark")
        if session.openSettings() {
            _ = session.scrollTo("Privacy and Security", swipes: 6)
            if session.tap("Privacy and Security", timeout: 6) {
                _ = session.scrollTo("Content Blocking", swipes: 5)
                if session.tap("Content Blocking", timeout: 5) {
                    session.pause(0.6)
                    session.shot("blocker", "content-blocking-settings")
                    session.shot("fixes", "content-blocking")
                    session.back()
                } else {
                    session.notes.line("miss Content Blocking")
                }
                _ = session.scrollTo("Clear Browsing Data", swipes: 6)
                if session.tap("Clear Browsing Data", timeout: 5) {
                    session.pause(0.5)
                    session.shot("settings", "clear-browsing-confirm")
                    session.shot("fixes", "clear-confirm")
                    _ = session.tap("Cancel", timeout: 2)
                } else {
                    session.notes.line("miss Clear Browsing Data")
                }
                session.back()
            } else {
                session.notes.line("miss Privacy and Security")
            }
            _ = session.scrollTo("Downloads and Tools", swipes: 6)
            if session.tap("Downloads and Tools", timeout: 5) {
                if session.tap("More options", timeout: 4) {
                    session.pause(0.4)
                    _ = session.scrollTo("Network Speed", swipes: 4)
                    if session.tap("Network Speed", timeout: 4) {
                        session.pause(0.5)
                        session.shot("tools", "speed-ready")
                        if session.tap("Start", timeout: 3) {
                            session.pause(0.15)
                            session.shot("tools", "speed-running")
                            session.shot("fixes", "speed")
                            _ = session.tap("Cancel", timeout: 2)
                        } else {
                            session.notes.line("miss speed Start")
                        }
                    } else {
                        session.notes.line("miss Network Speed")
                    }
                } else {
                    session.notes.line("miss More options")
                }
            } else {
                session.notes.line("miss Downloads and Tools")
            }
            for _ in 0..<4 {
                if session.app.navigationBars["Settings"].exists { break }
                session.back()
                session.pause(0.3)
            }
        } else {
            session.notes.line("miss settings for extra screens")
        }
        if session.app.navigationBars["Settings"].waitForExistence(timeout: 2)
            || session.openSettings() {
            _ = session.scrollTo("Appearance", swipes: 5)
            if session.tap("Appearance", timeout: 5) {
                session.pause(0.5)
                // The row is a label inside the list, not always its own button.
                _ = session.tap("Theme and Accent", timeout: 4)
                let opened = session.app.navigationBars["Theme and Accent"].waitForExistence(timeout: 6)
                if opened {
                    session.pause(0.4)
                    _ = session.reveal("Jungle", swipes: 4)
                    session.shot("themes", "unlock-tag")
                    session.shot("fixes", "unlock-tag")
                } else {
                    session.notes.line("miss Theme and Accent")
                    session.shot("themes", "appearance-no-accent")
                }
            } else {
                session.notes.line("miss Appearance")
            }
        } else {
            session.notes.line("miss settings for themes")
        }
        session.dismissSheet()

        let media = Shots.fixtureBase + "/media.html"
        session.launch(appearance: "dark", url: media, privateTab: true, forcePrivateLock: true)
        _ = session.waitForWeb(timeout: 12)
        if session.tap("Play", timeout: 6) {
            let playing = session.app.staticTexts["Playing"]
            _ = playing.waitForExistence(timeout: 4)
            session.pause(0.4)
            session.shot("fixes", "6-video-playing")
        } else {
            session.notes.line("miss Play")
        }
        if session.tap("Lock private tabs", timeout: 4) {
            let proof = session.app.staticTexts["Video paused"]
            let locked = session.app.staticTexts["Private tab locked"]
            _ = locked.waitForExistence(timeout: 4)
            _ = proof.waitForExistence(timeout: 5)
            session.pause(0.4)
            session.shot("fixes", "6-face-id")
            if !proof.exists { session.notes.line("media pause proof missing") }
        } else {
            session.notes.line("miss Lock private tabs")
        }
    }

    func test12_polishPack() {
        executionTimeAllowance = 700
        session.notes.line("polish pack")
        for appearance in ["dark", "light"] {
            session.launch(appearance: appearance, allThemes: true)
            guard session.openSettings(), session.tap("Appearance", timeout: 5) else {
                session.notes.line("miss appearance \(appearance)")
                continue
            }
            session.pause(0.4)
            _ = session.tapContains("Theme and", timeout: 4)
            _ = session.app.navigationBars["Theme and Accent"].waitForExistence(timeout: 5)
            _ = revealHittableButton(containing: "Winter Holidays,")
            session.pause(0.3)
            session.shot("polish", "winter-\(appearance)")
            if tapHittableButton(containing: "Winter Holidays,") {
                session.pause(0.5)
                session.shot("polish", "winter-applied-\(appearance)")
                _ = session.tap("Keep current icon", timeout: 3)
                session.pause(0.3)
            }
            session.back()
            if session.reveal("Change App Icon", swipes: 4), session.tapContains("Change App Icon", timeout: 4) {
                if revealHittableButton(containing: "Winter Holidays icon", swipes: 14) {
                    session.pause(0.4)
                    session.shot("polish", "icon-\(appearance)")
                } else {
                    session.notes.line("miss Winter Holidays icon \(appearance)")
                }
            } else {
                session.notes.line("miss icon picker \(appearance)")
            }
            returnToBrowser()
            if appearance == "dark" {
                session.pause(1.0)
                session.shot("polish", "winter-newtab")
            }
        }

        session.launch(appearance: "dark")
        if session.tapContains("Tabs", timeout: 4) {
            session.pause(0.5)
            let search = session.app.textFields["Search tabs"]
            if search.waitForExistence(timeout: 3) {
                search.tap()
                search.typeText("tab")
                session.pause(0.4)
            }
            session.shot("polish", "tab-search")
            session.dismissSheet()
        } else {
            session.notes.line("miss tabs")
        }

        session.launch(appearance: "dark")
        let field = session.app.textFields["Search or enter a website"]
        if field.waitForExistence(timeout: 5) {
            field.tap()
            _ = session.app.keyboards.firstMatch.waitForExistence(timeout: 3)
            field.typeText("45*3")
            let math = session.app.staticTexts["135"]
            _ = math.waitForExistence(timeout: 3)
            if !math.exists { session.notes.line("miss calculator answer") }
            session.pause(0.3)
            session.shot("polish", "calculator")
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4))
            field.typeText("12 oz to g")
            let converted = session.app.staticTexts["340.19 g"]
            _ = converted.waitForExistence(timeout: 3)
            if !converted.exists { session.notes.line("miss conversion answer") }
            session.pause(0.3)
            session.shot("polish", "conversion")
        } else {
            session.notes.line("miss calculator field")
        }
    }

    /// Settings sits in the menu header, so it is on screen the moment the menu opens.
    /// The same sheet is used by every toolbar, at the top and at the bottom.
    func test13_menuSettingsEveryLayout() {
        executionTimeAllowance = 900
        session.notes.line("menu settings every layout")
        let cases: [(String, [String])] = [
            ("Safari Style", ["Bottom"]),
            ("Classic", ["Bottom", "Top"]),
            ("Compact", ["Bottom", "Top"]),
            ("Quick Action", ["Bottom", "Top"])
        ]
        for (layout, places) in cases {
            for place in places {
                session.launch(appearance: "dark")
                guard chooseLayout(layout, place: place) else {
                    session.notes.line("miss layout \(layout) \(place)")
                    continue
                }
                leaveToBrowser()
                session.pause(0.6)
                guard session.openMenu() else {
                    session.notes.line("miss menu \(layout) \(place)")
                    continue
                }
                if !session.app.buttons["Settings"].waitForExistence(timeout: 3) {
                    session.notes.line("miss top Settings \(layout) \(place)")
                }
                let file = layout.lowercased().replacingOccurrences(of: " ", with: "-")
                session.shot("menu", "\(file)-\(place.lowercased())")
                session.dismissSheet()
            }
        }
        session.launch(appearance: "light")
        if session.openMenu() {
            session.shot("menu", "light-open")
            session.dismissSheet()
        }
        session.launch(appearance: "dark", dynamicType: true)
        if session.openMenu() {
            session.shot("menu", "xxx-large-open")
            session.dismissSheet()
        }
    }

    /// Loaded pages in every toolbar, at the top and the bottom, in light and dark.
    /// A light page under a dark chrome is the case that used to show black slabs.
    func test14_chromeClearOfEdges() {
        executionTimeAllowance = 1200
        session.notes.line("chrome clear of edges")
        let cases: [(String, [String])] = [
            ("Safari Style", ["Bottom"]),
            ("Classic", ["Bottom", "Top"]),
            ("Compact", ["Bottom", "Top"]),
            ("Quick Action", ["Bottom", "Top"])
        ]
        for appearance in ["dark", "light"] {
            let page = appearance == "dark" ? "fixed-light.html" : "fixed-dark.html"
            for (layout, places) in cases {
                for place in places {
                    session.launch(appearance: appearance, url: Shots.fixtureBase + "/" + page)
                    _ = session.waitForWeb(timeout: 8)
                    guard chooseLayout(layout, place: place) else {
                        session.notes.line("miss chrome layout \(appearance) \(layout) \(place)")
                        continue
                    }
                    leaveToBrowser()
                    session.pause(0.8)
                    let file = layout.lowercased().replacingOccurrences(of: " ", with: "-")
                    session.shot("chrome", "\(appearance)-\(file)-\(place.lowercased())")
                }
            }
            session.launch(appearance: appearance)
            session.pause(0.6)
            session.shot("chrome", "\(appearance)-new-tab")
        }
    }

    /// Swipe the open sheet until a button with this label can actually be tapped.
    /// An off-screen match still exists, and tapping its coordinate hits whatever is on screen.
    private func revealHittableButton(containing text: String, swipes: Int = 10) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        let sheet = session.app.sheets.firstMatch
        let base: XCUIElement = sheet.exists ? sheet : session.app
        for _ in 0...swipes {
            let match = session.app.buttons.matching(predicate).firstMatch
            if match.exists && match.isHittable { return true }
            let start = base.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.78))
            let end = base.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.38))
            start.press(forDuration: 0.05, thenDragTo: end)
            session.pause(0.4)
        }
        session.notes.line("miss hittable \(text)")
        return false
    }

    private func tapHittableButton(containing text: String, swipes: Int = 10) -> Bool {
        guard revealHittableButton(containing: text, swipes: swipes) else { return false }
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        let match = session.app.buttons.matching(predicate).firstMatch
        guard match.exists, match.isHittable else { return false }
        match.tap()
        return true
    }

    /// Leave Settings, including a nested icon page, so the new tab is on screen.
    private func returnToBrowser() {
        for _ in 0..<6 {
            if session.app.buttons["Browser menu"].exists && session.app.buttons["Browser menu"].isHittable { return }
            if session.app.buttons["Menu"].exists && session.app.buttons["Menu"].isHittable
                && !session.app.navigationBars["Settings"].exists && !session.app.navigationBars["Menu"].exists {
                return
            }
            if session.app.alerts.firstMatch.exists {
                _ = session.tap("Keep current icon", timeout: 1) || session.tap("Cancel", timeout: 1)
                session.pause(0.3)
                continue
            }
            session.back()
            session.pause(0.35)
        }
        session.dismissSheet()
    }

    /// Pop back to the Settings root and close it, so the browser and its menu button are on screen.
    private func leaveToBrowser() {
        for _ in 0..<6 {
            if session.app.navigationBars["Menu"].exists {
                session.dismissSheet()
                session.pause(0.3)
            }
            let browserMenu = session.app.buttons["Browser menu"]
            let quickMenu = session.app.buttons["Menu"]
            let onSettings = session.app.navigationBars["Settings"].exists
            if browserMenu.exists && browserMenu.isHittable { return }
            if quickMenu.exists && quickMenu.isHittable && !onSettings { return }
            if onSettings, session.tap("Done", timeout: 2) {
                session.pause(0.4)
                return
            }
            session.back()
            session.pause(0.35)
        }
        session.dismissSheet()
    }

    private func chooseLayout(_ layout: String, place: String) -> Bool {
        guard session.openMenu(), session.tap("Settings", timeout: 4) else { return false }
        guard session.app.navigationBars["Settings"].waitForExistence(timeout: 5) else { return false }
        guard session.tap("Toolbar and Tabs", timeout: 4) else { return false }
        session.pause(0.3)
        let opened = session.tap("Layout", timeout: 3) || (session.reveal("Layout") && session.tap("Layout", timeout: 2))
        guard opened else { return false }
        session.pause(0.4)
        guard session.tapContains(layout, timeout: 4) else { return false }
        session.pause(0.3)
        if layout != "Safari Style" {
            _ = session.tap(place, timeout: 2)
            session.pause(0.2)
        }
        return true
    }

    func test15_unlockUpdate() {
        executionTimeAllowance = 420
        session.notes.line("unlock update")
        session.launch(appearance: "light")
        guard session.openSettings() else {
            XCTFail("Settings did not open")
            return
        }
        guard openSettingsPage("About and Support") else {
            XCTFail("About and Support did not open")
            return
        }
        session.pause(0.4)
        guard session.tap("Zalla Unlock", timeout: 4) else {
            XCTFail("Zalla Unlock did not open")
            return
        }
        session.pause(0.8)
        let buy = session.app.buttons["Unlock for $1.99"]
        let restore = session.app.buttons["Restore Purchases"]
        guard buy.waitForExistence(timeout: 6), restore.waitForExistence(timeout: 3) else {
            XCTFail("The buy and restore buttons should be on the Unlock sheet")
            return
        }
        session.shot("unlock11", "unlock-sheet")
        let window = session.app.windows.firstMatch.frame.height
        let screen = window > 200 ? window : session.app.frame.height
        XCTAssertGreaterThan(screen, 200)
        XCTAssertTrue(buy.isHittable, "Buy should be on screen without scrolling")
        XCTAssertTrue(restore.isHittable, "Restore should be on screen without scrolling")
        XCTAssertGreaterThan(buy.frame.maxY, screen * 0.5, "Buy stays in the lower half of the sheet")
        XCTAssertGreaterThan(restore.frame.maxY, screen * 0.5, "Restore stays in the lower half of the sheet")
        XCTAssertTrue(buy.label.contains("Unlock"))
        let preview = session.app.otherElements["unlock.preview"]
        if !preview.exists {
            XCTAssertTrue(session.app.staticTexts["Theme packs"].exists, "Theme pack preview is missing")
        }
        session.dismissSheet()
        if !session.app.navigationBars["About and Support"].exists && !session.app.navigationBars["Settings"].exists {
            _ = session.openSettings()
            _ = openSettingsPage("About and Support")
        }
        let share = session.app.buttons["settings.shareZalla"]
        for _ in 0..<5 where !share.exists {
            session.app.swipeUp()
            session.pause(0.3)
        }
        XCTAssertTrue(share.waitForExistence(timeout: 4), "Share Zalla is not in Settings")
        session.shot("unlock11", "settings-share")
        session.dismissSheet()

        session.launch(appearance: "dark", unlock: true)
        if session.openSettings(), openSettingsPage("Appearance"), tapVisible(containing: "Theme and Accent") {
            session.pause(0.5)
            for name in ["Sahara", "Lantern", "Monsoon"] {
                if tapTheme(name) {
                    session.pause(0.7)
                    session.dismissAlerts()
                    session.shot("unlock11", "theme-\(name.lowercased())")
                    _ = session.tap("Keep current icon", timeout: 2)
                } else {
                    XCTFail("Missing theme \(name)")
                }
            }
        } else {
            XCTFail("Theme picker did not open")
        }
        session.dismissSheet()

        session.launch(appearance: "light", url: Shots.fixtureBase + "/fixed-dark.html")
        session.pause(1.4)
        var openedPrivacy = false
        if session.openMenu(), (session.tap("This site", timeout: 4) || session.reveal("This site", swipes: 3) && session.tap("This site", timeout: 3)) {
            openedPrivacy = true
        } else if session.app.buttons["site.privacy"].waitForExistence(timeout: 4) {
            session.app.buttons["site.privacy"].tap()
            openedPrivacy = true
        }
        XCTAssertTrue(openedPrivacy, "Per-site privacy did not open")
        session.pause(0.6)
        session.shot("unlock11", "site-privacy")
        let blocking = session.app.switches["Blocking on this site"]
        XCTAssertTrue(blocking.waitForExistence(timeout: 4) || session.app.staticTexts["Blocking on this site"].exists)
    }

    /// Dark mode, top and scrolled, for every search engine, then every toolbar layout.
    func test16_searchEngineChrome() {
        executionTimeAllowance = 900
        let sites = [
            ("google", "https://www.google.com"),
            ("duckduckgo", "https://duckduckgo.com"),
            ("brave", "https://search.brave.com/search?q=zalla"),
            ("bing", "https://www.bing.com"),
            ("bing-results", "https://www.bing.com/search?q=zalla"),
            ("startpage", "https://www.startpage.com/search?q=zalla"),
            ("ecosia", "https://www.ecosia.org/search?q=zalla"),
            ("kagi", "https://kagi.com/search?q=zalla"),
            ("custom", "https://en.wikipedia.org/w/index.php?search=zalla")
        ]
        for (name, url) in sites {
            session.notes.line("engine \(name)")
            session.launch(appearance: "dark", url: url)
            _ = session.waitForWeb(timeout: 16)
            session.pause(3.0)
            session.shot("engines", "dark-\(name)-top")
            session.swipePage(up: true, times: 2)
            session.pause(1.2)
            session.shot("engines", "dark-\(name)-bottom")
        }
        let layouts: [(String, [String])] = [
            ("Safari Style", ["Bottom"]),
            ("Classic", ["Bottom", "Top"]),
            ("Compact", ["Bottom", "Top"]),
            ("Quick Action", ["Bottom", "Top"])
        ]
        let page = Shots.fixtureBase + "/fixed-dark.html"
        for (layout, places) in layouts {
            for place in places {
                session.launch(appearance: "dark", url: page)
                _ = session.waitForWeb(timeout: 8)
                guard chooseLayout(layout, place: place) else {
                    session.notes.line("miss engine layout \(layout) \(place)")
                    continue
                }
                leaveToBrowser()
                session.pause(0.6)
                let file = layout.lowercased().replacingOccurrences(of: " ", with: "-")
                session.shot("engines", "layout-\(file)-\(place.lowercased())-top")
                session.swipePage(up: true, times: 1)
                session.pause(0.4)
                session.shot("engines", "layout-\(file)-\(place.lowercased())-bottom")
            }
        }
    }

    /// Taps a control whose label contains `text` and whose frame is on screen.
    /// Checking `isHittable` on an off-screen settings row fails the test outright.
    private func tapVisible(containing text: String) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        let window = session.app.windows.firstMatch.frame
        for _ in 0..<6 {
            for query in [session.app.buttons, session.app.cells, session.app.staticTexts] {
                let matches = query.matching(predicate)
                let count = min(matches.count, 6)
                for index in 0..<count {
                    let match = matches.element(boundBy: index)
                    guard match.exists else { continue }
                    let frame = match.frame
                    guard frame.width > 8, frame.height > 8,
                          frame.minY > window.minY + 8, frame.maxY < window.maxY - 8 else { continue }
                    match.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                    return true
                }
            }
            session.app.swipeUp()
            session.pause(0.3)
        }
        session.notes.line("miss visible \(text)")
        return false
    }

    /// Settings rows near the bottom are off screen until the list moves.
    private func openSettingsPage(_ title: String) -> Bool {
        if session.tap(title, timeout: 2) { return true }
        for _ in 0..<6 {
            session.app.swipeUp()
            session.pause(0.3)
            if session.tap(title, timeout: 1.5) { return true }
        }
        session.notes.line("miss settings page \(title)")
        return false
    }

    private func tapTheme(_ name: String) -> Bool {
        let predicate = NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, name + ",")
        for _ in 0..<2 {
            session.app.swipeDown()
            session.pause(0.15)
        }
        for _ in 0..<8 {
            let match = session.app.buttons.matching(predicate).allElementsBoundByIndex.first { $0.isHittable }
            if let match {
                match.tap()
                return true
            }
            session.app.swipeUp()
            session.pause(0.2)
        }
        session.notes.line("miss theme \(name)")
        return false
    }

    private func themeFile(_ name: String) -> String {
        name.lowercased()
            .replacingOccurrences(of: " ", with: "-")
            .replacingOccurrences(of: "'", with: "")
    }
}
