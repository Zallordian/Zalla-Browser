import CoreLocation
import Foundation
import WeatherKit

/// Opt-in weather on the new tab. Off by default. Uses WeatherKit and approximate location.
/// Nothing is sent to a Zalla server.
enum HomeWeather {
    static let enabledKey = "homeWeatherEnabled"
    static let defaultEnabled = false

    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: enabledKey) as? Bool ?? defaultEnabled
    }

    static func setEnabled(_ on: Bool, in defaults: UserDefaults = .standard) {
        defaults.set(on, forKey: enabledKey)
    }
}

/// Short copy for the Weather widget. Real errors stay in the console.
enum HomeWeatherCopy {
    static let off = "Turn on Weather to see conditions for your area."
    static let needsPermission = "Weather needs approximate location. Zalla asks only when you turn this on."
    static let denied = "Location is off for Zalla. Allow it in Settings to see weather."
    static let noNetwork = "Weather needs a network connection. Try again when you are online."
    static let unavailable = "Weather isn't available right now. Try again in a bit."
    static let checking = "Checking the weather..."

    static var all: [String] {
        [off, needsPermission, denied, noNetwork, unavailable, checking]
    }
}

enum HomeWeatherFailure: Equatable {
    case denied
    case noNetwork
    case unavailable

    var status: HomeWeatherStatus {
        switch self {
        case .denied: return .denied
        case .noNetwork, .unavailable: return .unavailable
        }
    }

    var message: String {
        switch self {
        case .denied: return HomeWeatherCopy.denied
        case .noNetwork: return HomeWeatherCopy.noNetwork
        case .unavailable: return HomeWeatherCopy.unavailable
        }
    }

    static func classify(_ error: Error) -> HomeWeatherFailure {
        let nsError = error as NSError
        if nsError.domain == kCLErrorDomain {
            if nsError.code == CLError.denied.rawValue {
                return .denied
            }
            if nsError.code == CLError.network.rawValue {
                return .noNetwork
            }
        }
        if isNetworkError(nsError) {
            return .noNetwork
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? Error {
            let nested = classify(underlying)
            if nested != .unavailable {
                return nested
            }
        }
        return .unavailable
    }

    private static func isNetworkError(_ error: NSError) -> Bool {
        let codes: Set<Int> = [
            URLError.notConnectedToInternet.rawValue,
            URLError.networkConnectionLost.rawValue,
            URLError.timedOut.rawValue,
            URLError.cannotFindHost.rawValue,
            URLError.cannotConnectToHost.rawValue,
            URLError.dnsLookupFailed.rawValue,
            URLError.dataNotAllowed.rawValue,
            URLError.internationalRoamingOff.rawValue
        ]
        if error.domain == NSURLErrorDomain, codes.contains(error.code) {
            return true
        }
        if let urlError = error as? URLError, codes.contains(urlError.code.rawValue) {
            return true
        }
        return false
    }
}

enum HomeWeatherStatus: Equatable {
    case idle
    case needsPermission
    case denied
    case unavailable
    case ready
}

struct HomeWeatherSnapshot: Equatable {
    var temperature: String
    var condition: String
    var symbolName: String
    var place: String
}

@MainActor
final class HomeWeatherModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var status: HomeWeatherStatus = .idle
    @Published var snapshot: HomeWeatherSnapshot?
    @Published var attributionMarkURL: URL?
    @Published var attributionLegalURL: URL?
    @Published var message = HomeWeatherCopy.off

    private let manager = CLLocationManager()
    private var started = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
    }

    func refresh() {
        guard HomeWeather.isEnabled() else {
            status = .idle
            snapshot = nil
            message = HomeWeatherCopy.off
            return
        }
        switch manager.authorizationStatus {
        case .notDetermined:
            status = .needsPermission
            message = HomeWeatherCopy.needsPermission
        case .denied, .restricted:
            status = .denied
            message = HomeWeatherCopy.denied
        case .authorizedAlways, .authorizedWhenInUse:
            requestLocation()
        @unknown default:
            status = .unavailable
            message = HomeWeatherCopy.unavailable
        }
    }

    func requestPermission() {
        manager.requestWhenInUseAuthorization()
    }

    private func requestLocation() {
        status = .idle
        message = HomeWeatherCopy.checking
        manager.requestLocation()
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            self.refresh()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last, location.horizontalAccuracy >= 0 else { return }
        Task { @MainActor in
            await self.loadWeather(for: location)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.applyFailure(error, context: "location")
        }
    }

    private func loadWeather(for location: CLLocation) async {
        do {
            // Native WeatherKit. Apple issues the JWT from the signed WeatherKit entitlement.
            let weather = try await WeatherService.shared.weather(for: location)
            let current = weather.currentWeather
            let formatter = MeasurementFormatter()
            formatter.unitOptions = .temperatureWithoutUnit
            formatter.numberFormatter.maximumFractionDigits = 0
            snapshot = HomeWeatherSnapshot(
                temperature: formatter.string(from: current.temperature),
                condition: String(describing: current.condition).replacingOccurrences(of: "_", with: " ").capitalized,
                symbolName: current.symbolName,
                place: "Nearby"
            )
            status = .ready
            message = ""
            if let attribution = try? await WeatherService.shared.attribution {
                attributionLegalURL = attribution.legalPageURL
                attributionMarkURL = attribution.combinedMarkDarkURL
            }
        } catch {
            applyFailure(error, context: "WeatherKit")
        }
    }

    private func applyFailure(_ error: Error, context: String) {
        print("Weather \(context) failed: \(error)")
        let failure = HomeWeatherFailure.classify(error)
        status = failure.status
        snapshot = nil
        message = failure.message
    }
}
