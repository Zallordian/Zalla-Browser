import XCTest
@testable import Zalla

final class SupplementalBlocklistTests: XCTestCase {
    static let turtlecute = [
        "adtago.s3.amazonaws.com",
        "analyticsengine.s3.amazonaws.com",
        "analytics.s3.amazonaws.com",
        "advice-ads.s3.amazonaws.com",
        "pagead2.googlesyndication.com",
        "adservice.google.com",
        "pagead2.googleadservices.com",
        "afs.googlesyndication.com",
        "stats.g.doubleclick.net",
        "ad.doubleclick.net",
        "static.doubleclick.net",
        "m.doubleclick.net",
        "mediavisor.doubleclick.net",
        "ads30.adcolony.com",
        "adc3-launch.adcolony.com",
        "events3alt.adcolony.com",
        "wd.adcolony.com",
        "static.media.net",
        "media.net",
        "analytics.google.com",
        "click.googleanalytics.com",
        "google-analytics.com",
        "ssl.google-analytics.com",
        "adm.hotjar.com",
        "identify.hotjar.com",
        "insights.hotjar.com",
        "script.hotjar.com",
        "surveys.hotjar.com",
        "careers.hotjar.com",
        "mouseflow.com",
        "cdn.mouseflow.com",
        "o2.mouseflow.com",
        "gtm.mouseflow.com",
        "api.mouseflow.com",
        "tools.mouseflow.com",
        "cdn-test.mouseflow.com",
        "freshmarketer.com",
        "claritybt.freshmarketer.com",
        "fwtracks.freshmarketer.com",
        "luckyorange.com",
        "api.luckyorange.com",
        "realtime.luckyorange.com",
        "cdn.luckyorange.com",
        "w1.luckyorange.com",
        "upload.luckyorange.net",
        "cs.luckyorange.net",
        "settings.luckyorange.net",
        "stats.wp.com",
        "notify.bugsnag.com",
        "sessions.bugsnag.com",
        "api.bugsnag.com",
        "app.bugsnag.com",
        "browser.sentry-cdn.com",
        "app.getsentry.com",
        "pixel.facebook.com",
        "an.facebook.com",
        "static.ads-twitter.com",
        "ads-api.twitter.com",
        "ads.linkedin.com",
        "analytics.pointdrive.linkedin.com",
        "ads.pinterest.com",
        "log.pinterest.com",
        "trk.pinterest.com",
        "events.reddit.com",
        "events.redditmedia.com",
        "ads.youtube.com",
        "ads-api.tiktok.com",
        "analytics.tiktok.com",
        "ads-sg.tiktok.com",
        "analytics-sg.tiktok.com",
        "business-api.tiktok.com",
        "ads.tiktok.com",
        "log.byteoversea.com",
        "ads.yahoo.com",
        "analytics.yahoo.com",
        "geo.yahoo.com",
        "udcm.yahoo.com",
        "analytics.query.yahoo.com",
        "partnerads.ysm.yahoo.com",
        "log.fc.yahoo.com",
        "gemini.yahoo.com",
        "adtech.yahooinc.com",
        "extmaps-api.yandex.net",
        "appmetrica.yandex.ru",
        "adfstat.yandex.ru",
        "metrika.yandex.ru",
        "offerwall.yandex.net",
        "adfox.yandex.ru",
        "auction.unityads.unity3d.com",
        "webview.unityads.unity3d.com",
        "config.unityads.unity3d.com",
        "adserver.unityads.unity3d.com",
        "iot-eu-logser.realme.com",
        "iot-logser.realme.com",
        "bdapi-ads.realmemobile.com",
        "bdapi-in-ads.realmemobile.com",
        "api.ad.xiaomi.com",
        "data.mistat.xiaomi.com",
        "data.mistat.india.xiaomi.com",
        "data.mistat.rus.xiaomi.com",
        "sdkconfig.ad.xiaomi.com",
        "sdkconfig.ad.intl.xiaomi.com",
        "tracking.rus.miui.com",
        "adsfs.oppomobile.com",
        "adx.ads.oppomobile.com",
        "ck.ads.oppomobile.com",
        "data.ads.oppomobile.com",
        "metrics.data.hicloud.com",
        "metrics2.data.hicloud.com",
        "grs.hicloud.com",
        "logservice.hicloud.com",
        "logservice1.hicloud.com",
        "logbak.hicloud.com",
        "click.oneplus.cn",
        "samsungads.com",
        "smetrics.samsung.com",
        "nmetrics.samsung.com",
        "samsung-com.112.2o7.net",
        "analytics-api.samsunghealthcn.com",
        "iadsdk.apple.com",
        "metrics.icloud.com",
        "metrics.mzstatic.com",
        "api-adservices.apple.com",
        "books-analytics-events.apple.com",
        "weather-analytics-events.apple.com",
        "notes-analytics-events.apple.com"
    ]

    static let shield = [
        "www.google-analytics.com",
        "www.googletagmanager.com",
        "connect.facebook.net",
        "stats.g.doubleclick.net",
        "pagead2.googlesyndication.com",
        "static.ads-twitter.com",
        "snap.licdn.com",
        "analytics.tiktok.com",
        "sc-static.net",
        "s.pinimg.com",
        "bat.bing.com",
        "static.hotjar.com",
        "cdn.segment.com",
        "cdn.amplitude.com",
        "cdn.mxpnl.com",
        "assets.adobedtm.com",
        "mc.yandex.ru",
        "edge.fullstory.com",
        "secure.quantserve.com",
        "static.criteo.net",
        "widgets.outbrain.com",
        "cdn.taboola.com",
        "browser.sentry-cdn.com",
        "bam.nr-data.net"
    ]

    func testEveryPublicTestHostIsBlocked() throws {
        let json = try inflate("blocklist-supplemental")
        let matcher = TrackerBlockMatcher.build(jsonLists: [], customBlockedHosts: [], supplementalJSON: json)
        let page = URL(string: "https://adblock.turtlecute.org/")!
        for host in Self.turtlecute + Self.shield {
            let url = try XCTUnwrap(URL(string: "https://\(host)/fakepage.html"))
            XCTAssertTrue(matcher.supplementalHosts.contains(host), host)
            XCTAssertTrue(matcher.blockedHosts.contains(host), host)
            XCTAssertTrue(matcher.blocks(url: url, pageURL: page, resourceType: "raw"), host)
            XCTAssertTrue(matcher.blocks(url: url, pageURL: page, resourceType: "fetch"), host)
        }
        XCTAssertEqual(Self.turtlecute.count, 126)
        XCTAssertEqual(Self.shield.count, 24)
    }

    func testSupplementalHostStaysBlockedWhenAnotherListAllowsIt() throws {
        let json = try inflate("blocklist-supplemental")
        let exception = """
        [{"trigger":{"url-filter":".*"},"action":{"type":"ignore-previous-rules"}}]
        """
        let matcher = TrackerBlockMatcher.build(jsonLists: [exception], customBlockedHosts: [], supplementalJSON: json)
        let page = URL(string: "https://adblock.turtlecute.org/")!
        let url = try XCTUnwrap(URL(string: "https://google-analytics.com/fakepage.html"))
        XCTAssertTrue(matcher.blocks(url: url, pageURL: page, resourceType: "raw"))
    }

    func testEscapedHyphenStillCountsAsTheHost() {
        XCTAssertEqual(
            TrackerBlockMatcher.host(fromDomainFilter: #"^[a-z-]+://([^/]+\.)?google\-analytics\.com[/:]"#),
            "google-analytics.com"
        )
    }

    func testCosmeticAndScriptRulesCoverThePublicTestPage() throws {
        let json = try inflate("blocklist-supplemental")
        let rules = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [[String: Any]])
        let selectors = rules.compactMap { ($0["action"] as? [String: Any])?["selector"] as? String }.joined(separator: " ")
        let filters = rules.compactMap { ($0["trigger"] as? [String: Any])?["url-filter"] as? String }
        XCTAssertTrue(selectors.contains(".textads"))
        XCTAssertTrue(selectors.contains(".adsbox"))
        XCTAssertTrue(selectors.contains("#ad_ctd"))
        XCTAssertTrue(filters.contains { $0.contains("adblock") && $0.contains("widget/ads") && $0.contains("js") })
        XCTAssertTrue(filters.contains { $0.contains("adblock") && $0.contains("pagead") && $0.contains("js") })
        XCTAssertFalse(json.contains("\u{2014}"))
    }

    private func inflate(_ resource: String) throws -> String {
        let url = try XCTUnwrap(Bundle.main.url(forResource: resource, withExtension: "deflate"), resource)
        let packed = try Data(contentsOf: url)
        let inflated = try (packed as NSData).decompressed(using: .zlib)
        return try XCTUnwrap(String(data: inflated as Data, encoding: .utf8))
    }
}
