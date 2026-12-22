import Foundation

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

    /// Hides the metrics notice. Brave now draws it as a toast, and the old element id is not always present.
    /// The script runs again if the toast is added after the first paint.
    static let hideScript = #"""
    (function () {
      function textOf(el) {
        return ((el && (el.innerText || el.textContent)) || '').toLowerCase();
      }
      function isMetrics(el) {
        if (!el || el.nodeType !== 1) return false;
        if (el.id === 'usage-metrics-notice') return true;
        var text = textOf(el);
        return text.indexOf('usage metrics') !== -1 || text.indexOf('private usage metrics') !== -1;
      }
      function hideNode(el) {
        if (!el || !el.style) return;
        el.style.setProperty('display', 'none', 'important');
        el.setAttribute('hidden', '');
        el.setAttribute('aria-hidden', 'true');
      }
      function hide() {
        try {
          var style = document.getElementById('zalla-hide-brave-notice');
          if (!style) {
            style = document.createElement('style');
            style.id = 'zalla-hide-brave-notice';
            style.textContent = '#usage-metrics-notice, banner:has(#usage-metrics-notice) { display: none !important; }';
            (document.documentElement || document.head || document.body).appendChild(style);
          }
          var nodes = document.querySelectorAll('#usage-metrics-notice, .toast-hit, banner, [role="banner"]');
          for (var i = 0; i < nodes.length; i++) {
            var el = nodes[i];
            if (!isMetrics(el)) continue;
            hideNode(el);
            var root = el.closest('banner') || el.closest('.toast-hit') || el;
            hideNode(root);
          }
        } catch (e) {}
      }
      window.__zallaHideBraveNotice = hide;
      hide();
      var observer = new MutationObserver(hide);
      function start() {
        if (!document.documentElement) return;
        observer.observe(document.documentElement, { childList: true, subtree: true });
        hide();
      }
      if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start);
      else start();
    })();
    """#
}
