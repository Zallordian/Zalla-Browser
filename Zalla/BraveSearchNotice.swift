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

    /// Hides the metrics notice and the banner that holds it. Runs again when Brave injects the notice later.
    static let hideScript = #"""
    (function () {
      if (window.__zallaHideBraveNotice) return;
      window.__zallaHideBraveNotice = true;
      function hide() {
        try {
          var notice = document.getElementById('usage-metrics-notice');
          if (!notice) return;
          var root = notice.closest('banner') || notice;
          root.style.setProperty('display', 'none', 'important');
          notice.style.setProperty('display', 'none', 'important');
        } catch (e) {}
      }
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
