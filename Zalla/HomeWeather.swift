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

    static func displayCondition(_ raw: String) -> String {
        var words = ""
        for character in raw {
            if character.isUppercase, !words.isEmpty {
                words.append(" ")
            }
            words.append(character)
        }
        return words.replacingOccurrences(of: "_", with: " ").capitalized
    }

    static func hourLabel(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateFormat = "ha"
        return formatter.string(from: date).lowercased()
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
    static let needsCity = "Pick a city in Settings, Home and New Tab, Weather."
    static let currentLocation = "Current location"

    static var all: [String] {
        [off, needsPermission, denied, noNetwork, unavailable, checking, needsCity, currentLocation]
    }
}

/// The place name shown on the Weather widget. Reverse geocoding stays on this iPhone with Apple's geocoder.
enum HomeWeatherPlace {
    static let resolvedKey = "homeWeatherResolvedPlace"

    static func displayName(settings: HomeWeatherSettings.Snapshot, resolved: String?) -> String {
        if settings.locationMode == .city {
            let city = settings.city.trimmingCharacters(in: .whitespacesAndNewlines)
            if !city.isEmpty { return city }
        }
        let place = (resolved ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !place.isEmpty { return place }
        return HomeWeatherCopy.currentLocation
    }

    static func name(locality: String?, subAdministrativeArea: String?, administrativeArea: String?) -> String {
        for value in [locality, subAdministrativeArea, administrativeArea] {
            let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return HomeWeatherCopy.currentLocation
    }

    static func loadResolved(from defaults: UserDefaults = .standard) -> String? {
        let value = defaults.string(forKey: resolvedKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? nil : value
    }

    static func saveResolved(_ name: String, in defaults: UserDefaults = .standard) {
        defaults.set(name.trimmingCharacters(in: .whitespacesAndNewlines), forKey: resolvedKey)
    }

    static func reset(in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: resolvedKey)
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
    case needsCity
    case ready
}

struct HomeWeatherHour: Equatable, Identifiable {
    var id: String { label + temperature }
    var label: String
    var temperature: String
    var symbolName: String
}

struct HomeWeatherSnapshot: Equatable {
    var temperature: String
    var condition: String
    var conditionKey: String
    var symbolName: String
    var place: String
    var feelsLike: String?
    var high: String?
    var low: String?
    var hours: [HomeWeatherHour]
    var isDaylight: Bool
}

/// Debug and screenshot previews. Compiled into Debug only through the caller.
enum HomeWeatherPreview {
    static func snapshot(kind: String, units: HomeWeatherSettings.Units = .fahrenheit) -> HomeWeatherSnapshot? {
        switch kind {
        case "sunny":
            return HomeWeatherSnapshot(
                temperature: HomeWeatherUnits.format(celsius: 25, units: units, locale: Locale(identifier: "en_US")),
                condition: "Clear",
                conditionKey: "clear",
                symbolName: "sun.max.fill",
                place: "Your area",
                feelsLike: HomeWeatherUnits.format(celsius: 26, units: units, locale: Locale(identifier: "en_US")),
                high: HomeWeatherUnits.format(celsius: 27, units: units, locale: Locale(identifier: "en_US")),
                low: HomeWeatherUnits.format(celsius: 16, units: units, locale: Locale(identifier: "en_US")),
                hours: previewHours(base: 25, symbol: "sun.max.fill", units: units),
                isDaylight: true
            )
        case "snow":
            return HomeWeatherSnapshot(
                temperature: HomeWeatherUnits.format(celsius: -2, units: units, locale: Locale(identifier: "en_US")),
                condition: "Snow",
                conditionKey: "snow",
                symbolName: "cloud.snow.fill",
                place: "Your area",
                feelsLike: HomeWeatherUnits.format(celsius: -5, units: units, locale: Locale(identifier: "en_US")),
                high: HomeWeatherUnits.format(celsius: 1, units: units, locale: Locale(identifier: "en_US")),
                low: HomeWeatherUnits.format(celsius: -6, units: units, locale: Locale(identifier: "en_US")),
                hours: previewHours(base: -2, symbol: "cloud.snow.fill", units: units),
                isDaylight: true
            )
        case "clearNight":
            return HomeWeatherSnapshot(
                temperature: HomeWeatherUnits.format(celsius: 8, units: units, locale: Locale(identifier: "en_US")),
                condition: "Clear",
                conditionKey: "clear",
                symbolName: "moon.stars.fill",
                place: "Your area",
                feelsLike: HomeWeatherUnits.format(celsius: 7, units: units, locale: Locale(identifier: "en_US")),
                high: HomeWeatherUnits.format(celsius: 12, units: units, locale: Locale(identifier: "en_US")),
                low: HomeWeatherUnits.format(celsius: 4, units: units, locale: Locale(identifier: "en_US")),
                hours: previewHours(base: 8, symbol: "moon.stars.fill", units: units),
                isDaylight: false
            )
        case "rain":
            return HomeWeatherSnapshot(
                temperature: HomeWeatherUnits.format(celsius: 11, units: units, locale: Locale(identifier: "en_US")),
                condition: "Rain",
                conditionKey: "rain",
                symbolName: "cloud.rain.fill",
                place: "Your area",
                feelsLike: HomeWeatherUnits.format(celsius: 10, units: units, locale: Locale(identifier: "en_US")),
                high: HomeWeatherUnits.format(celsius: 13, units: units, locale: Locale(identifier: "en_US")),
                low: HomeWeatherUnits.format(celsius: 8, units: units, locale: Locale(identifier: "en_US")),
                hours: previewHours(base: 11, symbol: "cloud.rain.fill", units: units),
                isDaylight: true
            )
        default:
            return nil
        }
    }

    private static func previewHours(base: Double, symbol: String, units: HomeWeatherSettings.Units) -> [HomeWeatherHour] {
        (1...5).map { offset in
            HomeWeatherHour(
                label: "\(offset + 2) PM",
                temperature: HomeWeatherUnits.format(celsius: base + Double(offset) * 0.4, units: units, locale: Locale(identifier: "en_US")),
                symbolName: symbol
            )
        }
    }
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
        #if DEBUG
        if let preview = DebugLaunch.weatherPreview,
           var canned = HomeWeatherPreview.snapshot(kind: preview, units: HomeWeatherSettings.load().units) {
            canned.place = HomeWeatherPlace.displayName(
                settings: HomeWeatherSettings.load(),
                resolved: HomeWeatherPlace.loadResolved()
            )
            snapshot = canned
            status = .ready
            message = ""
            attributionLegalURL = URL(string: "https://weatherkit.apple.com/legal-attribution.html")
            return
        }
        #endif
        guard HomeWeather.isEnabled() else {
            status = .idle
            snapshot = nil
            message = HomeWeatherCopy.off
            return
        }
        let settings = HomeWeatherSettings.load()
        if settings.locationMode == .city {
            guard settings.hasCityCoordinate, let latitude = settings.latitude, let longitude = settings.longitude else {
                status = .needsCity
                snapshot = nil
                message = HomeWeatherCopy.needsCity
                return
            }
            status = .idle
            self.message = HomeWeatherCopy.checking
            Task { await loadWeather(for: CLLocation(latitude: latitude, longitude: longitude), place: settings.city) }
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
            let place = await self.reverseGeocode(location)
            await self.loadWeather(for: location, place: place)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.applyFailure(error, context: "location")
        }
    }

    private func reverseGeocode(_ location: CLLocation) async -> String {
        let geocoder = CLGeocoder()
        if let marks = try? await geocoder.reverseGeocodeLocation(location), let mark = marks.first {
            let name = HomeWeatherPlace.name(
                locality: mark.locality,
                subAdministrativeArea: mark.subAdministrativeArea,
                administrativeArea: mark.administrativeArea
            )
            HomeWeatherPlace.saveResolved(name)
            return name
        }
        return HomeWeatherPlace.loadResolved() ?? HomeWeatherCopy.currentLocation
    }

    private func loadWeather(for location: CLLocation, place: String) async {
        do {
            // Native WeatherKit. Apple issues the JWT from the signed WeatherKit entitlement.
            let weather = try await WeatherService.shared.weather(for: location)
            let current = weather.currentWeather
            let settings = HomeWeatherSettings.load()
            let units = settings.units
            let hours = weather.hourlyForecast.prefix(6).map { hour in
                HomeWeatherHour(
                    label: HomeWeather.hourLabel(hour.date),
                    temperature: HomeWeatherUnits.format(celsius: hour.temperature.converted(to: .celsius).value, units: units),
                    symbolName: hour.symbolName
                )
            }
            let today = weather.dailyForecast.first
            snapshot = HomeWeatherSnapshot(
                temperature: HomeWeatherUnits.format(celsius: current.temperature.converted(to: .celsius).value, units: units),
                condition: HomeWeather.displayCondition(current.condition.rawValue),
                conditionKey: current.condition.rawValue,
                symbolName: current.symbolName,
                place: place,
                feelsLike: HomeWeatherUnits.format(celsius: current.apparentTemperature.converted(to: .celsius).value, units: units),
                high: today.map { HomeWeatherUnits.format(celsius: $0.highTemperature.converted(to: .celsius).value, units: units) },
                low: today.map { HomeWeatherUnits.format(celsius: $0.lowTemperature.converted(to: .celsius).value, units: units) },
                hours: Array(hours),
                isDaylight: current.isDaylight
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
