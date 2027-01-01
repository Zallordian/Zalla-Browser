import SwiftUI
import UIKit
import CryptoKit
import ImageIO
import zlib

/// Site icons for shortcuts, tabs, bookmarks, and history. Zalla reads the site's own icon links
/// and fetches the image from that site. It never uses a third party favicon service, so no other
/// company learns which sites someone saved. Private tabs fetch and keep nothing. Burn It All
/// clears the cache. Settings, Privacy and Security, Show site icons turns the whole thing off.
enum FaviconSettings {
    static let storageKey = "showSiteIcons"
    static let defaultEnabled = true

    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: storageKey) as? Bool ?? defaultEnabled
    }

    static func setEnabled(_ on: Bool, in defaults: UserDefaults = .standard) {
        defaults.set(on, forKey: storageKey)
    }
}

/// Build 48: site icons for tabs, bookmarks, and history. Before this build Zalla drew a generic globe everywhere.
/// After a page loads, a small script reads the page's own icon links (link rel icon, apple-touch-icon, and the web
/// app manifest). Zalla fetches the best one straight from the site, never through a third party favicon service,
/// and keeps a small copy per host on this device. Private tabs fetch and keep nothing. Burn It All clears the cache.
enum FaviconPicker {
    /// One icon the page declares.
    struct Candidate: Equatable {
        var url: URL
        /// Largest side in pixels from the sizes attribute, 0 when unknown.
        var size: Int
        var isTouchIcon: Bool
        var isSVG: Bool
        var isPNG: Bool
        var isSquare: Bool
    }

    /// Safari-like request headers so sites return the same public icon markup a browser would see.
    static let browserUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
    static let htmlAccept = "text/html,application/xhtml+xml;q=0.9,*/*;q=0.1"
    static let imageAccept = "image/png,image/apng,image/webp,image/jpeg,image/x-icon,image/vnd.microsoft.icon,image/*;q=0.8,*/*;q=0.5"
    static let manifestAccept = "application/manifest+json,application/json;q=0.9,*/*;q=0.1"
    /// Icons at least this wide are sharp enough for a shortcut tile. Smaller copies are retried.
    static let crispSide = 96
    static let maxHTMLBytes = 2_500_000

    /// Reads "32x32", "16x16 32x32", or "any". "any" usually means SVG, which counts as unknown.
    static func largestSide(_ sizes: String?) -> Int {
        guard let sizes else { return 0 }
        return sizes.lowercased().split(separator: " ").compactMap { token -> Int? in
            let parts = token.split(separator: "x")
            guard parts.count == 2, let w = Int(parts[0]), let h = Int(parts[1]) else { return nil }
            return max(w, h)
        }.max() ?? 0
    }

    static func isSquare(_ sizes: String?) -> Bool {
        guard let sizes else { return true }
        let tokens = sizes.lowercased().split(separator: " ")
        if tokens.isEmpty || tokens.contains("any") { return true }
        return tokens.contains { token in
            let parts = token.split(separator: "x")
            guard parts.count == 2, let w = Int(parts[0]), let h = Int(parts[1]) else { return false }
            return w == h
        }
    }

    static func isSVG(url: URL, type: String?) -> Bool {
        (type?.lowercased().contains("svg") ?? false) || url.pathExtension.lowercased() == "svg"
            || url.absoluteString.lowercased().hasPrefix("data:image/svg")
    }

    static func isPNG(url: URL, type: String?) -> Bool {
        if let type, type.lowercased().contains("png") { return true }
        return url.pathExtension.lowercased() == "png"
    }

    /// Resolves a page href, including protocol-relative URLs such as //cdn.example/icon.png.
    static func resolvedURL(_ href: String, pageURL: URL) -> URL? {
        let trimmed = href.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("//") {
            let scheme = pageURL.scheme?.lowercased() == "http" ? "http" : "https"
            return URL(string: scheme + ":" + trimmed)
        }
        return URL(string: trimmed, relativeTo: pageURL)?.absoluteURL
    }

    /// Builds candidates from what the page script returned: [["href": ..., "rel": ..., "sizes": ..., "type": ...]].
    static func candidates(from links: [[String: String]], pageURL: URL) -> [Candidate] {
        links.compactMap { link in
            guard let href = link["href"],
                  let url = resolvedURL(href, pageURL: pageURL),
                  let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" else { return nil }
            let rel = (link["rel"] ?? "").lowercased()
            return Candidate(
                url: upgraded(url, pageURL: pageURL),
                size: largestSide(link["sizes"]),
                isTouchIcon: rel.contains("apple-touch-icon"),
                isSVG: isSVG(url: url, type: link["type"]),
                isPNG: isPNG(url: url, type: link["type"]),
                isSquare: isSquare(link["sizes"])
            )
        }
    }

    /// An http icon on an https page is fetched over https.
    static func upgraded(_ url: URL, pageURL: URL) -> URL {
        guard url.scheme?.lowercased() == "http", pageURL.scheme?.lowercased() != "http",
              var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        parts.scheme = "https"
        return parts.url ?? url
    }

    /// Prefer https for the page itself when the person typed or saved an http address.
    static func httpsURL(for url: URL) -> URL {
        guard url.scheme?.lowercased() == "http",
              var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        parts.scheme = "https"
        return parts.url ?? url
    }

    /// Higher is better. Square PNG near 180 wins, then other rasters, then the site root icons.
    static func score(_ candidate: Candidate) -> Int {
        let size = candidate.size > 0 ? candidate.size : (candidate.isTouchIcon ? 180 : 32)
        var value = 0
        if candidate.isPNG { value += 1_000 }
        if candidate.isSquare { value += 200 }
        if candidate.isTouchIcon { value += 80 }
        if size >= crispSide { value += 120 }
        if size > 0 && size < 48 { value -= 80 }
        // Prefer a sharp tile-sized icon, then larger art that can be scaled down cleanly.
        if size >= 180 {
            value += max(0, 180 - abs(min(size, 256) - 180) / 2)
        } else {
            value += max(0, size)
        }
        return value
    }

    /// The order to try: page icons (largest square PNG near 180 first), then well-known site icons,
    /// then /favicon.ico. SVG goes last, since it can't be drawn as a small image here.
    static func ordered(_ candidates: [Candidate], pageURL: URL) -> [URL] {
        let raster = candidates.filter { !$0.isSVG }.sorted { score($0) > score($1) }.map(\.url)
        var result: [URL] = []
        for url in raster where !result.contains(url) { result.append(url) }
        for url in wellKnownIcons(for: pageURL) where !result.contains(url) { result.append(url) }
        result = Array(result.prefix(16))
        for candidate in candidates where candidate.isSVG && !result.contains(candidate.url) {
            result.append(candidate.url)
        }
        return result
    }

    static func rootURL(for pageURL: URL, path: String) -> URL? {
        guard let host = pageURL.host, !host.isEmpty else { return nil }
        var parts = URLComponents()
        parts.scheme = pageURL.scheme?.lowercased() == "http" ? "http" : "https"
        parts.host = host
        parts.port = pageURL.port
        parts.path = path
        return parts.url
    }

    static func rootTouchIcon(for pageURL: URL) -> URL? {
        rootURL(for: pageURL, path: "/apple-touch-icon.png")
    }

    static func rootFavicon(for pageURL: URL) -> URL? {
        rootURL(for: pageURL, path: "/favicon.ico")
    }

    /// Common icon paths on this host, then the same paths on the parent site.
    static func wellKnownIcons(for pageURL: URL) -> [URL] {
        let paths = [
            "/apple-touch-icon.png",
            "/apple-touch-icon-precomposed.png",
            "/favicons/apple-touch-icon.png",
            "/apple-touch-icon-180x180.png",
            "/favicon.png",
            "/favicon.ico"
        ]
        var urls: [URL] = []
        for hostURL in lookupPageURLs(for: pageURL) {
            for path in paths {
                if let url = rootURL(for: hostURL, path: path), !urls.contains(url) {
                    urls.append(url)
                }
            }
        }
        return urls
    }

    /// The page host, then www-stripped and parent hosts such as mail.proton.me -> proton.me.
    static func lookupPageURLs(for pageURL: URL) -> [URL] {
        guard let host = pageURL.host, !host.isEmpty else { return [pageURL] }
        var hosts: [String] = []
        func add(_ value: String) {
            let lowered = value.lowercased()
            if !lowered.isEmpty && !hosts.contains(lowered) { hosts.append(lowered) }
        }
        add(host)
        if host.lowercased().hasPrefix("www.") { add(String(host.dropFirst(4))) }
        if let key = key(for: host) {
            let labels = key.split(separator: ".")
            if labels.count >= 3 {
                add(labels.dropFirst().joined(separator: "."))
            }
        }
        return hosts.compactMap { name in
            var parts = URLComponents()
            parts.scheme = pageURL.scheme?.lowercased() == "http" ? "http" : "https"
            parts.host = name
            parts.path = "/"
            return parts.url
        }
    }

    /// The cache key: the host without a leading www, lowercased.
    static func key(for host: String?) -> String? {
        guard var host = host?.lowercased(), !host.isEmpty else { return nil }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return host
    }

    /// Letter for the tile shown before a site's icon is known: the first letter or digit of the main name.
    static func letter(for host: String?) -> String {
        guard let key = key(for: host) else { return "?" }
        let first = key.split(separator: ".").first.map(String.init) ?? key
        return first.first(where: { $0.isLetter || $0.isNumber }).map { String($0).uppercased() } ?? "?"
    }

    /// Reads icons from the manifest JSON: {"icons": [{"src", "sizes", "type"}]}.
    static func manifestLinks(_ data: Data) -> [[String: String]] {
        let payload = uncompressed(data)
        guard let object = try? JSONSerialization.jsonObject(with: payload) as? [String: Any],
              let icons = object["icons"] as? [[String: Any]] else { return [] }
        return icons.compactMap { icon in
            guard let src = icon["src"] as? String else { return nil }
            var link = ["href": src, "rel": "manifest-icon"]
            if let sizes = icon["sizes"] as? String { link["sizes"] = sizes }
            if let type = icon["type"] as? String { link["type"] = type }
            return link
        }
    }

    /// Pulls icon link tags out of a page's HTML when Zalla has not opened that page in a tab.
    static func links(fromHTML html: String) -> [[String: String]] {
        let pattern = #"<link\b[^>]*>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        var links: [[String: String]] = []
        regex.enumerateMatches(in: html, options: [], range: range) { match, _, stop in
            guard let match, let tagRange = Range(match.range, in: html) else { return }
            let tag = String(html[tagRange])
            let rel = attribute("rel", in: tag)?.lowercased() ?? ""
            guard rel.contains("icon") || rel.split(separator: " ").contains("manifest") || rel == "manifest" else { return }
            var link: [String: String] = ["rel": rel]
            if let href = attribute("href", in: tag) { link["href"] = href }
            if let sizes = attribute("sizes", in: tag) { link["sizes"] = sizes }
            if let type = attribute("type", in: tag) { link["type"] = type }
            links.append(link)
            if links.count >= 40 { stop.pointee = true }
        }
        return links
    }

    /// Honors <base href> so relative icon paths resolve the way a browser would.
    static func documentURL(fromHTML html: String, pageURL: URL) -> URL {
        let pattern = #"<base\b[^>]*>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return pageURL }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        guard let match = regex.firstMatch(in: html, options: [], range: range),
              let tagRange = Range(match.range, in: html),
              let href = attribute("href", in: String(html[tagRange])),
              let base = resolvedURL(href, pageURL: pageURL) else { return pageURL }
        return upgraded(base, pageURL: pageURL)
    }

    static func attribute(_ name: String, in tag: String) -> String? {
        let pattern = #"\#(name)\s*=\s*("([^"]*)"|'([^']*)'|([^\s>]+))"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(tag.startIndex..<tag.endIndex, in: tag)
        guard let match = regex.firstMatch(in: tag, options: [], range: range) else { return nil }
        for index in 2...4 {
            if let valueRange = Range(match.range(at: index), in: tag) {
                return String(tag[valueRange])
            }
        }
        return nil
    }

    /// True when this host is one the person added or opened in a normal tab.
    static func mayFetch(host: String?, allowedHosts: Set<String>) -> Bool {
        guard let key = key(for: host) else { return false }
        return allowedHosts.contains(key)
    }

    static func allowedHosts(shortcuts: [HomeShortcut], bookmarks: [SavedPage], history: [SavedPage]) -> Set<String> {
        var hosts = Set<String>()
        for shortcut in shortcuts {
            if let key = key(for: shortcut.url?.host) { hosts.insert(key) }
        }
        for page in bookmarks + history {
            if let key = key(for: page.url.host) { hosts.insert(key) }
        }
        return hosts
    }

    /// HTML that a site returned in place of an icon, or a gzip body that was never unpacked.
    static func looksLikeHTML(_ data: Data) -> Bool {
        let sample = uncompressed(data).prefix(64)
        guard let text = String(data: sample, encoding: .utf8) ?? String(data: sample, encoding: .isoLatin1) else { return false }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return trimmed.hasPrefix("<!doctype html") || trimmed.hasPrefix("<html") || trimmed.hasPrefix("<head")
    }

    static func looksLikeImage(_ data: Data) -> Bool {
        let bytes = uncompressed(data)
        guard bytes.count >= 8, !looksLikeHTML(bytes) else { return false }
        if bytes.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return true } // PNG
        if bytes.starts(with: [0xFF, 0xD8, 0xFF]) { return true } // JPEG
        if bytes.starts(with: [0x47, 0x49, 0x46, 0x38]) { return true } // GIF
        if bytes.starts(with: [0x00, 0x00, 0x01, 0x00]) { return true } // ICO
        if bytes.starts(with: [0x42, 0x4D]) { return true } // BMP
        if bytes.count >= 12 {
            let riff = bytes.prefix(4)
            let webp = bytes.dropFirst(8).prefix(4)
            if riff.elementsEqual([0x52, 0x49, 0x46, 0x46]) && webp.elementsEqual([0x57, 0x45, 0x42, 0x50]) { return true }
        }
        return UIImage(data: bytes) != nil
    }

    /// Unpacks a gzip body when a server ignores Accept-Encoding and URLSession leaves the bytes packed.
    static func uncompressed(_ data: Data) -> Data {
        guard data.count >= 18, data[data.startIndex] == 0x1f, data[data.startIndex + 1] == 0x8b else { return data }
        return gunzip(data) ?? data
    }

    static func gunzip(_ data: Data) -> Data? {
        guard !data.isEmpty else { return nil }
        var stream = z_stream()
        // 15 + 32 lets zlib read a gzip or zlib wrapper.
        let started = inflateInit2_(&stream, 15 + 32, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard started == Z_OK else { return nil }
        defer { inflateEnd(&stream) }

        var output = Data()
        let chunk = 64 * 1024
        let finished: Bool = data.withUnsafeBytes { src in
            guard let srcBase = src.bindMemory(to: Bytef.self).baseAddress else { return false }
            stream.next_in = UnsafeMutablePointer(mutating: srcBase)
            stream.avail_in = uInt(data.count)
            var buffer = [UInt8](repeating: 0, count: chunk)
            while true {
                let result: Int32 = buffer.withUnsafeMutableBytes { dest in
                    stream.next_out = dest.bindMemory(to: Bytef.self).baseAddress
                    stream.avail_out = uInt(chunk)
                    return inflate(&stream, Z_NO_FLUSH)
                }
                let produced = chunk - Int(stream.avail_out)
                if produced > 0 { output.append(contentsOf: buffer.prefix(produced)) }
                if result == Z_STREAM_END { return true }
                if result != Z_OK { return false }
                if produced == 0 && stream.avail_in == 0 { return false }
                if output.count > maxHTMLBytes { return false }
            }
        }
        return finished && !output.isEmpty ? output : nil
    }

    /// Pixel size of the largest frame in an image, used to decide whether a cached icon is sharp enough.
    static func pixelSide(of data: Data) -> Int {
        let payload = uncompressed(data)
        guard let source = CGImageSourceCreateWithData(payload as CFData, nil) else { return 0 }
        let count = CGImageSourceGetCount(source)
        var best = 0
        for index in 0..<count {
            guard let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] else { continue }
            let width = props[kCGImagePropertyPixelWidth] as? Int ?? 0
            let height = props[kCGImagePropertyPixelHeight] as? Int ?? 0
            best = max(best, width, height)
        }
        return best
    }

    /// Runs in the page after it loads. Reads only the page's own link tags.
    static let script = """
    (function() {
      var out = [];
      var links = document.querySelectorAll('link[rel]');
      for (var i = 0; i < links.length && out.length < 40; i++) {
        var l = links[i];
        var rel = (l.getAttribute('rel') || '').toLowerCase();
        if (rel.indexOf('icon') === -1 && rel !== 'manifest') continue;
        out.push({ href: l.href || '', rel: rel, sizes: l.getAttribute('sizes') || '', type: l.getAttribute('type') || '' });
      }
      return out;
    })();
    """
}

/// The on device icon cache. Memory first, then a small PNG per host in Caches.
@MainActor
final class FaviconStore: ObservableObject {
    static let shared = FaviconStore()

    @Published private(set) var revision = 0
    private var memory: [String: UIImage] = [:]
    private var memorySide: [String: Int] = [:]
    private var inFlight: Set<String> = []
    private var lastFetch: [String: Date] = [:]
    /// Last lookup for each host, including failed and small-icon results, kept across launches.
    private var lookups: [String: LookupRecord] = [:]
    private var allowedHosts: Set<String> = []
    private var prefetchTask: Task<Void, Never>?
    private var prefetchGeneration = 0
    /// Prefetch publishes many icons. Hold revision bumps until that batch finishes.
    private var coalesceRevision = false
    private var pendingRevision = false
    let directory: URL
    /// Icons are refreshed at most once a day per host.
    static let refreshInterval: TimeInterval = 24 * 60 * 60
    nonisolated static let maxBytes = 512 * 1024
    nonisolated static let side: CGFloat = 256
    /// Prefetch never opens more than this many site lookups at once.
    static let prefetchConcurrency = 4
    private let injectedSession: URLSession?
    private let diskQueue = DispatchQueue(label: "zalla.favicons.disk", qos: .utility)

    struct LookupRecord: Codable, Equatable {
        var fetchedAt: Date
        var outcome: String
        var side: Int
    }

    init(directory: URL? = nil, session: URLSession? = nil) {
        self.directory = directory ?? (FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory).appendingPathComponent("Favicons", isDirectory: true)
        self.injectedSession = session
        loadLookups()
    }

    private var lookupsURL: URL {
        directory.appendingPathComponent("lookups.json")
    }

    private lazy var session: URLSession = {
        if let injectedSession { return injectedSession }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.httpAdditionalHeaders = [
            "User-Agent": FaviconPicker.browserUserAgent,
            "Accept-Language": "en-US,en;q=0.8"
        ]
        return URLSession(configuration: config)
    }()

    func fileURL(for key: String) -> URL {
        let digest = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent("\(digest.prefix(32)).png")
    }

    func sideURL(for key: String) -> URL {
        fileURL(for: key).deletingPathExtension().appendingPathExtension("side")
    }

    func image(for host: String?) -> UIImage? {
        guard FaviconSettings.isEnabled() else { return nil }
        guard let key = FaviconPicker.key(for: host) else { return nil }
        if let cached = memory[key] { return cached }
        if let data = try? Data(contentsOf: fileURL(for: key)), let image = UIImage(data: data) {
            memory[key] = image
            if let sideText = try? String(contentsOf: sideURL(for: key), encoding: .utf8), let side = Int(sideText) {
                memorySide[key] = side
            } else {
                memorySide[key] = Int(max(image.size.width, image.size.height))
            }
            return image
        }
        return nil
    }

    func cachedSide(for host: String?) -> Int {
        guard let key = FaviconPicker.key(for: host) else { return 0 }
        if let side = memorySide[key] { return side }
        _ = image(for: host)
        return memorySide[key] ?? 0
    }

    func store(_ image: UIImage, for key: String, sourceSide: Int) {
        memory[key] = image
        memorySide[key] = sourceSide
        persistIcon(image, for: key, sourceSide: sourceSide, wait: true)
        rememberLookup(key: key, outcome: sourceSide >= FaviconPicker.crispSide ? "crisp" : "small", side: sourceSide)
        lastFetch[key] = Date()
        bumpRevision()
    }

    func removeAll() {
        prefetchTask?.cancel()
        prefetchTask = nil
        prefetchGeneration += 1
        coalesceRevision = false
        pendingRevision = false
        memory.removeAll()
        memorySide.removeAll()
        lastFetch.removeAll()
        lookups.removeAll()
        inFlight.removeAll()
        try? FileManager.default.removeItem(at: directory)
        bumpRevision()
    }

    func remember(shortcuts: [HomeShortcut], bookmarks: [SavedPage], history: [SavedPage]) {
        allowedHosts = FaviconPicker.allowedHosts(shortcuts: shortcuts, bookmarks: bookmarks, history: history)
    }

    func allow(url: URL) {
        if let key = FaviconPicker.key(for: url.host) {
            allowedHosts.insert(key)
        }
    }

    func isAllowed(_ url: URL) -> Bool {
        FaviconPicker.mayFetch(host: url.host, allowedHosts: allowedHosts)
    }

    /// Called after a page loads in a regular tab. Private tabs never get here.
    func update(pageURL: URL, links: [[String: String]]) {
        guard FaviconSettings.isEnabled() else { return }
        allow(url: pageURL)
        Task { await fetch(pageURL: pageURL, links: links, force: !hasCrispIcon(for: pageURL.host)) }
    }

    /// Called when a shortcut or bookmark is added. Fetches that site's own icon, never a third party.
    func fetchAddedSite(_ url: URL) {
        fetchKnownSite(url, force: true)
    }

    /// Called when a regular tab records a visit, so Recently Visited can pick up the site icon.
    func fetchKnownSite(_ url: URL, force: Bool = false) {
        guard FaviconSettings.isEnabled() else { return }
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return }
        allow(url: url)
        Task { await fetchFromSite(url, force: force) }
    }

    /// Looks up icons for shortcuts, bookmarks, and pages opened in a normal tab.
    /// Visible shortcuts go first, and only a few lookups run at once.
    func prefetchKnownSites(shortcuts: [HomeShortcut], bookmarks: [SavedPage], history: [SavedPage]) {
        guard FaviconSettings.isEnabled() else { return }
        remember(shortcuts: shortcuts, bookmarks: bookmarks, history: history)
        var seen = Set<String>()
        var urls: [URL] = []
        for url in shortcuts.compactMap(\.url) + bookmarks.map(\.url) + history.map(\.url) {
            guard let key = FaviconPicker.key(for: url.host), seen.insert(key).inserted else { continue }
            if !needsLookup(for: key, host: url.host, force: false) { continue }
            urls.append(url)
        }
        prefetchTask?.cancel()
        prefetchGeneration += 1
        let token = prefetchGeneration
        coalesceRevision = true
        prefetchTask = Task { [weak self] in
            await self?.runPrefetch(urls)
            guard let self, token == self.prefetchGeneration else { return }
            self.finishPrefetchRevision()
        }
    }

    /// Hosts whose last lookup is still fresh, including sites that only served a small icon or failed.
    func hasFreshLookup(for host: String?) -> Bool {
        guard let key = FaviconPicker.key(for: host), let record = lookups[key] else { return false }
        return Date().timeIntervalSince(record.fetchedAt) < Self.refreshInterval
    }

    func hasCrispIcon(for host: String?) -> Bool {
        image(for: host) != nil && cachedSide(for: host) >= FaviconPicker.crispSide
    }

    private func needsLookup(for key: String, host: String?, force: Bool) -> Bool {
        if force { return true }
        let last = lastFetch[key] ?? lookups[key]?.fetchedAt
        if hasCrispIcon(for: host) {
            if let last, Date().timeIntervalSince(last) >= Self.refreshInterval { return true }
            return false
        }
        if let last, Date().timeIntervalSince(last) < Self.refreshInterval {
            return false
        }
        return true
    }

    private func runPrefetch(_ urls: [URL]) async {
        guard !urls.isEmpty else { return }
        await withTaskGroup(of: Void.self) { group in
            var next = 0
            let limit = min(Self.prefetchConcurrency, urls.count)
            func enqueue() {
                guard next < urls.count else { return }
                let url = urls[next]
                next += 1
                group.addTask { @MainActor in
                    await self.fetchFromSite(url, force: false)
                }
            }
            for _ in 0..<limit { enqueue() }
            for await _ in group {
                if Task.isCancelled { break }
                enqueue()
            }
        }
    }

    private func bumpRevision() {
        if coalesceRevision {
            pendingRevision = true
            return
        }
        revision += 1
    }

    private func finishPrefetchRevision() {
        coalesceRevision = false
        guard pendingRevision else { return }
        pendingRevision = false
        revision += 1
    }

    private func rememberLookup(key: String, outcome: String, side: Int) {
        lookups[key] = LookupRecord(fetchedAt: Date(), outcome: outcome, side: side)
        lastFetch[key] = lookups[key]?.fetchedAt
        persistLookups()
    }

    private func loadLookups() {
        guard let data = try? Data(contentsOf: lookupsURL),
              let decoded = try? JSONDecoder().decode([String: LookupRecord].self, from: data) else { return }
        lookups = decoded
        for (key, record) in decoded {
            lastFetch[key] = record.fetchedAt
        }
    }

    private func persistLookups() {
        let snapshot = lookups
        let url = lookupsURL
        let folder = directory
        diskQueue.sync {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if let data = try? JSONEncoder().encode(snapshot) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    private func persistIcon(_ image: UIImage, for key: String, sourceSide: Int, wait: Bool) {
        let file = fileURL(for: key)
        let sideFile = sideURL(for: key)
        let folder = directory
        let work = {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if let png = image.pngData() { try? png.write(to: file, options: .atomic) }
            try? String(sourceSide).write(to: sideFile, atomically: true, encoding: .utf8)
        }
        if wait {
            diskQueue.sync(execute: work)
        } else {
            diskQueue.async(execute: work)
        }
    }

    private func persistIconOffMain(_ image: UIImage, for key: String, sourceSide: Int) async {
        let file = fileURL(for: key)
        let sideFile = sideURL(for: key)
        let folder = directory
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            diskQueue.async {
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                if let png = image.pngData() { try? png.write(to: file, options: .atomic) }
                try? String(sourceSide).write(to: sideFile, atomically: true, encoding: .utf8)
                continuation.resume()
            }
        }
    }

    private func fetch(pageURL: URL, links: [[String: String]], force: Bool) async {
        guard let key = FaviconPicker.key(for: pageURL.host), !inFlight.contains(key) else { return }
        if !needsLookup(for: key, host: pageURL.host, force: force) { return }
        inFlight.insert(key)
        defer { inFlight.remove(key) }
        var all = links
        if let manifest = links.first(where: { ($0["rel"] ?? "").split(separator: " ").contains("manifest") || $0["rel"] == "manifest" })?["href"],
           let manifestURL = FaviconPicker.resolvedURL(manifest, pageURL: pageURL),
           let data = await download(manifestURL, accept: FaviconPicker.manifestAccept) {
            all += FaviconPicker.manifestLinks(data).map { link in
                var l = link
                l["href"] = FaviconPicker.resolvedURL(link["href"] ?? "", pageURL: manifestURL)?.absoluteString ?? ""
                return l
            }
        }
        let iconLinks = all.filter { link in
            let rel = link["rel"] ?? ""
            return rel != "manifest" && !rel.split(separator: " ").contains("manifest")
        }
        let order = FaviconPicker.ordered(FaviconPicker.candidates(from: iconLinks, pageURL: pageURL), pageURL: pageURL)
        if await storeBestIcon(from: order, key: key) { return }
        await fetchFromSite(pageURL, force: true, alreadyLocked: true)
    }

    func fetchFromSite(_ pageURL: URL, force: Bool = false, alreadyLocked: Bool = false) async {
        guard FaviconPicker.mayFetch(host: pageURL.host, allowedHosts: allowedHosts) else { return }
        guard let key = FaviconPicker.key(for: pageURL.host) else { return }
        if !alreadyLocked {
            guard !inFlight.contains(key) else { return }
            if !needsLookup(for: key, host: pageURL.host, force: force) { return }
            inFlight.insert(key)
        }
        defer { if !alreadyLocked { inFlight.remove(key) } }

        let start = FaviconPicker.httpsURL(for: pageURL)
        var documentURL = start
        var links: [[String: String]] = []
        if let page = await downloadHTML(start) {
            documentURL = page.url
            links = await Self.parseLinks(fromHTML: page.html)
            let base = await Self.parseDocumentURL(fromHTML: page.html, pageURL: page.url)
            if base != page.url {
                links = links.map { link in
                    var copy = link
                    if let href = link["href"], let resolved = FaviconPicker.resolvedURL(href, pageURL: base) {
                        copy["href"] = resolved.absoluteString
                    }
                    return copy
                }
            } else {
                documentURL = page.url
            }
            if base != page.url { documentURL = base }
        }

        var all = links
        if let manifest = links.first(where: { ($0["rel"] ?? "").contains("manifest") })?["href"],
           let manifestURL = FaviconPicker.resolvedURL(manifest, pageURL: documentURL),
           let data = await download(manifestURL, accept: FaviconPicker.manifestAccept) {
            all += FaviconPicker.manifestLinks(data).map { link in
                var l = link
                l["href"] = FaviconPicker.resolvedURL(link["href"] ?? "", pageURL: manifestURL)?.absoluteString ?? ""
                return l
            }
        }
        let iconLinks = all.filter { !($0["rel"] ?? "").contains("manifest") }
        var order = FaviconPicker.ordered(FaviconPicker.candidates(from: iconLinks, pageURL: documentURL), pageURL: documentURL)
        if documentURL.host != start.host {
            for url in FaviconPicker.wellKnownIcons(for: start) where !order.contains(url) {
                order.append(url)
            }
        }
        if await storeBestIcon(from: order, key: key) { return }

        // A subdomain such as mail.proton.me may hide its icons; the parent site often still lists them.
        for parent in FaviconPicker.lookupPageURLs(for: documentURL).dropFirst() {
            guard let page = await downloadHTML(parent) else { continue }
            let parentLinks = await Self.parseLinks(fromHTML: page.html)
            let parentDoc = await Self.parseDocumentURL(fromHTML: page.html, pageURL: page.url)
            let parentOrder = FaviconPicker.ordered(
                FaviconPicker.candidates(from: parentLinks.filter { !($0["rel"] ?? "").contains("manifest") }, pageURL: parentDoc),
                pageURL: parentDoc
            )
            if await storeBestIcon(from: parentOrder, key: key) { return }
        }
        if lookups[key] == nil {
            rememberLookup(key: key, outcome: "failed", side: cachedSide(for: key))
        }
    }

    /// Tries each candidate and keeps the sharpest usable image, preferring a crisp icon as soon as one arrives.
    @discardableResult
    private func storeBestIcon(from urls: [URL], key: String) async -> Bool {
        var bestImage: UIImage?
        var bestSide = 0
        for url in urls.prefix(16) {
            guard let data = await download(url, accept: FaviconPicker.imageAccept),
                  FaviconPicker.looksLikeImage(data),
                  let decoded = await Self.decodeOffMain(data) else { continue }
            if decoded.sourceSide > bestSide {
                bestImage = decoded.image
                bestSide = decoded.sourceSide
            }
            if bestSide >= FaviconPicker.crispSide, let bestImage {
                await publish(bestImage, for: key, sourceSide: bestSide)
                return true
            }
        }
        if let bestImage, bestSide >= 8 {
            // Keep a small icon rather than a monogram. The lookup is remembered so launch does not refetch it.
            if cachedSide(for: key) < bestSide {
                await publish(bestImage, for: key, sourceSide: bestSide)
            } else {
                rememberLookup(key: key, outcome: "small", side: bestSide)
            }
            return bestSide >= FaviconPicker.crispSide
        }
        return false
    }

    private func publish(_ image: UIImage, for key: String, sourceSide: Int) async {
        memory[key] = image
        memorySide[key] = sourceSide
        // Refresh the UI as soon as the icon is in memory. Disk writes stay off the main thread.
        bumpRevision()
        await persistIconOffMain(image, for: key, sourceSide: sourceSide)
        rememberLookup(key: key, outcome: sourceSide >= FaviconPicker.crispSide ? "crisp" : "small", side: sourceSide)
        lastFetch[key] = Date()
    }

    nonisolated private static func parseLinks(fromHTML html: String) async -> [[String: String]] {
        await Task.detached(priority: .utility) {
            FaviconPicker.links(fromHTML: html)
        }.value
    }

    nonisolated private static func parseDocumentURL(fromHTML html: String, pageURL: URL) async -> URL {
        await Task.detached(priority: .utility) {
            FaviconPicker.documentURL(fromHTML: html, pageURL: pageURL)
        }.value
    }

    /// HTML can be larger than an icon. Only the document is kept, unpacked if the site gzipped it.
    private func downloadHTML(_ url: URL) async -> (url: URL, html: String)? {
        var request = URLRequest(url: url)
        request.setValue(FaviconPicker.htmlAccept, forHTTPHeaderField: "Accept")
        request.setValue(FaviconPicker.browserUserAgent, forHTTPHeaderField: "User-Agent")
        guard let result = try? await session.data(for: request) else { return nil }
        let data = FaviconPicker.uncompressed(result.0)
        guard let http = result.1 as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              data.count > 0, data.count <= FaviconPicker.maxHTMLBytes else { return nil }
        let html = await Task.detached(priority: .utility) { () -> String? in
            String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
        }.value
        guard let html, !html.isEmpty else { return nil }
        return (http.url ?? url, html)
    }

    /// Follows redirects (URLSession does by default) and gives up on anything too big or not an image.
    private func download(_ url: URL, accept: String) async -> Data? {
        var request = URLRequest(url: FaviconPicker.httpsURL(for: url))
        request.setValue(accept, forHTTPHeaderField: "Accept")
        request.setValue(FaviconPicker.browserUserAgent, forHTTPHeaderField: "User-Agent")
        guard let result = try? await session.data(for: request) else { return nil }
        let data = FaviconPicker.uncompressed(result.0)
        guard let http = result.1 as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              data.count > 0, data.count <= Self.maxBytes else { return nil }
        if accept == FaviconPicker.imageAccept && !FaviconPicker.looksLikeImage(data) { return nil }
        return data
    }

    /// PNG, ICO, JPEG, GIF, and WebP decode natively. The largest ICO frame is kept so a 16px stamp is not scaled up.
    /// SVG does not decode here, so it simply fails and the next one is tried.
    nonisolated static func decodeOffMain(_ data: Data) async -> (image: UIImage, sourceSide: Int)? {
        await Task.detached(priority: .utility) {
            decode(data)
        }.value
    }

    /// PNG, ICO, JPEG, GIF, and WebP decode natively. The largest ICO frame is kept so a 16px stamp is not scaled up.
    /// SVG does not decode here, so it simply fails and the next one is tried.
    nonisolated static func decode(_ data: Data) -> (image: UIImage, sourceSide: Int)? {
        let payload = FaviconPicker.uncompressed(data)
        guard FaviconPicker.looksLikeImage(payload) else { return nil }
        guard let image = largestBitmap(from: payload) ?? UIImage(data: payload),
              image.size.width >= 8, image.size.height >= 8 else { return nil }
        let sourceSide = max(FaviconPicker.pixelSide(of: payload), Int(max(image.size.width, image.size.height) * image.scale))
        let longest = max(image.size.width, image.size.height)
        let scale = longest > side ? side / longest : 1
        let target = CGSize(width: max(1, image.size.width * scale), height: max(1, image.size.height * scale))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let rendered = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return (rendered, sourceSide)
    }

    nonisolated private static func largestBitmap(from data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        var best: CGImage?
        var bestSide = 0
        for index in 0..<count {
            guard let cgImage = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            let side = max(cgImage.width, cgImage.height)
            if side > bestSide {
                bestSide = side
                best = cgImage
            }
        }
        guard let best else { return nil }
        return UIImage(cgImage: best)
    }
}

/// A site's icon, or a letter tile in the accent color when Zalla hasn't seen the site yet.
struct FaviconView: View {
    let host: String?
    var size: CGFloat = 20
    var isPrivate = false
    var accent: Color = Color.accentColor
    @ObservedObject private var store = FaviconStore.shared
    @AppStorage(FaviconSettings.storageKey) private var showSiteIcons = FaviconSettings.defaultEnabled

    var body: some View {
        let _ = store.revision
        Group {
            if showSiteIcons, !isPrivate, let image = store.image(for: host) {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
            } else {
                RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
                    .fill(accent.opacity(0.18))
                    .overlay {
                        Text(isPrivate ? "" : FaviconPicker.letter(for: host))
                            .font(.system(size: size * 0.55, weight: .semibold, design: .rounded))
                            .foregroundStyle(accent)
                    }
                    .overlay {
                        if isPrivate {
                            Image(systemName: "eye.slash").font(.system(size: size * 0.5)).foregroundStyle(accent)
                        }
                    }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
        .accessibilityHidden(true)
    }
}
