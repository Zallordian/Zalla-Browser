import Foundation

/// On-device page translation. Text is collected in the page, translated with Apple's Translation
/// framework when it is available, and written back in place. Nothing is sent to Google or Zalla.
enum PageTranslation {
    static let originalAttr = "data-zalla-original"

    static var isSupported: Bool {
        if #available(iOS 18.0, *) { return true }
        return false
    }

    /// Collects visible text nodes. Skips scripts, styles, and empty bits.
    static let collectScript = """
    (function() {
      var skip = { SCRIPT:1, STYLE:1, NOSCRIPT:1, TEXTAREA:1, INPUT:1, CODE:1 };
      var items = [];
      var walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, null);
      var node;
      while ((node = walker.nextNode())) {
        var parent = node.parentElement;
        if (!parent || skip[parent.tagName]) continue;
        var text = (node.nodeValue || '').replace(/\\s+/g, ' ').trim();
        if (text.length < 2) continue;
        items.push(text);
        if (items.length >= 80) break;
      }
      return JSON.stringify(items);
    })();
    """

    static func applyScript(pairs: [(original: String, translated: String)]) -> String {
        let payload: [[String: String]] = pairs.map { ["o": $0.original, "t": $0.translated] }
        let data = (try? JSONSerialization.data(withJSONObject: payload)) ?? Data("[]".utf8)
        let json = String(data: data, encoding: .utf8) ?? "[]"
        return """
        (function() {
          var pairs = \(json);
          var map = {};
          pairs.forEach(function(p) { map[p.o] = p.t; });
          var skip = { SCRIPT:1, STYLE:1, NOSCRIPT:1, TEXTAREA:1, INPUT:1, CODE:1 };
          var walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, null);
          var node;
          while ((node = walker.nextNode())) {
            var parent = node.parentElement;
            if (!parent || skip[parent.tagName]) continue;
            var raw = node.nodeValue || '';
            var key = raw.replace(/\\s+/g, ' ').trim();
            if (!map[key]) continue;
            if (!parent.getAttribute('\(originalAttr)')) parent.setAttribute('\(originalAttr)', raw);
            node.nodeValue = raw.replace(key, map[key]);
          }
          document.documentElement.setAttribute('data-zalla-translated', '1');
        })();
        """
    }

    static let revertScript = """
    (function() {
      var nodes = document.querySelectorAll('[\(originalAttr)]');
      nodes.forEach(function(el) {
        var original = el.getAttribute('\(originalAttr)');
        if (original == null) return;
        if (el.childNodes.length === 1 && el.childNodes[0].nodeType === 3) {
          el.childNodes[0].nodeValue = original;
        }
        el.removeAttribute('\(originalAttr)');
      });
      document.documentElement.removeAttribute('data-zalla-translated');
    })();
    """

    static func parseCollected(_ raw: Any?) -> [String] {
        guard let string = raw as? String,
              let data = string.data(using: .utf8),
              let items = try? JSONSerialization.jsonObject(with: data) as? [String] else {
            return []
        }
        var seen = Set<String>()
        return items.filter { seen.insert($0).inserted }
    }

    static func targetLanguageCode(from locale: Locale = .current) -> String {
        if #available(iOS 16.0, *) {
            return locale.language.languageCode?.identifier ?? "en"
        }
        return locale.languageCode ?? "en"
    }
}
