import XCTest
@testable import Zalla

final class HomeClockWeatherTests: XCTestCase {
    private func scratch(_ name: String) -> UserDefaults {
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    func testSnowRainCloudsAndClearNightMapToEffects() {
        XCTAssertEqual(HomeWeatherEffects.layers(condition: "snow", isDaylight: true), [.snow, .clouds])
        XCTAssertEqual(HomeWeatherEffects.layers(condition: "Heavy Rain", isDaylight: true), [.rain, .clouds])
        XCTAssertEqual(HomeWeatherEffects.layers(condition: "partlyCloudy", isDaylight: true), [.clouds, .sun])
        XCTAssertEqual(HomeWeatherEffects.layers(condition: "clear", isDaylight: true), [.sun])
        XCTAssertEqual(HomeWeatherEffects.layers(condition: "clear", isDaylight: false), [.stars])
        XCTAssertEqual(HomeWeatherEffects.layers(condition: "mostlyClear", isDaylight: false), [.stars])
        XCTAssertTrue(HomeWeatherEffects.layers(condition: "thunderstorms", isDaylight: true).contains(.thunder))
        XCTAssertTrue(HomeWeatherEffects.layers(condition: "foggy", isDaylight: true).contains(.fog))
        XCTAssertEqual(HomeWeatherEffects.layers(condition: "blizzard", isDaylight: false).first, .snow)
        XCTAssertLessThanOrEqual(HomeWeatherEffects.particleCount(for: .snow), 12)
        XCTAssertLessThanOrEqual(HomeWeatherEffects.particleCount(for: .rain), 10)
    }

    func testUnitsFollowChoiceAndLocale() {
        let us = Locale(identifier: "en_US")
        let france = Locale(identifier: "fr_FR")
        XCTAssertEqual(HomeWeatherUnits.resolved(.auto, locale: us), .fahrenheit)
        XCTAssertEqual(HomeWeatherUnits.resolved(.auto, locale: france), .celsius)
        XCTAssertEqual(HomeWeatherUnits.resolved(.celsius, locale: us), .celsius)
        XCTAssertEqual(HomeWeatherUnits.resolved(.fahrenheit, locale: france), .fahrenheit)
        XCTAssertEqual(HomeWeatherUnits.format(celsius: 0, units: .celsius, locale: us), "0")
        XCTAssertEqual(HomeWeatherUnits.format(celsius: 0, units: .fahrenheit, locale: us), "32")
        XCTAssertEqual(HomeWeatherUnits.format(celsius: 100, units: .fahrenheit, locale: us), "212")
        XCTAssertEqual(HomeWeatherUnits.unitSymbol(.auto, locale: us), "°F")
        XCTAssertEqual(HomeWeatherUnits.unitSymbol(.auto, locale: france), "°C")
    }

    func testClockFormattingHonorsStyleChoices() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 15, minute: 4, second: 9))!
        let zone = TimeZone(secondsFromGMT: 0)!
        let locale = Locale(identifier: "en_US")

        let twelve = HomeClockFormat.digital(date: date, hour24: false, seconds: false, timeZone: zone, locale: locale)
        XCTAssertTrue(twelve.contains("3:04"), twelve)
        XCTAssertTrue(twelve.localizedCaseInsensitiveContains("PM"), twelve)
        XCTAssertEqual(
            HomeClockFormat.digital(date: date, hour24: true, seconds: false, timeZone: zone, locale: locale),
            "15:04"
        )
        XCTAssertEqual(
            HomeClockFormat.digital(date: date, hour24: true, seconds: true, timeZone: zone, locale: locale),
            "15:04:09"
        )
        let twelveSeconds = HomeClockFormat.digital(date: date, hour24: false, seconds: true, timeZone: zone, locale: locale)
        XCTAssertTrue(twelveSeconds.contains("3:04:09"), twelveSeconds)
        XCTAssertTrue(twelveSeconds.localizedCaseInsensitiveContains("PM"), twelveSeconds)
        let day = HomeClockFormat.dateLine(date: date, timeZone: zone, locale: locale)
        XCTAssertTrue(day.contains("26"), day)
        XCTAssertTrue(day.localizedCaseInsensitiveContains("sat") || day.contains("December") || day.contains("Dec"), day)
        XCTAssertEqual(HomeClockFormat.hourAngle(date: date, timeZone: zone), 92.075, accuracy: 0.01)
        XCTAssertEqual(HomeClockFormat.minuteAngle(date: date, timeZone: zone), 24.9, accuracy: 0.01)
        XCTAssertEqual(HomeClockFormat.secondAngle(date: date, timeZone: zone), 54, accuracy: 0.01)
        XCTAssertEqual(HomeClockFormat.tickInterval(showSeconds: true, style: .digital), 1)
        XCTAssertGreaterThan(HomeClockFormat.tickInterval(showSeconds: false, style: .digital), 1)
    }

    func testClockAndWeatherSettingsRoundTrip() {
        let defaults = scratch("HomeClockWeatherTests.settings")
        XCTAssertTrue(HomeClock.isEnabled(in: defaults))
        XCTAssertEqual(HomeClock.load(from: defaults), .defaults)

        var clock = HomeClock.Settings.defaults
        clock.style = .analog
        clock.hour24 = true
        clock.showSeconds = true
        clock.showDate = false
        clock.worldOn = true
        clock.worldCity = "Tokyo"
        clock.worldZoneID = "Asia/Tokyo"
        HomeClock.save(clock, in: defaults)
        HomeClock.setEnabled(false, in: defaults)
        XCTAssertFalse(HomeClock.isEnabled(in: defaults))
        XCTAssertEqual(HomeClock.load(from: defaults), clock)
        XCTAssertEqual(HomeClock.load(from: defaults).worldTimeZone?.identifier, "Asia/Tokyo")

        var weather = HomeWeatherSettings.Snapshot.defaults
        weather.locationMode = .city
        weather.city = "Duluth"
        weather.latitude = 46.7867
        weather.longitude = -92.1005
        weather.units = .celsius
        weather.showHourly = false
        weather.showHighLow = true
        weather.showFeelsLike = false
        HomeWeatherSettings.save(weather, in: defaults)
        let loaded = HomeWeatherSettings.load(from: defaults)
        XCTAssertEqual(loaded.locationMode, .city)
        XCTAssertEqual(loaded.city, "Duluth")
        XCTAssertEqual(loaded.latitude ?? 0, 46.7867, accuracy: 0.0001)
        XCTAssertEqual(loaded.longitude ?? 0, -92.1005, accuracy: 0.0001)
        XCTAssertEqual(loaded.units, .celsius)
        XCTAssertFalse(loaded.showHourly)
        XCTAssertTrue(loaded.showHighLow)
        XCTAssertFalse(loaded.showFeelsLike)
        XCTAssertTrue(loaded.hasCityCoordinate)

        HomeClock.resetToDefaults(in: defaults)
        HomeWeatherSettings.resetToDefaults(in: defaults)
        XCTAssertTrue(HomeClock.isEnabled(in: defaults))
        XCTAssertEqual(HomeClock.load(from: defaults), .defaults)
        XCTAssertEqual(HomeWeatherSettings.load(from: defaults), .defaults)
    }

    func testWeatherCopyAndSettingsStayFreeOfDashes() {
        XCTAssertFalse(HomeWeatherCopy.all.contains { $0.contains("\u{2014}") })
        XCTAssertTrue(HomeWeatherCopy.needsCity.contains("Weather"))
        XCTAssertEqual(SettingsRowID.weatherWidget.title, "Weather")
        XCTAssertEqual(SettingsRowID.weatherWidget.kind, .link)
        XCTAssertTrue(SettingsRowID.weatherWidget.storageKeys.contains("homeWeatherUnits"))
        XCTAssertTrue(SettingsRowID.homeWidgets.storageKeys.contains("homeClockStyle"))
        XCTAssertEqual(HomeWeatherPreview.snapshot(kind: "snow")?.conditionKey, "snow")
        XCTAssertEqual(HomeWeatherPreview.snapshot(kind: "sunny")?.conditionKey, "clear")
        XCTAssertEqual(HomeWeatherPreview.snapshot(kind: "sunny")?.isDaylight, true)
        XCTAssertEqual(HomeWeatherPreview.snapshot(kind: "rain")?.conditionKey, "rain")
        var city = HomeWeatherSettings.Snapshot.defaults
        city.locationMode = .city
        city.city = "Duluth"
        XCTAssertEqual(HomeWeatherPlace.displayName(settings: city, resolved: "Nearby"), "Duluth")
        XCTAssertEqual(HomeWeatherPlace.displayName(settings: .defaults, resolved: "Superior"), "Superior")
        XCTAssertEqual(HomeWeatherPlace.displayName(settings: .defaults, resolved: nil), "Current location")
        XCTAssertEqual(HomeWeatherPlace.name(locality: "Duluth", subAdministrativeArea: nil, administrativeArea: "MN"), "Duluth")
        XCTAssertEqual(HomeWeatherPlace.name(locality: nil, subAdministrativeArea: nil, administrativeArea: nil), "Current location")
        XCTAssertEqual(HomeWeatherPreview.snapshot(kind: "clearNight")?.isDaylight, false)
        XCTAssertEqual(HomeWeather.displayCondition("mostlyClear"), "Mostly Clear")
        XCTAssertEqual(Changelog.releases.first?.version, "1.0.2")
    }

    func testConditionMapsToWeatherCardStyle() {
        let sunny = HomeWeatherStyles.style(condition: "clear", isDaylight: true)
        XCTAssertEqual(sunny.look, .sunny)
        XCTAssertEqual(sunny.title, "Sunny")
        XCTAssertEqual(sunny.illustration, .sun)
        XCTAssertEqual(sunny.look.gradientStart, HomeWeatherLook.sunny.gradientStart)

        let night = HomeWeatherStyles.style(condition: "clear", isDaylight: false)
        XCTAssertEqual(night.look, .night)
        XCTAssertEqual(night.title, "Clear Night")
        XCTAssertEqual(night.illustration, .moon)

        let cloudyNight = HomeWeatherStyles.style(condition: "partlyCloudy", isDaylight: false)
        XCTAssertEqual(cloudyNight.look, .night)
        XCTAssertEqual(cloudyNight.title, "Cloudy Night")
        XCTAssertEqual(cloudyNight.illustration, .cloudyNight)

        let rain = HomeWeatherStyles.style(condition: "Heavy Rain", isDaylight: true)
        XCTAssertEqual(rain.look, .rain)
        XCTAssertEqual(rain.illustration, .rain)

        let storm = HomeWeatherStyles.style(condition: "thunderstorms", isDaylight: false)
        XCTAssertEqual(storm.look, .rain)

        let snow = HomeWeatherStyles.style(condition: "snow", isDaylight: true)
        XCTAssertEqual(snow.look, .snow)
        XCTAssertEqual(snow.illustration, .snow)

        let fog = HomeWeatherStyles.style(condition: "foggy", isDaylight: true)
        XCTAssertEqual(fog.look, .fog)
        XCTAssertEqual(fog.illustration, .fog)

        let overcast = HomeWeatherStyles.style(condition: "cloudy", isDaylight: true)
        XCTAssertEqual(overcast.look, .overcast)
        XCTAssertEqual(overcast.illustration, .overcast)

        XCTAssertEqual(HomeWeatherStyles.look(for: "blizzard", isDaylight: false), .snow)
        XCTAssertEqual(HomeWeatherLook.sunny.gradientEnd.blue, 0.99, accuracy: 0.001)
        XCTAssertGreaterThan(HomeWeatherLook.night.gradientEnd.red, HomeWeatherLook.night.gradientStart.red)
        XCTAssertLessThan(HomeWeatherLook.snow.gradientEnd.red, 0.7)
        XCTAssertLessThan(HomeWeatherLook.fog.gradientEnd.blue, 0.8)

        let redSunny = HomeWidgetChrome.weatherPalette(look: .sunny, primaryHex: ZallaThemeID.zallaRed.primaryHex)
        let spaceSunny = HomeWidgetChrome.weatherPalette(look: .sunny, primaryHex: ZallaThemeID.space.primaryHex)
        XCTAssertNotEqual(redSunny.start, spaceSunny.start)
        XCTAssertGreaterThanOrEqual(redSunny.start.contrastAgainstWhite, HomeWidgetChrome.whiteContrastMinimum)
        XCTAssertGreaterThanOrEqual(spaceSunny.end.contrastAgainstWhite, HomeWidgetChrome.whiteContrastMinimum)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 15))!
        let line = HomeWeatherStyles.cardDate(date, locale: Locale(identifier: "en_US"), timeZone: TimeZone(secondsFromGMT: 0)!)
        XCTAssertTrue(line.contains("Saturday"), line)
        XCTAssertTrue(line.contains("December"), line)
        XCTAssertTrue(line.contains("26"), line)
        XCTAssertFalse(line.contains("\u{2014}"))
        XCTAssertFalse(sunny.title.contains("\u{2014}"))
    }
}
