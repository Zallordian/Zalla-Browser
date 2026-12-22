import UIKit
import WebKit

/// iOS 17 to 25 have no public `obscuredContentInsets`, so a `position: fixed; bottom: 0` banner still
/// lands on the physical bottom edge, behind Zalla's toolbar. This script lifts those overlays by the
/// chrome height. iOS 26 does the same job in WebKit, and this stays off there so a banner is not lifted twice.
enum BottomOverlayLift {
    static var isNeeded: Bool { !ObscuredInsets.isSupported }

    /// Installed at document end. Native code calls `__zallaSetBottomOverlayInset` whenever the chrome moves.
    static let script = #"""
    (function () {
      if (window.__zallaBottomOverlayLift) return;
      window.__zallaBottomOverlayLift = true;
      var inset = 0;
      var scheduled = false;
      function originalBottom(el) {
        var stored = el.getAttribute('data-zalla-bottom-lift');
        if (stored !== null && stored !== '') {
          var parsed = parseFloat(stored);
          if (isFinite(parsed)) return parsed;
        }
        var current = parseFloat(window.getComputedStyle(el).bottom);
        return isFinite(current) ? current : 0;
      }
      function restore(el) {
        if (!el.hasAttribute('data-zalla-bottom-lift')) return;
        var prev = el.getAttribute('data-zalla-bottom-lift');
        if (prev) el.style.bottom = prev + 'px';
        else el.style.removeProperty('bottom');
        el.removeAttribute('data-zalla-bottom-lift');
      }
      function isBottomFixed(el, viewBottom) {
        if (!el || el === document.body || el === document.documentElement) return false;
        var style = window.getComputedStyle(el);
        if (style.position !== 'fixed') return false;
        if (style.display === 'none' || style.visibility === 'hidden') return false;
        var rect = el.getBoundingClientRect();
        if (rect.width < 8 || rect.height < 8) return false;
        // Full-screen sheets are meant to cover the page, including the area behind the toolbar.
        if (rect.height > viewBottom * 0.55) return false;
        if (el.hasAttribute('data-zalla-bottom-lift')) return true;
        return rect.bottom >= viewBottom - 12;
      }
      function liftAll() {
        scheduled = false;
        if (!document.body) return;
        var viewBottom = window.innerHeight || document.documentElement.clientHeight || 0;
        var nodes = document.body.getElementsByTagName('*');
        for (var i = 0; i < nodes.length; i++) {
          var el = nodes[i];
          if (inset > 0 && isBottomFixed(el, viewBottom)) {
            var base = originalBottom(el);
            if (!el.hasAttribute('data-zalla-bottom-lift')) {
              el.setAttribute('data-zalla-bottom-lift', String(base));
            }
            el.style.setProperty('bottom', (base + inset) + 'px', 'important');
          } else {
            restore(el);
          }
        }
      }
      function schedule() {
        if (scheduled) return;
        scheduled = true;
        requestAnimationFrame(liftAll);
      }
      window.__zallaSetBottomOverlayInset = function (value) {
        inset = Math.max(0, Number(value) || 0);
        schedule();
      };
      function start() {
        if (!document.documentElement) return;
        var observer = new MutationObserver(schedule);
        observer.observe(document.documentElement, { childList: true, subtree: true });
        window.addEventListener('resize', schedule);
        schedule();
      }
      if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start);
      else start();
    })();
    """#

    @MainActor
    static func apply(_ bottom: CGFloat, to webView: WKWebView) {
        guard isNeeded else { return }
        let value = max(bottom, 0)
        webView.evaluateJavaScript(
            "window.__zallaSetBottomOverlayInset && window.__zallaSetBottomOverlayInset(\(value));",
            completionHandler: nil
        )
    }
}
