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

    /// Hides the metrics toast. Brave adds it after the page script starts, so this walks the
    /// rendered text and runs again when the toast appears.
    static let hideScript = #"""
    (function () {
      function textOf(el) {
        return ((el && (el.innerText || el.textContent)) || '').toLowerCase();
      }
      function hideNode(el) {
        if (!el || !el.style) return;
        el.style.setProperty('display', 'none', 'important');
        el.style.setProperty('visibility', 'hidden', 'important');
        el.setAttribute('hidden', '');
        el.setAttribute('aria-hidden', 'true');
      }
      function visit(root) {
        if (!root || !root.querySelectorAll) return;
        var nodes = root.querySelectorAll('*');
        for (var i = 0; i < nodes.length; i++) {
          var el = nodes[i];
          if (el.shadowRoot) visit(el.shadowRoot);
          if (el.id === 'usage-metrics-notice') {
            hideNode(el);
            continue;
          }
          var text = textOf(el);
          if (text.indexOf('usage metrics') === -1) continue;
          var rect = el.getBoundingClientRect ? el.getBoundingClientRect() : { height: 0, width: 0 };
          // The toast is a small card. Skip the page and other large wrappers that merely contain it.
          if (rect.height > 240 || rect.width < 40) continue;
          hideNode(el);
        }
      }
      function hide() {
        try { visit(document); } catch (e) {}
      }
      window.__zallaHideBraveNotice = hide;
      hide();
      if (window.__zallaHideBraveNoticeObserver) return;
      var observer = new MutationObserver(hide);
      window.__zallaHideBraveNoticeObserver = observer;
      function start() {
        if (!document.documentElement) return;
        observer.observe(document.documentElement, { childList: true, subtree: true, characterData: true });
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
