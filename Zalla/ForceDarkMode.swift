import Foundation

/// Force a dark look on websites. Off by default. A site can override the global switch.
/// Images, video, canvas, and SVG keep their own colors. Nothing leaves the device.
enum ForceDarkMode {
    static let globalKey = "forceDarkWebsites"
    static let sitesKey = "forceDarkSites"
    static let defaultEnabled = false
    static let styleID = "zalla-force-dark"

    static func isGloballyOn(in defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: globalKey) as? Bool ?? defaultEnabled
    }

    static func siteOverrides(in defaults: UserDefaults = .standard) -> [String: Bool] {
        defaults.dictionary(forKey: sitesKey) as? [String: Bool] ?? [:]
    }

    static func hostKey(for url: URL?) -> String? {
        guard let host = url?.host?.lowercased(), !host.isEmpty else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// Per-site choice wins. Otherwise the global switch decides.
    static func isEnabled(for url: URL?, in defaults: UserDefaults = .standard) -> Bool {
        guard let host = hostKey(for: url) else { return isGloballyOn(in: defaults) }
        if let override = siteOverrides(in: defaults)[host] { return override }
        return isGloballyOn(in: defaults)
    }

    static func setGlobal(_ on: Bool, in defaults: UserDefaults = .standard) {
        defaults.set(on, forKey: globalKey)
    }

    static func setSite(_ on: Bool?, for url: URL?, in defaults: UserDefaults = .standard) {
        guard let host = hostKey(for: url) else { return }
        var sites = siteOverrides(in: defaults)
        if let on {
            sites[host] = on
        } else {
            sites.removeValue(forKey: host)
        }
        defaults.set(sites, forKey: sitesKey)
    }

    static func clear(in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: globalKey)
        defaults.removeObject(forKey: sitesKey)
    }

    /// Dark stylesheet matched to Zalla's dark background. Media is left alone.
    static func stylesheet(background: String = "#111111", text: String = "#F2F2F2") -> String {
        """
        html, body {
          background: \(background) !important;
          color: \(text) !important;
        }
        body, p, li, td, th, span, div, h1, h2, h3, h4, h5, h6, label, a, article, section, header, footer, nav, main {
          color: inherit;
        }
        a { color: #8CB4FF !important; }
        input, textarea, select, button {
          background: #1C1C1E !important;
          color: \(text) !important;
          border-color: #3A3A3C !important;
        }
        img, video, picture, canvas, svg, iframe, embed, object {
          filter: none !important;
          background: transparent !important;
        }
        """
    }

    static func applyScript(enabled: Bool, background: String = "#111111") -> String {
        let css = stylesheet(background: background)
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "`", with: "\\`")
            .replacingOccurrences(of: "\n", with: " ")
        if enabled {
            return """
            (function() {
              var id = '\(styleID)';
              var style = document.getElementById(id);
              if (!style) {
                style = document.createElement('style');
                style.id = id;
                (document.head || document.documentElement).appendChild(style);
              }
              style.textContent = `\(css)`;
              document.documentElement.style.colorScheme = 'dark';
            })();
            """
        }
        return """
        (function() {
          var style = document.getElementById('\(styleID)');
          if (style) style.remove();
          document.documentElement.style.colorScheme = '';
        })();
        """
    }
}
