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
    @Published var message = "Turn on Weather to see conditions for your area."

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
            message = "Turn on Weather to see conditions for your area."
            return
        }
        switch manager.authorizationStatus {
        case .notDetermined:
            status = .needsPermission
            message = "Weather needs approximate location. Zalla asks only when you turn this on."
        case .denied, .restricted:
            status = .denied
            message = "Location is off for Zalla. You can allow it in iOS Settings."
        case .authorizedAlways, .authorizedWhenInUse:
            requestLocation()
        @unknown default:
            status = .unavailable
            message = "Weather is not available right now."
        }
    }

    func requestPermission() {
        manager.requestWhenInUseAuthorization()
    }

    private func requestLocation() {
        status = .idle
        message = "Checking the weather..."
        manager.requestLocation()
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            self.refresh()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in
            await self.loadWeather(for: location)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.status = .unavailable
            self.message = "Weather is not available right now."
        }
    }

    private func loadWeather(for location: CLLocation) async {
        do {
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
            status = .unavailable
            snapshot = nil
            message = "Weather is not available yet. Apple Weather needs WeatherKit turned on for Zalla."
        }
    }
}
