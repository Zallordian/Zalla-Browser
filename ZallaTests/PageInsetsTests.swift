import XCTest
import UIKit
@testable import Zalla

/// Build 54: a site's fixed header (bambulab.com's hamburger) must never sit under the status bar or the top chrome,
/// in any layout, whether or not the site asks for `viewport-fit=cover`.
final class PageInsetsTests: XCTestCase {
    /// iPhone 17 style safe area: status bar on top, home indicator at the bottom.
    private let device = UIEdgeInsets(top: 62, left: 0, bottom: 34, right: 0)

    func testResolveAddsSafeAreaToChrome() {
        let chrome = UIEdgeInsets(top: 52, left: 0, bottom: 60, right: 0)
        XCTAssertEqual(PageInsets.resolve(chrome: chrome, safeArea: device), UIEdgeInsets(top: 114, left: 0, bottom: 94, right: 0))
    }

    func testResolveNeverGoesNegative() {
        let chrome = UIEdgeInsets(top: -4, left: -1, bottom: -2, right: -3)
        let safe = UIEdgeInsets(top: -1, left: -1, bottom: -1, right: -1)
        XCTAssertEqual(PageInsets.resolve(chrome: chrome, safeArea: safe), .zero)
    }

    func testLandscapeSidesAreCovered() {
        let landscape = UIEdgeInsets(top: 0, left: 62, bottom: 21, right: 62)
        let insets = PageInsets.resolve(chrome: UIEdgeInsets(top: 0, left: 0, bottom: 50, right: 0), safeArea: landscape)
        XCTAssertEqual(insets.left, 62)
        XCTAssertEqual(insets.right, 62)
        XCTAssertEqual(insets.bottom, 71)
    }

    func testFrameStartsBelowStatusBarWithStripOrOlderSystems() {
        XCTAssertTrue(PageInsets.frameStartsBelowStatusBar(stripPainted: true, obscuredInsetsSupported: true))
        XCTAssertTrue(PageInsets.frameStartsBelowStatusBar(stripPainted: false, obscuredInsetsSupported: false))
        XCTAssertFalse(PageInsets.frameStartsBelowStatusBar(stripPainted: false, obscuredInsetsSupported: true))
    }

    /// Every preset, both bar positions, immersive and solid, the under status bar setting on and off: the screen
    /// position where a `position: fixed; top: 0` element lands is never above the bottom of the status bar plus
    /// whatever top chrome is drawn over the page.
    func testFixedHeaderClearsStatusBarAndTopChromeInEveryLayout() {
        for preset in LayoutPreset.allCases {
            for placement in AddressBarPlacement.allCases {
                let settings = preset.settings(placement: placement)
                for immersive in [true, false] {
                    for underOn in [true, false] {
                        for supported in [true, false] {
                            let label = "\(preset) \(settings.placement) immersive=\(immersive) under=\(underOn) iOS26=\(supported)"
                            let under = ScrollChrome.pageUnderStatusBar(
                                enabled: underOn,
                                immersive: immersive,
                                bottomBar: settings.placement == .bottom,
                                supported: supported
                            )
                            let plan = PageColor.plan(
                                immersive: immersive, matchPage: true, hasPage: true,
                                sample: PageRGB(red: 0, green: 0, blue: 0), appearance: "System",
                                underStatusBar: under
                            )
                            let startsBelow = PageInsets.frameStartsBelowStatusBar(
                                stripPainted: plan.startsBelowStatusBar,
                                obscuredInsetsSupported: supported
                            )
                            // Measured top chrome: a top address bar when the bar is on top, nothing otherwise.
                            let topChrome: CGFloat = settings.placement == .top ? 52 : 0
                            let chrome = UIEdgeInsets(top: topChrome, left: 0, bottom: settings.placement == .bottom ? 60 : 44, right: 0)
                            let frameTop: CGFloat = startsBelow ? device.top : 0
                            let safe = PageInsets.webViewSafeArea(device: device, frameStartsBelowStatusBar: startsBelow)
                            let insets = PageInsets.resolve(chrome: chrome, safeArea: safe)
                            if supported {
                                // iOS 26+: obscuredContentInsets = insets, so fixed top: 0 lands at frameTop + insets.top.
                                XCTAssertGreaterThanOrEqual(frameTop + insets.top, device.top + topChrome, label)
                            } else {
                                // Before iOS 26 the frame itself never reaches under the clock.
                                XCTAssertGreaterThanOrEqual(frameTop, device.top, label)
                            }
                        }
                    }
                }
            }
        }
    }

    /// Kurt's case: Safari style bar at the bottom, page under a transparent status bar. The page still runs under
    /// the clock (frame starts at 0) but its fixed header starts right below the status bar.
    func testBottomBarUnderStatusBarKeepsTopTransparentAndHeaderTappable() {
        let startsBelow = PageInsets.frameStartsBelowStatusBar(stripPainted: false, obscuredInsetsSupported: true)
        XCTAssertFalse(startsBelow, "The page still draws under the transparent status bar")
        let safe = PageInsets.webViewSafeArea(device: device, frameStartsBelowStatusBar: startsBelow)
        let insets = PageInsets.resolve(chrome: UIEdgeInsets(top: 0, left: 0, bottom: 60, right: 0), safeArea: safe)
        XCTAssertEqual(insets.top, 62)
        XCTAssertEqual(insets.bottom, 94)
    }

    @MainActor
    func testTabsUseTheInsetAwareWebView() {
        let tab = BrowserTab(isPrivate: true)
        XCTAssertTrue(tab.webView is ZallaWebView)
    }

    /// The gutters under the status bar and the bottom bar take the page color, not black, and applying the
    /// Build 54 insets does not put the system bands back.
    @MainActor
    func testBackdropUsesThePageColorAndHidesSystemEdgeBands() {
        let tab = BrowserTab(isPrivate: true)
        // Brave Search's dark theme color: dark gray, not black, and not the system canvas.
        let page = PageRGB(red: 36.0 / 255, green: 39.0 / 255, blue: 49.0 / 255)
        PageBackdrop.apply(sample: page, to: tab.webView)
        let chrome = UIEdgeInsets(top: 0, left: 0, bottom: 60, right: 0)
        PageInsets.apply(chrome: chrome, to: tab.webView)

        assertMatches(page, tab.webView.underPageBackgroundColor)
        assertMatches(page, tab.webView.backgroundColor)
        assertMatches(page, tab.webView.scrollView.backgroundColor)
        XCTAssertTrue(tab.webView.isOpaque)
        XCTAssertEqual((tab.webView as? ZallaWebView)?.backdropSample, page)
        let safe = ObscuredInsets.isSupported ? tab.webView.safeAreaInsets : .zero
        XCTAssertEqual(tab.webView.scrollView.contentInset, PageInsets.resolve(chrome: chrome, safeArea: safe))

        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            XCTAssertTrue(tab.webView.scrollView.topEdgeEffect.isHidden)
            XCTAssertTrue(tab.webView.scrollView.bottomEdgeEffect.isHidden)
            XCTAssertTrue(tab.webView.scrollView.leftEdgeEffect.isHidden)
            XCTAssertTrue(tab.webView.scrollView.rightEdgeEffect.isHidden)
        }
        #endif
    }

    private func assertMatches(_ page: PageRGB, _ color: UIColor?) {
        let resolved = color?.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        XCTAssertTrue(resolved?.getRed(&red, green: &green, blue: &blue, alpha: &alpha) ?? false)
        XCTAssertEqual(Double(red), page.red, accuracy: 0.02)
        XCTAssertEqual(Double(green), page.green, accuracy: 0.02)
        XCTAssertEqual(Double(blue), page.blue, accuracy: 0.02)
    }

    /// With no page color yet, the filler follows the system (white in Light) instead of a hardcoded black.
    @MainActor
    func testBackdropWithoutAPageColorFollowsTheSystemCanvas() {
        let tab = BrowserTab(isPrivate: true)
        PageBackdrop.apply(sample: nil, to: tab.webView)
        let light = tab.webView.underPageBackgroundColor.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        XCTAssertTrue(light.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
        XCTAssertGreaterThan(red, 0.9)
        XCTAssertGreaterThan(green, 0.9)
        XCTAssertGreaterThan(blue, 0.9)
    }
}
