import Foundation
import WebKit

enum ReaderMode {
    /// JavaScript that extracts article-like content and returns JSON via completion.
    /// Broader selectors and fallbacks so more pages yield readable text.
    static let extractScript = """
    (function() {
      function textOf(el) {
        if (!el) return '';
        return (el.innerText || el.textContent || '').replace(/\\s+/g, ' ').trim();
      }
      function metaContent(sel) {
        var node = document.querySelector(sel);
        if (!node) return '';
        return (node.getAttribute('content') || '').trim();
      }
      var title = metaContent('meta[property="og:title"]') ||
                  metaContent('meta[name="twitter:title"]') ||
                  document.title || '';
      var h1 = document.querySelector('h1');
      if (h1) {
        var h1Text = textOf(h1);
        if (h1Text.length > 0) title = h1Text;
      }
      var byline = metaContent('meta[name="author"]') ||
                   metaContent('meta[property="article:author"]') || '';
      if (!byline) {
        var author = document.querySelector('[rel="author"], .author, .byline, .by-line, [itemprop="author"]');
        if (author) {
          if (author.tagName === 'META') byline = author.getAttribute('content') || '';
          else byline = textOf(author);
        }
      }
      var candidates = [
        document.querySelector('article'),
        document.querySelector('[itemprop="articleBody"]'),
        document.querySelector('.post-content, .entry-content, .article-content, .article-body, .story-body, .post-body, .rich-text, .markdown-body'),
        document.querySelector('[data-testid="article-body"], [data-component="ArticleBody"]'),
        document.querySelector('[role="main"]'),
        document.querySelector('main'),
        document.querySelector('#content, #main-content, #article, .content, .main-content'),
        document.body
      ];
      var article = null;
      var bestScore = 0;
      candidates.forEach(function(node) {
        if (!node) return;
        var sample = textOf(node);
        var score = sample.length;
        if (node.querySelectorAll) {
          score += node.querySelectorAll('p').length * 40;
        }
        if (score > bestScore) {
          bestScore = score;
          article = node;
        }
      });
      if (!article) article = document.body;
      var clone = article.cloneNode(true);
      function dropOverlays(root) {
        if (!root || !root.querySelectorAll) return;
        var selectors = ['[role="dialog"]','[aria-modal="true"]','#centralNotice','.cn-fundraising','.banner','.modal','.overlay','.popup','.frb'];
        selectors.forEach(function(sel) {
          try { root.querySelectorAll(sel).forEach(function(n) { n.remove(); }); } catch (e) {}
        });
      }
      dropOverlays(clone);
      var removeSelectors = [
        'script', 'style', 'noscript', 'iframe', 'nav', 'footer', 'header',
        'aside', 'form', 'button', 'svg', 'canvas',
        '.ad', '.ads', '.advertisement', '.social', '.share', '.related',
        '.comments', '.comment', '.newsletter', '.promo', '.paywall',
        '[aria-hidden="true"]', '[role="navigation"]', '[role="complementary"]'
      ];
      removeSelectors.forEach(function(sel) {
        try {
          clone.querySelectorAll(sel).forEach(function(n) { n.remove(); });
        } catch (e) {}
      });
      var paragraphs = [];
      clone.querySelectorAll('p, h2, h3, h4, li, blockquote, pre, figcaption').forEach(function(node) {
        var t = textOf(node);
        if (t.length < 2) return;
        if (t.length < 24 && node.tagName.toLowerCase() === 'p') return;
        var tag = node.tagName.toLowerCase();
        if (tag === 'figcaption') tag = 'p';
        paragraphs.push({ tag: tag, text: t });
      });
      if (paragraphs.length < 2 && article) {
        var covered = (article.textContent || '').replace(/\\s+/g, ' ').trim();
        if (covered.length > 80) {
          paragraphs = covered.split(/(?<=[\\.\\?\\!])\\s+/).filter(function(s) {
            return s.trim().length > 28;
          }).slice(0, 80).map(function(s) {
            return { tag: 'p', text: s.trim() };
          });
        }
      }
      if (paragraphs.length < 2) {
        var raw = textOf(clone);
        if (raw.length > 60) {
          paragraphs = raw.split(/(?<=[\\.\\?\\!])\\s+/).filter(function(s) {
            return s.trim().length > 28;
          }).slice(0, 80).map(function(s) {
            return { tag: 'p', text: s.trim() };
          });
        }
      }
      if (paragraphs.length === 0) {
        var blocks = [];
        try {
          var walker = document.createTreeWalker(document.body, NodeFilter.SHOW_ELEMENT, null);
          var node;
          while ((node = walker.nextNode())) {
            if (!node || !node.tagName) continue;
            var tag = node.tagName.toLowerCase();
            if (['script','style','noscript','nav','footer','header','aside','button','svg'].indexOf(tag) >= 0) continue;
            if (tag !== 'p' && tag !== 'div' && tag !== 'section' && tag !== 'span') continue;
            if (node.children && node.children.length > 6) continue;
            var t = textOf(node);
            if (t.length < 45 || t.length > 1200) continue;
            blocks.push(t);
          }
        } catch (e) {}
        if (blocks.length >= 2) {
          var seen = {};
          paragraphs = blocks.filter(function(s) {
            if (seen[s]) return false;
            seen[s] = true;
            return true;
          }).slice(0, 50).map(function(s) {
            return { tag: 'p', text: s };
          });
        }
      }
      if (paragraphs.length === 0 && textOf(document.body).length > 90) {
        var bodyText = textOf(document.body);
        paragraphs = bodyText.split(/(?<=[\\.\\?\\!])\\s+/).filter(function(s) {
          return s.trim().length > 36;
        }).slice(0, 50).map(function(s) {
          return { tag: 'p', text: s.trim() };
        });
      }
      return JSON.stringify({
        title: title || 'Article',
        byline: byline,
        site: location.hostname || '',
        paragraphs: paragraphs,
        ok: paragraphs.length > 0
      });
    })();
    """

    static func buildHTML(
        title: String,
        byline: String,
        site: String,
        paragraphs: [[String: String]],
        dark: Bool,
        settings: ReaderSettings = ReaderSettings.load()
    ) -> String {
        let palette = settings.colors(themeDark: dark)
        let bg = palette.background
        let fg = palette.text
        let muted = palette.muted
        let accent = "#E33B4F"
        func escape(_ value: String) -> String {
            value
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
                .replacingOccurrences(of: "\"", with: "&quot;")
        }
        var body = ""
        for item in paragraphs {
            let tag = item["tag"] ?? "p"
            let text = escape(item["text"] ?? "")
            switch tag {
            case "h2": body += "<h2>\(text)</h2>\n"
            case "h3": body += "<h3>\(text)</h3>\n"
            case "h4": body += "<h4>\(text)</h4>\n"
            case "li": body += "<li>\(text)</li>\n"
            case "blockquote": body += "<blockquote>\(text)</blockquote>\n"
            case "pre": body += "<pre>\(text)</pre>\n"
            default: body += "<p>\(text)</p>\n"
            }
        }
        let bylineBlock: String
        if byline.isEmpty && site.isEmpty {
            bylineBlock = ""
        } else if byline.isEmpty {
            bylineBlock = "<p class=\"byline\">\(escape(site))</p>"
        } else if site.isEmpty {
            bylineBlock = "<p class=\"byline\">\(escape(byline))</p>"
        } else {
            bylineBlock = "<p class=\"byline\">\(escape(byline)) · \(escape(site))</p>"
        }
        return """
        <!DOCTYPE html>
        <html>
        <head>
        <meta charset="utf-8"/>
        <meta name="viewport" content="width=device-width, initial-scale=1"/>
        <title>\(escape(title))</title>
        <style>
          :root { color-scheme: \(palette.scheme); }
          body {
            margin: 0 auto;
            padding: 28px 22px 80px;
            max-width: 40rem;
            font: -apple-system-body;
            font-family: \(settings.font.cssFamily);
            font-size: \(String(format: "%.2f", settings.textSize))rem;
            background: \(bg);
            color: \(fg);
            line-height: \(String(format: "%.2f", settings.lineSpacing));
          }
          h1 {
            font-size: 1.75rem;
            line-height: 1.2;
            margin: 0 0 8px;
            letter-spacing: -0.02em;
          }
          .byline {
            color: \(muted);
            font-size: 0.95rem;
            margin: 0 0 24px;
          }
          h2, h3, h4 { margin: 1.4em 0 0.5em; line-height: 1.25; }
          p, li { margin: 0 0 1em; }
          blockquote {
            margin: 1em 0;
            padding-left: 1em;
            border-left: 3px solid \(accent);
            color: \(muted);
          }
          pre {
            overflow-x: auto;
            padding: 12px;
            border-radius: 12px;
            background: \(palette.code);
            font-size: 0.9rem;
          }
          a { color: \(accent); }
        </style>
        </head>
        <body>
          <h1>\(escape(title))</h1>
          \(bylineBlock)
          \(body)
        </body>
        </html>
        """
    }

    struct ExtractedArticle: Equatable {
        var title: String
        var byline: String
        var site: String
        var paragraphs: [[String: String]]
    }

    enum ExtractFailure: Error, Equatable {
        case empty
        case invalidPayload
        case scriptError

        var userMessage: String {
            switch self {
            case .empty:
                return "Reader could not find enough article text on this page. You can reload and try again, or stay on the original page."
            case .invalidPayload:
                return "Reader could not read this page's content. Reload, then open Reader again, or stay on the page."
            case .scriptError:
                return "Reader could not run on this page. Reload, then open Reader again, or stay on the page."
            }
        }
    }

    static func parseExtractedJSON(_ raw: Any?) -> ExtractedArticle? {
        switch parseResult(raw) {
        case .success(let article):
            return article
        case .failure:
            return nil
        }
    }

    static func parseResult(_ raw: Any?) -> Result<ExtractedArticle, ExtractFailure> {
        guard let string = raw as? String,
              let data = string.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return .failure(.invalidPayload)
        }
        let title = object["title"] as? String ?? "Article"
        let byline = object["byline"] as? String ?? ""
        let site = object["site"] as? String ?? ""
        let rawParagraphs = object["paragraphs"] as? [[String: Any]] ?? []
        let paragraphs: [[String: String]] = rawParagraphs.compactMap { item in
            guard let text = item["text"] as? String, !text.isEmpty else { return nil }
            let tag = item["tag"] as? String ?? "p"
            return ["tag": tag, "text": text]
        }
        guard !paragraphs.isEmpty else { return .failure(.empty) }
        return .success(ExtractedArticle(title: title, byline: byline, site: site, paragraphs: paragraphs))
    }
}

/// Lightweight back/forward list snapshots for hold-to-reveal and tests.
struct HistoryListItem: Identifiable, Equatable {
    let id: Int
    let title: String
    let host: String
    let url: URL
}

enum HistoryListHelper {
    /// Takes newest-first items and returns at most `limit` entries with stable ids 1...n.
    static func limited(
        _ items: [(title: String, url: URL)],
        limit: Int = 5
    ) -> [HistoryListItem] {
        let capped = Array(items.prefix(max(0, limit)))
        return capped.enumerated().map { index, item in
            HistoryListItem(
                id: index + 1,
                title: item.title.isEmpty ? (item.url.host ?? item.url.absoluteString) : item.title,
                host: item.url.host ?? item.url.absoluteString,
                url: item.url
            )
        }
    }
}
