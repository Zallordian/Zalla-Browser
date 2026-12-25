import CoreLocation
import XCTest
@testable import Zalla

final class HomeWeatherTests: XCTestCase {
    func testUnavailableCopyIsFriendlyAndHasNoDeveloperWording() {
        XCTAssertEqual(HomeWeatherCopy.unavailable, "Weather isn't available right now. Try again in a bit.")
        XCTAssertFalse(HomeWeatherCopy.unavailable.localizedCaseInsensitiveContains("WeatherKit"))
        XCTAssertFalse(HomeWeatherCopy.all.contains { $0.contains("\u{2014}") })
        XCTAssertTrue(HomeWeatherCopy.denied.contains("Settings"))
        XCTAssertTrue(HomeWeatherCopy.noNetwork.localizedCaseInsensitiveContains("network"))
    }

    func testLocationDeniedAndNetworkErrorsGetTheirOwnMessages() {
        let denied = NSError(domain: kCLErrorDomain, code: CLError.denied.rawValue)
        XCTAssertEqual(HomeWeatherFailure.classify(denied), .denied)
        XCTAssertEqual(HomeWeatherFailure.classify(denied).message, HomeWeatherCopy.denied)

        let locationNetwork = NSError(domain: kCLErrorDomain, code: CLError.network.rawValue)
        XCTAssertEqual(HomeWeatherFailure.classify(locationNetwork), .noNetwork)

        let offline = NSError(domain: NSURLErrorDomain, code: URLError.notConnectedToInternet.rawValue)
        XCTAssertEqual(HomeWeatherFailure.classify(offline), .noNetwork)
        XCTAssertEqual(HomeWeatherFailure.classify(offline).message, HomeWeatherCopy.noNetwork)

        let wrapped = NSError(
            domain: "WeatherKit",
            code: 1,
            userInfo: [NSUnderlyingErrorKey: offline]
        )
        XCTAssertEqual(HomeWeatherFailure.classify(wrapped), .noNetwork)
    }

    func testOtherWeatherFailuresStayGeneric() {
        let jwt = NSError(domain: "WeatherDaemon.WDSJWTAuthenticatorServiceListener.Errors", code: 2)
        XCTAssertEqual(HomeWeatherFailure.classify(jwt), .unavailable)
        XCTAssertEqual(HomeWeatherFailure.classify(jwt).message, HomeWeatherCopy.unavailable)
        XCTAssertFalse(HomeWeatherFailure.classify(jwt).message.localizedCaseInsensitiveContains("WeatherKit"))
    }

    func testWeatherKitEntitlementIsDeclaredOnTheAppTarget() throws {
        let yaml = try projectYAML()
        XCTAssertTrue(yaml.contains("com.apple.developer.weatherkit: true"))
        XCTAssertTrue(yaml.contains("NSLocationWhenInUseUsageDescription"))
        XCTAssertTrue(yaml.contains("NSLocationDefaultAccuracyReduced: true"))
        XCTAssertEqual(Changelog.releases.first?.version, "1.0.2")
    }

    private func projectYAML() throws -> String {
        let bundle = Bundle(for: HomeWeatherTests.self)
        let url = bundle.url(forResource: "project", withExtension: "yml")
            ?? bundle.url(forResource: "project.yml", withExtension: nil)
        let resolved = try XCTUnwrap(url, "project.yml was not copied into the test bundle")
        return try String(contentsOf: resolved, encoding: .utf8)
    }
}
