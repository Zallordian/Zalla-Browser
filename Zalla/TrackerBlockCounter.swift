import Foundation

/// One content blocker rule, enough to decide whether a request would have been blocked.
struct TrackerBlockRule: Equatable {
    var urlFilter: String
    var ifDomain: [String]
    var unlessDomain: [String]
    var loadType: [String]
    var resourceType: [String]
    var ignorePrevious: Bool
}

/// On-device matcher for the same lists WebKit compiles. A request is counted only when a block
/// rule matches and no later ignore-previous-rules exception matches. Cosmetic hide rules are skipped.
struct TrackerBlockMatcher: Equatable {
    var blockRules: [TrackerBlockRule] = []
    var exceptionRules: [TrackerBlockRule] = []
    var blockedHosts: Set<String> = []
    var customBlockedHosts: [String] = []
    /// Compiled once when lists load. Matching a request should not rebuild regexes.
    var compiledFilters: [String: NSRegularExpression] = [:]

    static func == (lhs: TrackerBlockMatcher, rhs: TrackerBlockMatcher) -> Bool {
        lhs.blockRules == rhs.blockRules
            && lhs.exceptionRules == rhs.exceptionRules
            && lhs.blockedHosts == rhs.blockedHosts
            && lhs.customBlockedHosts == rhs.customBlockedHosts
    }

    static let empty = TrackerBlockMatcher()

    /// Host pattern used by most EasyList domain rules.
    private static let domainPattern = try! NSRegularExpression(
        pattern: #"^\^\[a-z-\]\+://\(\[\^/\]\+\\\.\)\?([A-Za-z0-9._-]+)\[/:\]$"#
    )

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

    static func host(fromDomainFilter filter: String) -> String? {
        let range = NSRange(filter.startIndex..<filter.endIndex, in: filter)
        guard let match = domainPattern.firstMatch(in: filter, range: range),
              match.numberOfRanges > 1,
              let hostRange = Range(match.range(at: 1), in: filter) else { return nil }
        return String(filter[hostRange]).lowercased()
    }

    mutating func add(rules: [TrackerBlockRule]) {
        for rule in rules {
            if rule.ignorePrevious {
                exceptionRules.append(rule)
            } else if let host = Self.host(fromDomainFilter: rule.urlFilter),
                      rule.ifDomain.isEmpty, rule.unlessDomain.isEmpty,
                      rule.loadType.isEmpty, rule.resourceType.isEmpty {
                blockedHosts.insert(host)
            } else {
                blockRules.append(rule)
            }
            if compiledFilters[rule.urlFilter] == nil,
               let regex = try? NSRegularExpression(pattern: rule.urlFilter, options: [.caseInsensitive]) {
                compiledFilters[rule.urlFilter] = regex
            }
        }
    }

    func blocks(url: URL, pageURL: URL?, resourceType: String?) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return false }
        let pageHost = pageURL?.host?.lowercased()
        let requestHost = url.host?.lowercased() ?? ""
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

    private func hostIsBlocked(_ host: String) -> Bool {
        guard !host.isEmpty else { return false }
        if blockedHosts.contains(host) { return true }
        var parts = host.split(separator: ".")
        while parts.count > 2 {
            parts.removeFirst()
            if blockedHosts.contains(parts.joined(separator: ".")) { return true }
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
      function send(url, kind) {
        if (!url || typeof url !== 'string') { return; }
        if (url.indexOf('http') !== 0) { return; }
        var key = kind + ' ' + url;
        if (seen[key]) { return; }
        seen[key] = true;
        try { webkit.messageHandlers.zallaBlockWatch.postMessage({u: url, t: kind}); } catch (e) {}
      }
      function scan() {
        var nodes = document.querySelectorAll('script[src],img[src],iframe[src],source[src],video[src],audio[src],link[href]');
        for (var i = 0; i < nodes.length; i++) {
          var el = nodes[i];
          var tag = (el.tagName || '').toLowerCase();
          var kind = 'raw';
          if (tag === 'script') kind = 'script';
          else if (tag === 'img') kind = 'image';
          else if (tag === 'iframe') kind = 'document';
          else if (tag === 'link') kind = 'style-sheet';
          else if (tag === 'video' || tag === 'audio' || tag === 'source') kind = 'media';
          send(el.src || el.href, kind);
        }
      }
      try {
        var obs = new MutationObserver(scan);
        obs.observe(document.documentElement || document, {childList: true, subtree: true, attributes: true, attributeFilter: ['src', 'href']});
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
        blockingOn: Bool
    ) -> Bool {
        guard blockingOn else { return false }
        if let pageURL, url == pageURL { return false }
        let key = url.absoluteString
        guard !seen.contains(key) else { return false }
        let blocked = matcher.blocks(url: url, pageURL: pageURL, resourceType: resourceType)
        // Keep unmatched URLs out of the seen set until the lists have loaded, so a late compile can still count them.
        if blocked || !matcher.blockedHosts.isEmpty || !matcher.blockRules.isEmpty || !matcher.customBlockedHosts.isEmpty {
            seen.insert(key)
        }
        return blocked
    }
}
