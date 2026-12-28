import Foundation
import WebKit

/// Brave Search shows a metrics notice on first visits. Zalla hides it by default so a fresh search
/// stays clear. The switch is local, and turning it on lets the notice show again.
enum BraveSearchNotice {
    static let storageKey = "showBraveSearchUsageNotice"
    static let defaultShow = false

    static func showsNotice(in defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: storageKey) as? Bool ?? defaultShow
    }

    static func hidesNotice(for url: URL?, in defaults: UserDefaults = .standard) -> Bool {
        guard !showsNotice(in: defaults) else { return false }
        guard let host = url?.host?.lowercased() else { return false }
        return host == "search.brave.com" || host.hasSuffix(".search.brave.com")
    }

    /// Hides the metrics toast. Brave adds it after the page script starts, so this watches a small
    /// set of notice selectors and runs again when that toast appears.
    static let hideScript = #"""
    (function () {
      if (window.__zallaHideBraveNoticeInstalled) {
        if (window.__zallaHideBraveNotice) window.__zallaHideBraveNotice();
        return;
      }
      window.__zallaHideBraveNoticeInstalled = true;
      var pending = 0;
      var selectors = [
        '#usage-metrics-notice',
        '[id="usage-metrics-notice"]',
        '[data-testid="usage-metrics-notice"]',
        '[id*="usage-metrics"]',
        '[class*="usage-metrics"]'
      ];
      function hideNode(el) {
        if (!el || !el.style) return;
        el.style.setProperty('display', 'none', 'important');
        el.style.setProperty('visibility', 'hidden', 'important');
        el.setAttribute('hidden', '');
        el.setAttribute('aria-hidden', 'true');
      }
      function looksLikeNotice(el) {
        if (!el) return false;
        if (el.id === 'usage-metrics-notice') return true;
        var text = ((el.textContent) || '').toLowerCase();
        return text.indexOf('usage metrics') !== -1;
      }
      function hideIn(root) {
        if (!root || !root.querySelectorAll) return;
        for (var s = 0; s < selectors.length; s++) {
          var nodes = root.querySelectorAll(selectors[s]);
          for (var i = 0; i < nodes.length; i++) {
            var el = nodes[i];
            if (el.shadowRoot) hideIn(el.shadowRoot);
            if (!looksLikeNotice(el) && el.id !== 'usage-metrics-notice') continue;
            hideNode(el);
          }
        }
        var notice = root.getElementById ? root.getElementById('usage-metrics-notice') : (root.querySelector && root.querySelector('#usage-metrics-notice'));
        if (notice) {
          if (notice.shadowRoot) hideIn(notice.shadowRoot);
          hideNode(notice);
        }
      }
      function hide() {
        pending = 0;
        try { hideIn(document); } catch (e) {}
      }
      function scheduleHide() {
        if (pending) return;
        pending = setTimeout(hide, 300);
      }
      window.__zallaHideBraveNotice = hide;
      hide();
      if (window.__zallaHideBraveNoticeObserver) return;
      var observer = new MutationObserver(scheduleHide);
      window.__zallaHideBraveNoticeObserver = observer;
      function start() {
        if (!document.documentElement) return;
        observer.observe(document.documentElement, { childList: true, subtree: true });
        hide();
      }
      if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start);
      else start();
    })();
    """#

    @MainActor
    static func apply(to webView: WKWebView) {
        guard hidesNotice(for: webView.url) else { return }
        webView.evaluateJavaScript(hideScript, completionHandler: nil)
    }
}
