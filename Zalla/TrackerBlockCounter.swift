import Foundation

/// One content blocker rule, enough to decide whether a request would have been blocked.
struct TrackerBlockRule: Equatable, Sendable {
    var urlFilter: String
    var ifDomain: [String]
    var unlessDomain: [String]
    var loadType: [String]
    var resourceType: [String]
    var ignorePrevious: Bool
}

/// On-device matcher for the same lists WebKit compiles. A request is counted only when a block
/// rule matches and no later ignore-previous-rules exception matches. Cosmetic hide rules are skipped.
struct TrackerBlockMatcher: Equatable, @unchecked Sendable {
    var blockRules: [TrackerBlockRule] = []
    var exceptionRules: [TrackerBlockRule] = []
    var blockedHosts: Set<String> = []
    /// Hosts from Zalla's own supplemental list. A later exception in another list cannot unblock them.
    var supplementalHosts: Set<String> = []
    var customBlockedHosts: [String] = []
    /// Compiled once when lists load. Matching a request should not rebuild regexes.
    var compiledFilters: [String: NSRegularExpression] = [:]

    static func == (lhs: TrackerBlockMatcher, rhs: TrackerBlockMatcher) -> Bool {
        lhs.blockRules == rhs.blockRules
            && lhs.exceptionRules == rhs.exceptionRules
            && lhs.blockedHosts == rhs.blockedHosts
            && lhs.supplementalHosts == rhs.supplementalHosts
            && lhs.customBlockedHosts == rhs.customBlockedHosts
    }

    static let empty = TrackerBlockMatcher()

    /// Domain-only WebKit filters used by the bundled lists, including escaped dots.
    private static let domainPrefixes = [
        "^[a-z-]+://([^/]+\\.)?",
        "^https?://([^/]+\\.)?",
        "^http://([^/]+\\.)?",
        "^https://([^/]+\\.)?"
    ]
    private static let domainSuffixes = ["[/:]","[/:?]","[/:]?"]
    private static let hostCharacters = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789.-")

    static func parse(json: String) -> [TrackerBlockRule] {
        guard let data = json.data(using: .utf8),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return raw.compactMap(rule(from:))
    }

    static func rule(from object: [String: Any]) -> TrackerBlockRule? {
        guard let trigger = object["trigger"] as? [String: Any],
              let filter = trigger["url-filter"] as? String, !filter.isEmpty else { return nil }
        let action = object["action"] as? [String: Any]
        let type = (action?["type"] as? String) ?? ""
        if type == "css-display-none" || type == "make-https" { return nil }
        return TrackerBlockRule(
            urlFilter: filter,
            ifDomain: (trigger["if-domain"] as? [String]) ?? [],
            unlessDomain: (trigger["unless-domain"] as? [String]) ?? [],
            loadType: (trigger["load-type"] as? [String]) ?? [],
            resourceType: (trigger["resource-type"] as? [String]) ?? [],
            ignorePrevious: type == "ignore-previous-rules"
        )
    }

    /// Pulls a plain host out of filters such as `^[a-z-]+://([^/]+\.)?00px\.net[/:]`
    /// and `^https?://([^/]+\.)?example\.com`. Backslash-escaped dots and hyphens are accepted.
    static func host(fromDomainFilter filter: String) -> String? {
        var body: String?
        for prefix in domainPrefixes where filter.hasPrefix(prefix) {
            body = String(filter.dropFirst(prefix.count))
            break
        }
        guard var rest = body, !rest.isEmpty else { return nil }
        for suffix in domainSuffixes where rest.hasSuffix(suffix) {
            rest = String(rest.dropLast(suffix.count))
            break
        }
        guard !rest.isEmpty else { return nil }

        var host = ""
        host.reserveCapacity(rest.count)
        var index = rest.startIndex
        while index < rest.endIndex {
            let character = rest[index]
            if character == "\\" {
                let next = rest.index(after: index)
                guard next < rest.endIndex, rest[next] == "." || rest[next] == "-" else { return nil }
                host.append(rest[next])
                index = rest.index(after: next)
                continue
            }
            host.append(character)
            index = rest.index(after: index)
        }
        host = host.lowercased()
        guard host.contains("."),
              !host.hasPrefix("."), !host.hasSuffix("."), !host.contains(".."),
              host.unicodeScalars.allSatisfy({ hostCharacters.contains($0) }) else { return nil }
        return host
    }

    mutating func add(rules: [TrackerBlockRule]) {
        for rule in rules {
            if rule.ignorePrevious {
                exceptionRules.append(rule)
                compile(rule.urlFilter)
            } else if let host = Self.host(fromDomainFilter: rule.urlFilter),
                      rule.ifDomain.isEmpty, rule.unlessDomain.isEmpty,
                      rule.loadType.isEmpty, rule.resourceType.isEmpty {
                blockedHosts.insert(host)
            } else {
                blockRules.append(rule)
                compile(rule.urlFilter)
            }
        }
    }

    /// Builds a matcher from the same JSON WebKit compiled. Safe to call off the main thread.
    static func build(jsonLists: [String], customBlockedHosts: [String], supplementalJSON: String? = nil) -> TrackerBlockMatcher {
        var matcher = TrackerBlockMatcher.empty
        matcher.customBlockedHosts = customBlockedHosts
        if let supplementalJSON {
            let rules = parse(json: supplementalJSON)
            matcher.add(rules: rules)
            for rule in rules where !rule.ignorePrevious {
                if let host = host(fromDomainFilter: rule.urlFilter) {
                    matcher.supplementalHosts.insert(host)
                }
            }
        }
        for json in jsonLists {
            matcher.add(rules: parse(json: json))
        }
        return matcher
    }

    func blocks(url: URL, pageURL: URL?, resourceType: String?) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return false }
        let pageHost = pageURL?.host?.lowercased()
        let requestHost = url.host?.lowercased() ?? ""
        if hostIsListed(requestHost, in: supplementalHosts) {
            return true
        }
        if customBlockedHosts.contains(where: { host in
            requestHost == host || requestHost.hasSuffix("." + host)
        }) {
            return !exceptionMatches(url: url, pageHost: pageHost, requestHost: requestHost, resourceType: resourceType)
        }
        if hostIsBlocked(requestHost),
           !exceptionMatches(url: url, pageHost: pageHost, requestHost: requestHost, resourceType: resourceType) {
            return true
        }
        let matched = blockRules.contains { ruleMatches($0, url: url, pageHost: pageHost, requestHost: requestHost, resourceType: resourceType) }
        guard matched else { return false }
        return !exceptionMatches(url: url, pageHost: pageHost, requestHost: requestHost, resourceType: resourceType)
    }

    private mutating func compile(_ filter: String) {
        if compiledFilters[filter] == nil,
           let regex = try? NSRegularExpression(pattern: filter, options: [.caseInsensitive]) {
            compiledFilters[filter] = regex
        }
    }

    private func hostIsBlocked(_ host: String) -> Bool {
        hostIsListed(host, in: blockedHosts)
    }

    private func hostIsListed(_ host: String, in hosts: Set<String>) -> Bool {
        guard !host.isEmpty else { return false }
        if hosts.contains(host) { return true }
        var parts = host.split(separator: ".")
        while parts.count > 2 {
            parts.removeFirst()
            if hosts.contains(parts.joined(separator: ".")) { return true }
        }
        return false
    }

    private func exceptionMatches(url: URL, pageHost: String?, requestHost: String, resourceType: String?) -> Bool {
        exceptionRules.contains { ruleMatches($0, url: url, pageHost: pageHost, requestHost: requestHost, resourceType: resourceType) }
    }

    private func ruleMatches(
        _ rule: TrackerBlockRule,
        url: URL,
        pageHost: String?,
        requestHost: String,
        resourceType: String?
    ) -> Bool {
        if !rule.ifDomain.isEmpty {
            guard let pageHost, domainList(rule.ifDomain, matches: pageHost) else { return false }
        }
        if !rule.unlessDomain.isEmpty, let pageHost, domainList(rule.unlessDomain, matches: pageHost) {
            return false
        }
        if rule.loadType.contains("third-party") {
            guard let pageHost, !requestHost.isEmpty else { return false }
            if requestHost == pageHost || requestHost.hasSuffix("." + pageHost) || pageHost.hasSuffix("." + requestHost) {
                return false
            }
        }
        if rule.loadType.contains("first-party") {
            guard let pageHost, !requestHost.isEmpty else { return false }
            if !(requestHost == pageHost || requestHost.hasSuffix("." + pageHost) || pageHost.hasSuffix("." + requestHost)) {
                return false
            }
        }
        if let resourceType, !rule.resourceType.isEmpty, !rule.resourceType.contains(resourceType) {
            return false
        }
        return urlFilter(rule.urlFilter, matches: url.absoluteString)
    }

    private func domainList(_ list: [String], matches host: String) -> Bool {
        list.contains { entry in
            var domain = entry.lowercased()
            if domain.hasPrefix("*") { domain.removeFirst() }
            if domain.hasPrefix(".") { domain.removeFirst() }
            return host == domain || host.hasSuffix("." + domain)
        }
    }

    private func urlFilter(_ filter: String, matches url: String) -> Bool {
        let regex = compiledFilters[filter] ?? (try? NSRegularExpression(pattern: filter, options: [.caseInsensitive]))
        guard let regex else {
            return url.range(of: filter, options: .caseInsensitive) != nil
        }
        let range = NSRange(url.startIndex..<url.endIndex, in: url)
        return regex.firstMatch(in: url, range: range) != nil
    }
}

/// Script that reports resource addresses the page tried to load. Native code matches them
/// against the active lists. The script never talks to a server.
enum TrackerBlockWatch {
    static let messageName = "zallaBlockWatch"

    static let script = """
    (function() {
      if (window.__zallaBlockWatch) { return; }
      window.__zallaBlockWatch = true;
      var seen = {};
      var pending = 0;
      function send(url, kind) {
        if (!url || typeof url !== 'string') { return; }
        if (url.indexOf('http') !== 0) { return; }
        if (seen[url]) { return; }
        seen[url] = true;
        try { webkit.messageHandlers.zallaBlockWatch.postMessage({u: url, t: kind || 'raw'}); } catch (e) {}
      }
      function kindFor(el) {
        var tag = ((el && el.tagName) || '').toLowerCase();
        if (tag === 'script') return 'script';
        if (tag === 'img' || tag === 'image') return 'image';
        if (tag === 'iframe' || tag === 'frame') return 'document';
        if (tag === 'link') {
          var rel = ((el.rel || el.getAttribute('rel') || '') + '').toLowerCase();
          return rel.indexOf('stylesheet') !== -1 ? 'style-sheet' : 'raw';
        }
        if (tag === 'video' || tag === 'audio' || tag === 'source') return 'media';
        return 'raw';
      }
      function scan() {
        pending = 0;
        var nodes = document.querySelectorAll('script[src],img[src],iframe[src],frame[src],source[src],video[src],audio[src],link[href]');
        for (var i = 0; i < nodes.length; i++) {
          var el = nodes[i];
          send(el.src || el.href, kindFor(el));
        }
        try {
          var entries = performance.getEntriesByType('resource') || [];
          for (var j = 0; j < entries.length; j++) {
            var entry = entries[j];
            var kind = 'raw';
            var initiator = (entry.initiatorType || '').toLowerCase();
            if (initiator === 'script') kind = 'script';
            else if (initiator === 'img' || initiator === 'image') kind = 'image';
            else if (initiator === 'iframe' || initiator === 'frame') kind = 'document';
            else if (initiator === 'link' || initiator === 'css') kind = 'style-sheet';
            else if (initiator === 'video' || initiator === 'audio') kind = 'media';
            send(entry.name, kind);
          }
        } catch (e) {}
      }
      function scheduleScan() {
        if (pending) { return; }
        pending = setTimeout(scan, 300);
      }
      try {
        var obs = new MutationObserver(scheduleScan);
        obs.observe(document.documentElement || document, {childList: true, subtree: true, attributes: true, attributeFilter: ['src', 'href']});
      } catch (e) {}
      document.addEventListener('error', function(event) {
        var el = event && event.target;
        if (!el) { return; }
        send(el.src || el.href || el.currentSrc, kindFor(el));
      }, true);
      try {
        if (window.PerformanceObserver) {
          var perf = new PerformanceObserver(function(list) {
            var entries = list.getEntries() || [];
            for (var i = 0; i < entries.length; i++) {
              send(entries[i].name, 'raw');
            }
          });
          perf.observe({entryTypes: ['resource']});
        }
      } catch (e) {}
      scan();
      if (window.fetch) {
        var originalFetch = window.fetch;
        window.fetch = function(input) {
          try { send(typeof input === 'string' ? input : (input && input.url), 'raw'); } catch (e) {}
          return originalFetch.apply(this, arguments);
        };
      }
      var open = XMLHttpRequest.prototype.open;
      XMLHttpRequest.prototype.open = function(method, url) {
        try { send(String(url), 'raw'); } catch (e) {}
        return open.apply(this, arguments);
      };
    })();
    """

    static func report(from body: Any) -> (url: URL, type: String)? {
        guard let dict = body as? [String: Any],
              let raw = dict["u"] as? String,
              let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { return nil }
        let type = (dict["t"] as? String) ?? "raw"
        return (url, type)
    }
}

/// Counts unique blocked request URLs for one page load. Never counts the page itself.
struct TrackerBlockTally: Equatable {
    var seen: Set<String> = []

    mutating func consider(
        url: URL,
        pageURL: URL?,
        resourceType: String?,
        matcher: TrackerBlockMatcher,
        blockingOn: Bool,
        blocked: Bool? = nil
    ) -> Bool {
        guard blockingOn else { return false }
        if let pageURL, url == pageURL { return false }
        let key = url.absoluteString
        guard !seen.contains(key) else { return false }
        let matched = blocked ?? matcher.blocks(url: url, pageURL: pageURL, resourceType: resourceType)
        // Keep unmatched URLs out of the seen set until the lists have loaded, so a late compile can still count them.
        if matched || !matcher.blockedHosts.isEmpty || !matcher.blockRules.isEmpty || !matcher.customBlockedHosts.isEmpty {
            seen.insert(key)
        }
        return matched
    }
}
