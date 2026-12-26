import Foundation
import SwiftUI

/// Visual layers for the Weather widget. Mapped from the WeatherKit condition and daylight.
enum HomeWeatherEffect: String, Equatable, CaseIterable {
    case clouds
    case snow
    case rain
    case sun
    case stars
    case fog
    case thunder
}

enum HomeWeatherEffects {
    /// Normalize WeatherKit names such as "mostlyClear" or "Heavy Rain".
    static func normalized(_ raw: String) -> String {
        raw.lowercased()
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
    }

    /// Tasteful layers for a condition. Night clear skies get stars. Day clear skies get a sun glow.
    static func layers(condition raw: String, isDaylight: Bool) -> [HomeWeatherEffect] {
        let key = normalized(raw)
        var layers: [HomeWeatherEffect] = []

        if isThunder(key) {
            layers.append(.thunder)
            layers.append(.rain)
            layers.append(.clouds)
        } else if isSnow(key) {
            layers.append(.snow)
            layers.append(.clouds)
        } else if isRain(key) {
            layers.append(.rain)
            if key.contains("sunshower") || key == "sunshowers" {
                layers.append(.sun)
            } else {
                layers.append(.clouds)
            }
        } else if isFog(key) {
            layers.append(.fog)
        } else if isCloudy(key) {
            layers.append(.clouds)
            if isDaylight, key == "partlycloudy" || key == "mostlyclear" {
                layers.append(.sun)
            }
        }

        if isClear(key) || key == "hot" || key == "frigid" {
            if isDaylight {
                if !layers.contains(.sun) { layers.append(.sun) }
            } else if !layers.contains(.stars) {
                layers.append(.stars)
            }
        }

        if layers.isEmpty {
            if isDaylight {
                layers.append(.sun)
            } else {
                layers.append(.stars)
            }
        }
        return layers
    }

    static func particleCount(for effect: HomeWeatherEffect) -> Int {
        switch effect {
        case .clouds: return 3
        case .snow: return 12
        case .rain: return 10
        case .stars: return 10
        case .fog: return 2
        case .sun, .thunder: return 1
        }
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

/// Soft condition art behind the weather text. Low particle counts, paused when offscreen.
struct HomeWeatherEffectCanvas: View {
    let layers: [HomeWeatherEffect]
    let tint: Color
    var isActive: Bool = true
    var reduceMotion: Bool = false

    var body: some View {
        Group {
            if reduceMotion || !isActive {
                canvas(at: 0)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: false)) { context in
                    canvas(at: context.date.timeIntervalSinceReferenceDate)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func canvas(at time: TimeInterval) -> some View {
        Canvas { context, size in
            for layer in layers {
                draw(layer, in: &context, size: size, time: time, animated: !reduceMotion && isActive)
            }
        }
    }

    private func draw(
        _ layer: HomeWeatherEffect,
        in context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        animated: Bool
    ) {
        switch layer {
        case .clouds:
            drawClouds(in: &context, size: size, time: animated ? time : 0)
        case .snow:
            drawSnow(in: &context, size: size, time: animated ? time : 0)
        case .rain:
            drawRain(in: &context, size: size, time: animated ? time : 0)
        case .sun:
            drawSun(in: &context, size: size, time: animated ? time : 0)
        case .stars:
            drawStars(in: &context, size: size, time: animated ? time : 0)
        case .fog:
            drawFog(in: &context, size: size, time: animated ? time : 0)
        case .thunder:
            drawThunder(in: &context, size: size, time: animated ? time : 0)
        }
    }

    private func drawClouds(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let count = HomeWeatherEffects.particleCount(for: .clouds)
        for index in 0..<count {
            let drift = CGFloat((time * (8 + Double(index) * 3)).truncatingRemainder(dividingBy: Double(size.width + 80)))
            let x = drift - 40 + CGFloat(index) * 18
            let y = 18 + CGFloat(index) * 16
            var cloud = Path()
            cloud.addEllipse(in: CGRect(x: x, y: y, width: 54, height: 22))
            cloud.addEllipse(in: CGRect(x: x + 16, y: y - 10, width: 36, height: 24))
            context.fill(cloud, with: .color(Color.white.opacity(0.16)))
        }
    }

    private func drawSnow(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let count = HomeWeatherEffects.particleCount(for: .snow)
        for index in 0..<count {
            let seed = Double(index) * 17.3
            let x = CGFloat((seed * 13).truncatingRemainder(dividingBy: Double(max(size.width, 1))))
            let fall = (time * (18 + Double(index % 4) * 6) + seed * 9)
                .truncatingRemainder(dividingBy: Double(size.height + 12))
            let y = CGFloat(fall) - 6
            let flake = Path(ellipseIn: CGRect(x: x, y: y, width: 3.2, height: 3.2))
            context.fill(flake, with: .color(Color.white.opacity(0.55)))
        }
    }

    private func drawRain(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let count = HomeWeatherEffects.particleCount(for: .rain)
        for index in 0..<count {
            let seed = Double(index) * 11.7
            let x = CGFloat((seed * 19).truncatingRemainder(dividingBy: Double(max(size.width, 1))))
            let fall = (time * (70 + Double(index % 3) * 12) + seed * 8)
                .truncatingRemainder(dividingBy: Double(size.height + 20))
            var streak = Path()
            streak.move(to: CGPoint(x: x, y: CGFloat(fall)))
            streak.addLine(to: CGPoint(x: x + 2, y: CGFloat(fall) + 10))
            context.stroke(streak, with: .color(Color.white.opacity(0.38)), lineWidth: 1.1)
        }
    }

    private func drawSun(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let pulse = 0.18 + 0.04 * sin(time * 0.7)
        let center = CGPoint(x: size.width * 0.82, y: size.height * 0.22)
        let glow = Path(ellipseIn: CGRect(x: center.x - 46, y: center.y - 46, width: 92, height: 92))
        context.fill(glow, with: .color(Color.yellow.opacity(pulse)))
        let core = Path(ellipseIn: CGRect(x: center.x - 16, y: center.y - 16, width: 32, height: 32))
        context.fill(core, with: .color(Color.orange.opacity(0.16)))
    }

    private func drawStars(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let count = HomeWeatherEffects.particleCount(for: .stars)
        for index in 0..<count {
            let seed = Double(index) * 23.1
            let x = CGFloat((seed * 9).truncatingRemainder(dividingBy: Double(max(size.width, 1))))
            let y = CGFloat((seed * 5).truncatingRemainder(dividingBy: Double(max(size.height * 0.55, 1))))
            let twinkle = 0.25 + 0.35 * abs(sin(time * 0.8 + seed))
            let star = Path(ellipseIn: CGRect(x: x, y: y, width: 2.2, height: 2.2))
            context.fill(star, with: .color(Color.white.opacity(twinkle)))
        }
        let wash = Path(CGRect(origin: .zero, size: size))
        context.fill(wash, with: .color(Color.indigo.opacity(0.08)))
    }

    private func drawFog(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        for index in 0..<HomeWeatherEffects.particleCount(for: .fog) {
            let drift = CGFloat(sin(time * 0.25 + Double(index)) * 12)
            let y = size.height * (0.35 + CGFloat(index) * 0.22)
            let band = Path(roundedRect: CGRect(x: -20 + drift, y: y, width: size.width + 40, height: 18), cornerRadius: 9)
            context.fill(band, with: .color(Color.white.opacity(0.14)))
        }
    }

    private func drawThunder(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let cycle = time.truncatingRemainder(dividingBy: 5.4)
        let flash = cycle < 0.12 || (cycle > 0.22 && cycle < 0.3)
        if flash {
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color.white.opacity(0.16)))
        }
    }
}
