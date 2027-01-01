import XCTest
@testable import Zalla

final class WebRTCProtectionTests: XCTestCase {
    func testSanitizerDropsPublicCandidatesAndBlanksAddresses() {
        let sdp = [
            "v=0",
            "c=IN IP4 184.55.60.157",
            "a=candidate:1 1 UDP 2122252543 192.168.1.8 54400 typ host",
            "a=candidate:2 1 UDP 1686052607 184.55.60.157 54400 typ srflx raddr 192.168.1.8 rport 54400",
            "a=candidate:3 1 UDP 41885439 203.0.113.9 3478 typ relay raddr 0.0.0.0 rport 0",
            "a=candidate:4 1 UDP 1845501695 198.51.100.4 54401 typ prflx raddr 192.168.1.8 rport 54400",
            "a=mid:0"
        ].joined(separator: "\r\n")

        let clean = WebRTCProtection.sanitizeSDP(sdp)
        XCTAssertFalse(clean.contains("184.55.60.157"))
        XCTAssertFalse(clean.contains("192.168.1.8"))
        XCTAssertFalse(clean.contains("typ host"))
        XCTAssertFalse(clean.contains("typ srflx"))
        XCTAssertFalse(clean.contains("typ prflx"))
        XCTAssertTrue(clean.contains("typ relay"))
        XCTAssertTrue(clean.contains("c=IN IP4 0.0.0.0"))
        XCTAssertTrue(clean.contains("a=mid:0"))
    }

    func testSanitizerBlanksIPv6ConnectionLinesAndLeavesOtherText() {
        let sdp = "c=IN IP6 2603:6000::1001\nm=audio 9 UDP/TLS/RTP/SAVPF 111"
        let clean = WebRTCProtection.sanitizeSDP(sdp)
        XCTAssertEqual(clean, "c=IN IP6 0.0.0.0\nm=audio 9 UDP/TLS/RTP/SAVPF 111")
    }

    func testProtectionScriptRunsInThePageWorldAndCanBeTurnedOff() {
        XCTAssertTrue(WebRTCProtection.script.contains("iceTransportPolicy = 'relay'"))
        XCTAssertTrue(WebRTCProtection.script.contains("webkitRTCPeerConnection"))
        XCTAssertTrue(WebRTCProtection.script.contains("[native code]"))
        XCTAssertTrue(WebRTCProtection.disableScript.contains("__zallaBlockWebRTC = false"))
        XCTAssertFalse(WebRTCProtection.script.contains("\u{2014}"))
    }
}
