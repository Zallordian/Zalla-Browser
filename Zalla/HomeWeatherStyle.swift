import Foundation

/// RGB stop used by the Weather card gradient. Kept as numbers so unit tests can check the mapping.
struct HomeWeatherRGB: Equatable {
    var red: Double
    var green: Double
    var blue: Double
}

/// Card looks for the new tab Weather widget. Mapped from the WeatherKit condition and daylight.
enum HomeWeatherLook: String, Equatable, CaseIterable {
    case sunny
    case night
    case rain
    case snow
    case fog
    case overcast

    var gradientStart: HomeWeatherRGB {
        switch self {
        case .sunny: return HomeWeatherRGB(red: 0.10, green: 0.42, blue: 0.96)
        case .night: return HomeWeatherRGB(red: 0.18, green: 0.22, blue: 0.78)
        case .rain: return HomeWeatherRGB(red: 0.05, green: 0.62, blue: 0.58)
        case .snow: return HomeWeatherRGB(red: 0.42, green: 0.68, blue: 0.92)
        case .fog: return HomeWeatherRGB(red: 0.45, green: 0.56, blue: 0.68)
        case .overcast: return HomeWeatherRGB(red: 0.38, green: 0.52, blue: 0.66)
        }
    }

    var gradientEnd: HomeWeatherRGB {
        switch self {
        case .sunny: return HomeWeatherRGB(red: 0.38, green: 0.74, blue: 0.99)
        case .night: return HomeWeatherRGB(red: 0.62, green: 0.38, blue: 0.86)
        case .rain: return HomeWeatherRGB(red: 0.28, green: 0.84, blue: 0.52)
        case .snow: return HomeWeatherRGB(red: 0.58, green: 0.66, blue: 0.90)
        case .fog: return HomeWeatherRGB(red: 0.52, green: 0.62, blue: 0.74)
        case .overcast: return HomeWeatherRGB(red: 0.48, green: 0.58, blue: 0.70)
        }
    }

    var glow: HomeWeatherRGB {
        switch self {
        case .sunny: return HomeWeatherRGB(red: 0.20, green: 0.55, blue: 0.98)
        case .night: return HomeWeatherRGB(red: 0.42, green: 0.32, blue: 0.86)
        case .rain: return HomeWeatherRGB(red: 0.12, green: 0.70, blue: 0.52)
        case .snow: return HomeWeatherRGB(red: 0.62, green: 0.76, blue: 0.94)
        case .fog, .overcast: return HomeWeatherRGB(red: 0.50, green: 0.60, blue: 0.72)
        }
    }
}

enum HomeWeatherIllustration: String, Equatable {
    case sun
    case moon
    case cloudyNight
    case rain
    case snow
    case fog
    case overcast
}

struct HomeWeatherStyle: Equatable {
    var look: HomeWeatherLook
    var title: String
    var illustration: HomeWeatherIllustration
}

enum HomeWeatherStyles {
    static func style(condition raw: String, isDaylight: Bool) -> HomeWeatherStyle {
        let key = HomeWeatherEffects.normalized(raw)
        let look = look(for: key, isDaylight: isDaylight)
        return HomeWeatherStyle(
            look: look,
            title: title(condition: raw, isDaylight: isDaylight),
            illustration: illustration(for: key, look: look, isDaylight: isDaylight)
        )
    }

    static func look(for key: String, isDaylight: Bool) -> HomeWeatherLook {
        if isThunder(key) || isRain(key) { return .rain }
        if isSnow(key) { return .snow }
        if isFog(key) { return .fog }
        if isCloudy(key) {
            if !isDaylight { return .night }
            if key == "partlycloudy" || key == "mostlyclear" { return .sunny }
            return .overcast
        }
        if isClear(key) {
            return isDaylight ? .sunny : .night
        }
        return isDaylight ? .sunny : .night
    }

    static func title(condition raw: String, isDaylight: Bool) -> String {
        let key = HomeWeatherEffects.normalized(raw)
        if key == "clear" {
            return isDaylight ? "Sunny" : "Clear Night"
        }
        if key == "mostlyclear", isDaylight {
            return "Mostly Sunny"
        }
        if !isDaylight, isCloudy(key) || key == "mostlyclear" {
            return "Cloudy Night"
        }
        return HomeWeather.displayCondition(raw)
    }

    static func illustration(for key: String, look: HomeWeatherLook, isDaylight: Bool) -> HomeWeatherIllustration {
        switch look {
        case .sunny:
            return .sun
        case .night:
            return isCloudy(key) || key == "mostlyclear" ? .cloudyNight : .moon
        case .rain:
            return .rain
        case .snow:
            return .snow
        case .fog:
            return .fog
        case .overcast:
            return .overcast
        }
    }

    /// Full weekday, month, and day for the Weather card, such as Saturday, December 26.
    static func cardDate(
        _ date: Date,
        locale: Locale = .current,
        timeZone: TimeZone = .current
    ) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate("EEEEMMMMd")
        return formatter.string(from: date)
    }

    private static func isThunder(_ key: String) -> Bool {
        key.contains("thunder") || key.contains("storm") || key == "hurricane" || key == "tropicalstorm"
    }

    private static func isSnow(_ key: String) -> Bool {
        key.contains("snow") || key.contains("flurries") || key.contains("sleet")
            || key == "blizzard" || key == "wintrymix" || key == "hail" || key == "blowingsnow"
    }

    private static func isRain(_ key: String) -> Bool {
        key.contains("rain") || key.contains("drizzle") || key.contains("shower")
    }

    private static func isFog(_ key: String) -> Bool {
        key.contains("fog") || key == "haze" || key == "smoky" || key.contains("dust")
    }

    private static func isCloudy(_ key: String) -> Bool {
        key.contains("cloud") || key == "breezy" || key == "windy"
    }

    private static func isClear(_ key: String) -> Bool {
        key == "clear" || key == "mostlyclear" || key == "hot" || key == "frigid"
    }
}
