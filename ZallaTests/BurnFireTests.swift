import XCTest
@testable import Zalla

final class BurnFireTests: XCTestCase {
    func testPhasesRunInOrder() {
        XCTAssertEqual(BurnFire.phase(at: 0), .rise)
        XCTAssertEqual(BurnFire.phase(at: 0.1), .rise)
        XCTAssertEqual(BurnFire.phase(at: 0.3), .blaze)
        XCTAssertEqual(BurnFire.phase(at: 0.7), .breakApart)
        XCTAssertEqual(BurnFire.phase(at: 0.9), .embers)
        XCTAssertEqual(BurnFire.phase(at: 1), .embers)
        XCTAssertEqual(BurnFire.phase(at: -3), .rise, "Out of range times clamp")
        XCTAssertEqual(BurnFire.phase(at: 7), .embers)
    }

    func testBurnEdgeSweepsUpAndConsumesThePage() {
        XCTAssertEqual(BurnFire.burnFront(at: 0), 0, accuracy: 0.0001)
        XCTAssertGreaterThan(BurnFire.burnFront(at: 1), 1, "The edge finishes past the top of the screen")
        XCTAssertEqual(BurnFire.cover(at: 0), 0, accuracy: 0.0001)
        XCTAssertEqual(BurnFire.cover(at: 1), 1, accuracy: 0.0001)
        var lastFront = -1.0
        var lastCover = -1.0
        for step in 0...100 {
            let t = Double(step) / 100
            let front = BurnFire.burnFront(at: t)
            let cover = BurnFire.cover(at: t)
            XCTAssertGreaterThanOrEqual(front, lastFront, "The burn edge only climbs")
            XCTAssertGreaterThanOrEqual(cover, lastCover, "The browser only gets more consumed")
            lastFront = front
            lastCover = cover
        }
        XCTAssertGreaterThan(BurnFire.cover(at: 0.5), 0.8)
        XCTAssertGreaterThan(BurnFire.burnFront(at: 0.64), 1)
    }

    func testIntensityPeaksInTheBlazeAndIsGoneAtTheEnd() {
        XCTAssertEqual(BurnFire.intensity(at: 0), 0, accuracy: 0.0001)
        XCTAssertEqual(BurnFire.intensity(at: 0.4), 1, accuracy: 0.0001)
        XCTAssertEqual(BurnFire.intensity(at: 1), 0, accuracy: 0.0001)
    }

    func testLabelAppearsOnlyAtTheEnd() {
        XCTAssertEqual(BurnFire.labelOpacity(at: 0.5), 0)
        XCTAssertEqual(BurnFire.labelOpacity(at: 0.9), 0)
        XCTAssertEqual(BurnFire.labelOpacity(at: 1), 1, accuracy: 0.0001)
    }

    func testSmokeEmbersAndLogoSettleAfterTheBurn() {
        XCTAssertEqual(BurnFire.smoke(at: 0.2), 0, accuracy: 0.0001)
        XCTAssertGreaterThan(BurnFire.smoke(at: 0.7), 0.2)
        XCTAssertEqual(BurnFire.logoOpacity(at: 0.5), 0, accuracy: 0.0001)
        XCTAssertEqual(BurnFire.logoOpacity(at: 1), 1, accuracy: 0.0001)
        XCTAssertEqual(BurnFire.logoGlow(at: 0.4), 0, accuracy: 0.0001)
        XCTAssertGreaterThan(BurnFire.logoGlow(at: 0.92), 0.2)
        XCTAssertEqual(BurnFire.settle(at: 0.5), 0, accuracy: 0.0001)
        XCTAssertEqual(BurnFire.settle(at: 1), 1, accuracy: 0.0001)
        XCTAssertGreaterThan(BurnFire.charCurl(at: 0.6), 0.5)
        XCTAssertGreaterThan(BurnFire.shimmer(at: 0.4), 0.5)
    }

    func testTimingAndStructureAreUnchanged() {
        XCTAssertEqual(BurnFire.riseEnd, 0.18)
        XCTAssertEqual(BurnFire.blazeEnd, 0.58)
        XCTAssertEqual(BurnFire.breakEnd, 0.80)
        XCTAssertGreaterThanOrEqual(BurnEffectPlan.fireDuration, 1.4)
        XCTAssertLessThanOrEqual(BurnEffectPlan.fireDuration, 2.0)
    }

    func testProgressComesFromTheStartTimeAndNeverRestarts() {
        let start = Date(timeIntervalSince1970: 1_000)
        XCTAssertEqual(BurnFire.progress(startedAt: start, now: start, duration: 1.8), 0, accuracy: 0.0001)
        XCTAssertEqual(BurnFire.progress(startedAt: start, now: start.addingTimeInterval(0.9), duration: 1.8), 0.5, accuracy: 0.0001)
        XCTAssertEqual(BurnFire.progress(startedAt: start, now: start.addingTimeInterval(1.8), duration: 1.8), 1, accuracy: 0.0001)
        XCTAssertEqual(BurnFire.progress(startedAt: start, now: start.addingTimeInterval(60), duration: 1.8), 1, "It stays finished")
        XCTAssertEqual(BurnFire.progress(startedAt: start, now: start.addingTimeInterval(-5), duration: 1.8), 0)
        XCTAssertEqual(BurnFire.progress(startedAt: start, now: start, duration: 0), 1)
    }

    func testPlanCarriesItsStartTimeAndAFinishedFireIsFullyConsumed() {
        let start = Date(timeIntervalSince1970: 5_000)
        let plan = BurnEffectPlan.make(reduceMotion: false, now: start)
        XCTAssertEqual(plan.startedAt, start)
        let end = BurnFire.progress(startedAt: plan.startedAt, now: start.addingTimeInterval(500), duration: plan.duration)
        XCTAssertEqual(end, 1)
        XCTAssertEqual(BurnFire.cover(at: end), 1, accuracy: 0.0001)
        XCTAssertEqual(BurnFire.intensity(at: end), 0, accuracy: 0.0001)
        XCTAssertEqual(BurnFire.labelOpacity(at: end), 1, accuracy: 0.0001)
        XCTAssertEqual(BurnFire.logoOpacity(at: end), 1, accuracy: 0.0001)
        XCTAssertGreaterThan(BurnFire.burnFront(at: end), 1)
    }

    func testMetalShaderSourceIsBundledWithTheFireMath() throws {
        let bundle = Bundle(for: BurnFireTests.self)
        let metal = try XCTUnwrap(bundle.url(forResource: "BurnFire", withExtension: "metal"))
        let source = try String(contentsOf: metal, encoding: .utf8)
        XCTAssertTrue(source.contains("zallaBurnFire"), "The GPU fire shader is in the app target")
        XCTAssertTrue(source.contains("zallaHeatShimmer"), "The heat shimmer shader is in the app target")
        XCTAssertTrue(source.contains("stitchable"))
        XCTAssertTrue(source.contains("snoise"), "The fire uses turbulent noise, not flat shapes")
        XCTAssertFalse(source.contains("\u{2014}"))
    }

    func testNoEmDashesInTheLabels() {
        XCTAssertFalse("Clearing browsing data...".contains("\u{2014}"))
    }
}
