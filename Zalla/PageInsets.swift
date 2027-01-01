import UIKit
import WebKit

/// Build 54: where the page starts and ends under Zalla's chrome.
///
/// The bug this fixes: on a site that asks for `viewport-fit=cover` (bambulab.com is one), WebKit switches the web
/// view's scroll view to `contentInsetAdjustmentBehavior = .never`, so the scroll view stops adding the status bar
/// and home indicator to its insets. Zalla used to copy `adjustedContentInset` into `obscuredContentInsets`, so on those
/// sites the obscured top was only the top bar height (zero with the bar at the bottom). WebKit then laid the site's
/// fixed header out at the very top of the screen, under the clock, where taps go to the status bar.
///
/// Now the insets are worked out here from the web view's own safe area plus the chrome over it, never read back from
/// the scroll view, so every site and every layout gets the same answer. With the top fully reported as obscured,
/// WebKit puts `position: fixed; top: 0` just below the status bar and top bar (like Safari) and reports
/// `env(safe-area-inset-top)` as 0, so a site that pads for the notch does not get the gap twice. The page itself
/// still scrolls under the transparent status bar and floating chrome.
///
/// The scroll inset still includes the floating bar, so the last line of a page can scroll above it.
/// The obscured bottom stays zero so WebKit keeps painting the page under that bar. A covered bottom
/// filled the strip with a solid page-colored band. Fixed bottom banners are lifted in the page so they
/// stay tappable above the controls.
///
/// A second bug, visible on Build 53 (discord.com/login, search.brave.com, and many other sites): iOS 26 paints a
/// solid system-background band over the top and bottom of every scroll view (the scroll edge effect). In Dark mode
/// that band is black, and it sits on top of the page across the whole obscured inset, so the clock and the area
/// behind and below the bottom bar were black even when the page was gray. Those bands are hidden here, and any
/// gutter the page does not paint uses the page color (`PageBackdrop`).
enum PageInsets {
    /// Total insets for the page: the part of the device safe area the web view frame overlaps, plus the chrome
    /// heights drawn over the page inside that safe area. Negative inputs count as zero.
    static func resolve(chrome: UIEdgeInsets, safeArea: UIEdgeInsets) -> UIEdgeInsets {
        UIEdgeInsets(
            top: max(chrome.top, 0) + max(safeArea.top, 0),
            left: max(chrome.left, 0) + max(safeArea.left, 0),
            bottom: max(chrome.bottom, 0) + max(safeArea.bottom, 0),
            right: max(chrome.right, 0) + max(safeArea.right, 0)
        )
    }

    /// The part of the device safe area the web view frame overlaps. The frame skips the top safe area (it starts
    /// below the clock) while a status bar strip is painted, and always on systems without `obscuredContentInsets`.
    static func webViewSafeArea(device: UIEdgeInsets, frameStartsBelowStatusBar: Bool) -> UIEdgeInsets {
        var insets = device
        if frameStartsBelowStatusBar { insets.top = 0 }
        return insets
    }

    /// Whether the page frame should start below the status bar. True while a strip is painted there, and on
    /// systems where WebKit has no public way to keep a site's fixed header clear of the clock (before iOS 26).
    static func frameStartsBelowStatusBar(stripPainted: Bool, obscuredInsetsSupported: Bool) -> Bool {
        stripPainted || !obscuredInsetsSupported
    }

    /// Insets WebKit should treat as covered by browser chrome. The top stays covered so a fixed header
    /// clears the clock. The bottom stays zero so the page paints to the physical edge and scrolls under
    /// the floating bar. A non-zero obscured bottom made WebKit fill that strip with the page color, which
    /// showed up as a solid band behind the buttons. Fixed bottom banners are lifted in the page instead.
    static func obscuredInsets(for target: UIEdgeInsets) -> UIEdgeInsets {
        UIEdgeInsets(
            top: max(target.top, 0),
            left: max(target.left, 0),
            bottom: 0,
            right: max(target.right, 0)
        )
    }

    /// How far a bottom-fixed overlay must rise on systems without `obscuredContentInsets`.
    /// `chromeBottom` is the toolbar inset already applied to the scroll view. The home indicator is added
    /// because a full-bleed web view still lays out to the physical edge.
    static func legacyBottomLift(chromeBottom: CGFloat, safeAreaBottom: CGFloat) -> CGFloat {
        max(chromeBottom, 0) + max(safeAreaBottom, 0)
    }

    /// Applies the insets to a web view. On iOS 26 and later Zalla owns the insets outright: the automatic
    /// adjustment is turned off (so WebKit cannot flip it per site). The scroll inset always clears the chrome,
    /// and the same values go to `obscuredContentInsets`, including the bottom under a floating bar, so a
    /// site's fixed banner sits above the controls. Overflow still paints behind the glass. Earlier systems
    /// keep the automatic adjustment and lift bottom-fixed overlays in the page instead.
    @MainActor
    static func apply(chrome: UIEdgeInsets, to webView: WKWebView) {
        // Inset changes make WebKit repaint the system bands. Put the page color back afterwards, including when
        // pull to refresh is holding the top inset and this function returns early.
        defer { PageBackdrop.restore(on: webView) }
        let scrollView = webView.scrollView
        // While the pull to refresh spinner is out, UIKit owns the top inset.
        if scrollView.refreshControl?.isRefreshing == true { return }
        let target: UIEdgeInsets
        if ObscuredInsets.isSupported {
            if scrollView.contentInsetAdjustmentBehavior != .never {
                scrollView.contentInsetAdjustmentBehavior = .never
            }
            if scrollView.automaticallyAdjustsScrollIndicatorInsets {
                scrollView.automaticallyAdjustsScrollIndicatorInsets = false
            }
            target = resolve(chrome: chrome, safeArea: webView.safeAreaInsets)
        } else {
            target = chrome
        }
        if scrollView.contentInset != target {
            let wasAtTop = scrollView.contentOffset.y <= -scrollView.adjustedContentInset.top + 1
            scrollView.contentInset = target
            scrollView.verticalScrollIndicatorInsets = target
            if wasAtTop {
                // Keep the top of the page just below the top bar instead of hidden under it.
                scrollView.contentOffset = CGPoint(x: scrollView.contentOffset.x, y: -scrollView.adjustedContentInset.top)
            }
        }
        if ObscuredInsets.isSupported {
            ObscuredInsets.apply(obscuredInsets(for: target), to: webView)
            // The page paints under the floating bar, so a fixed bottom banner is lifted by the chrome height.
            BottomOverlayLift.apply(target.bottom, to: webView)
        } else {
            BottomOverlayLift.apply(
                legacyBottomLift(chromeBottom: target.bottom, safeAreaBottom: webView.safeAreaInsets.bottom),
                to: webView
            )
        }
    }
}

/// The web view every tab uses. It remembers the chrome insets so it can redo the page insets itself whenever its
/// safe area changes (first layout, rotation, the keyboard), which SwiftUI does not always report. It also remembers
/// the page color that fills the gutters under the bars.
final class ZallaWebView: WKWebView {
    var chromeInsets: UIEdgeInsets = .zero {
        didSet {
            if chromeInsets != oldValue { PageInsets.apply(chrome: chromeInsets, to: self) }
        }
    }

    /// Sampled page color for the gutters. Nil until the page reports one.
    var backdropSample: PageRGB?

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        PageInsets.apply(chrome: chromeInsets, to: self)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // WebKit can put the system bands back on the next layout. Hide them again and keep the page color.
        PageBackdrop.restore(on: self)
    }
}

/// What shows behind the status bar and the bottom bar when the page itself is not drawn there.
///
/// The web view stays edge to edge, and `PageInsets` still insets the scroll view so the top of the page can scroll
/// clear of the clock and the last line can scroll clear of the bottom bar. iOS 26's scroll edge effect would paint
/// a solid system-background band over those insets (black in Dark mode, white in Light mode), on top of the page.
/// Hiding it lets the page show through as it scrolls, and the page color (or its theme color) fills whatever is
/// left: overscroll, and the gutter at rest. The web view stays opaque so a page with no background of its own does
/// not flash black.
@MainActor
enum PageBackdrop {
    static func apply(sample: PageRGB?, to webView: WKWebView) {
        if let zalla = webView as? ZallaWebView {
            zalla.backdropSample = sample
        }
        paint(sample: sample, on: webView)
    }

    /// Puts the remembered page color back and keeps the system bands hidden.
    static func restore(on webView: WKWebView) {
        if let zalla = webView as? ZallaWebView {
            paint(sample: zalla.backdropSample, on: zalla)
        } else {
            hideEdgeEffects(on: webView.scrollView)
        }
    }

    private static func paint(sample: PageRGB?, on webView: WKWebView) {
        // theme-color is not used. A missing sample is the white canvas, never the dark system background.
        let chosen = PageColor.backdrop(sample: sample, theme: nil) ?? PageColor.canvas
        hideEdgeEffects(on: webView.scrollView)
        let color = uiColor(for: chosen)
        if webView.underPageBackgroundColor?.isEqual(color) != true {
            webView.underPageBackgroundColor = color
        }
        if !webView.isOpaque {
            webView.isOpaque = true
        }
        assign(color, to: webView)
        assign(color, to: webView.scrollView)
    }

    private static func assign(_ color: UIColor, to view: UIView) {
        if view.backgroundColor?.isEqual(color) != true {
            view.backgroundColor = color
        }
    }

    private static func uiColor(for color: PageRGB) -> UIColor {
        UIColor(red: CGFloat(color.red), green: CGFloat(color.green), blue: CGFloat(color.blue), alpha: 1)
    }

    private static func hideEdgeEffects(on scrollView: UIScrollView) {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            hide(scrollView.topEdgeEffect)
            hide(scrollView.bottomEdgeEffect)
            hide(scrollView.leftEdgeEffect)
            hide(scrollView.rightEdgeEffect)
        }
        #endif
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private static func hide(_ effect: UIScrollEdgeEffect) {
        if !effect.isHidden {
            effect.isHidden = true
        }
    }
    #endif
}
