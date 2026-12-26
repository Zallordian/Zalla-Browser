import Foundation
import SwiftUI

/// Weather widget choices. Coordinates stay on this iPhone. Nothing is sent to Zalla.
enum HomeWeatherSettings {
    static let locationModeKey = "homeWeatherLocationMode"
    static let cityKey = "homeWeatherCity"
    static let latitudeKey = "homeWeatherLatitude"
    static let longitudeKey = "homeWeatherLongitude"
    static let unitsKey = "homeWeatherUnits"
    static let hourlyKey = "homeWeatherShowHourly"
    static let highLowKey = "homeWeatherShowHighLow"
    static let feelsLikeKey = "homeWeatherShowFeelsLike"
    static let effectsKey = "homeWeatherShowEffects"
    static let clockKey = "homeWeatherShowClock"

    enum LocationMode: String, CaseIterable, Identifiable {
        case current
        case city

        var id: String { rawValue }

        var title: String {
            switch self {
            case .current: return "Current location"
            case .city: return "A city I pick"
            }
        }
    }

    enum Units: String, CaseIterable, Identifiable {
        case auto
        case fahrenheit
        case celsius

        var id: String { rawValue }

        var title: String {
            switch self {
            case .auto: return "Auto"
            case .fahrenheit: return "Fahrenheit"
            case .celsius: return "Celsius"
            }
        }
    }

    struct Snapshot: Equatable {
        var locationMode: LocationMode
        var city: String
        var latitude: Double?
        var longitude: Double?
        var units: Units
        var showHourly: Bool
        var showHighLow: Bool
        var showFeelsLike: Bool
        var showEffects: Bool
        var showClock: Bool

        static let defaults = Snapshot(
            locationMode: .current,
            city: "",
            latitude: nil,
            longitude: nil,
            units: .auto,
            showHourly: true,
            showHighLow: true,
            showFeelsLike: true,
            showEffects: true,
            showClock: true
        )

        var hasCityCoordinate: Bool {
            guard locationMode == .city, let latitude, let longitude else { return false }
            return abs(latitude) <= 90 && abs(longitude) <= 180 && !city.isEmpty
        }
    }

    static func load(from defaults: UserDefaults = .standard) -> Snapshot {
        var snapshot = Snapshot.defaults
        if let raw = defaults.string(forKey: locationModeKey), let mode = LocationMode(rawValue: raw) {
            snapshot.locationMode = mode
        }
        snapshot.city = (defaults.string(forKey: cityKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if defaults.object(forKey: latitudeKey) != nil, defaults.object(forKey: longitudeKey) != nil {
            snapshot.latitude = defaults.double(forKey: latitudeKey)
            snapshot.longitude = defaults.double(forKey: longitudeKey)
        }
        if let raw = defaults.string(forKey: unitsKey), let units = Units(rawValue: raw) {
            snapshot.units = units
        }
        if defaults.object(forKey: hourlyKey) != nil {
            snapshot.showHourly = defaults.bool(forKey: hourlyKey)
        }
        if defaults.object(forKey: highLowKey) != nil {
            snapshot.showHighLow = defaults.bool(forKey: highLowKey)
        }
        if defaults.object(forKey: feelsLikeKey) != nil {
            snapshot.showFeelsLike = defaults.bool(forKey: feelsLikeKey)
        }
        if defaults.object(forKey: effectsKey) != nil {
            snapshot.showEffects = defaults.bool(forKey: effectsKey)
        }
        if defaults.object(forKey: clockKey) != nil {
            snapshot.showClock = defaults.bool(forKey: clockKey)
        }
        return snapshot
    }

    static let didChange = Notification.Name("zallaHomeWeatherSettingsChanged")

    static func save(_ snapshot: Snapshot, in defaults: UserDefaults = .standard) {
        defaults.set(snapshot.locationMode.rawValue, forKey: locationModeKey)
        defaults.set(snapshot.city.trimmingCharacters(in: .whitespacesAndNewlines), forKey: cityKey)
        if let latitude = snapshot.latitude, let longitude = snapshot.longitude {
            defaults.set(latitude, forKey: latitudeKey)
            defaults.set(longitude, forKey: longitudeKey)
        } else {
            defaults.removeObject(forKey: latitudeKey)
            defaults.removeObject(forKey: longitudeKey)
        }
        defaults.set(snapshot.units.rawValue, forKey: unitsKey)
        defaults.set(snapshot.showHourly, forKey: hourlyKey)
        defaults.set(snapshot.showHighLow, forKey: highLowKey)
        defaults.set(snapshot.showFeelsLike, forKey: feelsLikeKey)
        defaults.set(snapshot.showEffects, forKey: effectsKey)
        defaults.set(snapshot.showClock, forKey: clockKey)
        NotificationCenter.default.post(name: didChange, object: nil)
    }

    static func resetToDefaults(in defaults: UserDefaults = .standard) {
        for key in [locationModeKey, cityKey, latitudeKey, longitudeKey, unitsKey, hourlyKey, highLowKey, feelsLikeKey, effectsKey, clockKey] {
            defaults.removeObject(forKey: key)
        }
        HomeWeatherPlace.reset(in: defaults)
        NotificationCenter.default.post(name: didChange, object: nil)
    }
}

/// Temperature units and labels. Auto follows the locale.
enum HomeWeatherUnits {
    static func resolved(_ units: HomeWeatherSettings.Units, locale: Locale = .current) -> UnitTemperature {
        switch units {
        case .fahrenheit: return .fahrenheit
        case .celsius: return .celsius
        case .auto:
            if locale.measurementSystem == .us {
                return .fahrenheit
            }
            return .celsius
        }
    }

    static func format(
        celsius: Double,
        units: HomeWeatherSettings.Units,
        locale: Locale = .current
    ) -> String {
        let measurement = Measurement(value: celsius, unit: UnitTemperature.celsius)
            .converted(to: resolved(units, locale: locale))
        let formatter = MeasurementFormatter()
        formatter.locale = locale
        formatter.unitOptions = .temperatureWithoutUnit
        formatter.numberFormatter.maximumFractionDigits = 0
        formatter.numberFormatter.minimumFractionDigits = 0
        return formatter.string(from: measurement)
            .replacingOccurrences(of: "°", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func unitSymbol(_ units: HomeWeatherSettings.Units, locale: Locale = .current) -> String {
        resolved(units, locale: locale) == .fahrenheit ? "°F" : "°C"
    }
}

/// Settings, Home and New Tab, Weather.
struct HomeWeatherSettingsView: View {
    @AppStorage(HomeWeather.enabledKey) private var weatherOn = HomeWeather.defaultEnabled
    @State private var settings = HomeWeatherSettings.load()
    @State private var cityQuery = ""
    @State private var hits: [HomePlaceHit] = []
    @State private var searching = false
    @State private var searchMessage: String?

    var body: some View {
        Form {
            Section {
                Toggle("Weather widget", isOn: $weatherOn)
                    .onChange(of: weatherOn) { _, on in
                        HomeWeather.setEnabled(on)
                    }
            } footer: {
                Text("Off until you turn it on. Weather stays on this iPhone. Nothing is sent to Zalla.")
            }

            Section {
                Picker("Location", selection: $settings.locationMode) {
                    ForEach(HomeWeatherSettings.LocationMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                if settings.locationMode == .city {
                    if !settings.city.isEmpty {
                        LabeledContent("City", value: settings.city)
                    }
                    TextField("Search for a city", text: $cityQuery)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .onSubmit { Task { await search() } }
                    Button("Search") { Task { await search() } }
                        .disabled(searching || cityQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if searching { ProgressView() }
                    if let searchMessage {
                        Text(searchMessage).font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(hits) { hit in
                        Button {
                            settings.city = hit.name
                            settings.latitude = hit.latitude
                            settings.longitude = hit.longitude
                            settings.locationMode = .city
                            cityQuery = hit.name
                            hits = []
                            searchMessage = nil
                            persist()
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(hit.name).foregroundStyle(.primary)
                                if !hit.subtitle.isEmpty {
                                    Text(hit.subtitle).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            } header: {
                Text("Location")
            } footer: {
                Text("Current location uses approximate location. Apple looks up the city name on this iPhone. A city you pick is stored here. City search uses Apple Maps. Nothing is sent to Zalla.")
            }

            Section {
                Picker("Units", selection: $settings.units) {
                    ForEach(HomeWeatherSettings.Units.allCases) { units in
                        Text(units.title).tag(units)
                    }
                }
            } header: {
                Text("Units")
            } footer: {
                Text("Auto uses Fahrenheit or Celsius from your iPhone language and region.")
            }

            Section {
                Toggle("Hourly forecast", isOn: $settings.showHourly)
                Toggle("High and low", isOn: $settings.showHighLow)
                Toggle("Feels like", isOn: $settings.showFeelsLike)
                Toggle("Animated effects", isOn: $settings.showEffects)
                Toggle("Clock and date", isOn: $settings.showClock)
            } header: {
                Text("Extras")
            }
        }
        .navigationTitle("Weather")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("settings.weather")
        .onAppear {
            settings = HomeWeatherSettings.load()
            cityQuery = settings.city
            weatherOn = HomeWeather.isEnabled()
        }
        .onChange(of: settings) { _, _ in persist() }
    }

    private func persist() {
        HomeWeatherSettings.save(settings)
    }

    private func search() async {
        let query = cityQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        searching = true
        defer { searching = false }
        hits = await HomePlaceSearch.cities(matching: query)
        searchMessage = hits.isEmpty ? "No cities found. Try another name." : nil
    }
}
