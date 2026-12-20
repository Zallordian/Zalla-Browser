import SwiftUI

/// The Winter Holidays scene: snow, string lights, and a warm glow.
/// The new tab keeps it moving. Reduce Motion draws one still frame. The refresh plays the same scene as a short burst.
enum HolidayArt {
    static func drawLoop(_ context: inout GraphicsContext, size: CGSize, time: Double) {
        draw(&context, size: size, time: time, burst: nil)
    }

    static func drawBurst(_ context: inout GraphicsContext, size: CGSize, progress: Double) {
        let t = TransitionCurve.clamp(progress)
        draw(&context, size: size, time: t * 2.2, burst: t)
    }

    private static let bulbColors: [Color] = [
        Color(red: 1.0, green: 0.82, blue: 0.38),
        Color(red: 0.92, green: 0.18, blue: 0.24),
        Color(red: 0.22, green: 0.74, blue: 0.40),
        Color(red: 0.55, green: 0.84, blue: 1.0)
    ]

    private static func draw(_ context: inout GraphicsContext, size: CGSize, time: Double, burst: Double?) {
        let width = Double(size.width)
        let height = Double(size.height)
        let fade = burst.map { TransitionCurve.smooth(min($0 / 0.12, 1)) * TransitionCurve.smooth(min((1 - $0) / 0.22, 1)) } ?? 1
        guard fade > 0.01 else { return }

        let glow = (burst == nil ? 0.55 : 0.35 + 0.65 * sin(time * 3.2)) * fade
        context.fill(
            Path(ellipseIn: CGRect(x: width * 0.15, y: -width * 0.25, width: width * 0.7, height: width * 0.55)),
            with: .radialGradient(
                Gradient(colors: [
                    Color(red: 1.0, green: 0.78, blue: 0.35).opacity(0.42 * glow),
                    Color(red: 0.85, green: 0.2, blue: 0.25).opacity(0.12 * glow),
                    .clear
                ]),
                center: CGPoint(x: width * 0.5, y: width * 0.02),
                startRadius: 0,
                endRadius: width * 0.42
            )
        )

        for index in 0..<9 {
            let seed = Double(index)
            let drift = burst == nil ? time * (0.012 + seed * 0.002) : (burst ?? 0) * 0.15
            let x = width * ((0.08 + seed * 0.1 + drift).truncatingRemainder(dividingBy: 1.05) - 0.02)
            let y = height * (0.12 + (seed * 0.07).truncatingRemainder(dividingBy: 0.7))
            let radius = width * (0.045 + (seed.truncatingRemainder(dividingBy: 3)) * 0.012)
            let color = bulbColors[index % bulbColors.count]
            context.fill(
                Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                with: .radialGradient(
                    Gradient(colors: [color.opacity(0.28 * fade), .clear]),
                    center: CGPoint(x: x, y: y),
                    startRadius: 0,
                    endRadius: radius
                )
            )
        }

        var wire = Path()
        let bulbs = 16
        for index in 0..<bulbs {
            let u = Double(index) / Double(bulbs - 1)
            let x = width * (0.02 + 0.96 * u)
            let sag = height * (0.045 + 0.03 * sin(u * .pi * 2.2))
            let point = CGPoint(x: x, y: sag)
            if index == 0 { wire.move(to: point) } else { wire.addLine(to: point) }
        }
        context.stroke(wire, with: .color(Color(red: 0.15, green: 0.32, blue: 0.2).opacity(0.85 * fade)), lineWidth: 1.5)

        for index in 0..<bulbs {
            let u = Double(index) / Double(bulbs - 1)
            let x = width * (0.02 + 0.96 * u)
            let y = height * (0.045 + 0.03 * sin(u * .pi * 2.2))
            let twinkle = 0.45 + 0.55 * (0.5 + 0.5 * sin(time * 4.5 + Double(index) * 0.9))
            let color = bulbColors[index % bulbColors.count]
            let halo = width * 0.028 * (0.75 + 0.35 * twinkle)
            context.fill(
                Path(ellipseIn: CGRect(x: x - halo, y: y - halo, width: halo * 2, height: halo * 2)),
                with: .radialGradient(
                    Gradient(colors: [color.opacity(0.55 * twinkle * fade), .clear]),
                    center: CGPoint(x: x, y: y),
                    startRadius: 0,
                    endRadius: halo
                )
            )
            let core = max(2.5, width * 0.008)
            context.fill(
                Path(ellipseIn: CGRect(x: x - core, y: y - core, width: core * 2, height: core * 2)),
                with: .color(color.opacity(fade))
            )
        }

        for index in 0..<72 {
            let seed = flake(index)
            let depth = seed.tone
            let speed = 0.045 + (1 - depth) * 0.06
            let sway = sin(time * (0.8 + depth) + seed.spin) * (0.012 + depth * 0.01)
            let xFraction: Double
            let yFraction: Double
            if let burst {
                xFraction = seed.x + seed.drift * burst + sway
                yFraction = -0.08 + (0.55 + 0.7 * (1 - depth)) * burst
            } else {
                let travel = (seed.y + time * speed).truncatingRemainder(dividingBy: 1.15)
                xFraction = seed.x + sway
                yFraction = travel - 0.05
            }
            let alpha = fade * (0.28 + 0.62 * (1 - depth * 0.45))
            let radius = width * (0.004 + (1 - depth) * 0.011)
            var dot = context
            dot.opacity = alpha
            dot.fill(
                Path(ellipseIn: CGRect(
                    x: xFraction * width - radius,
                    y: yFraction * height - radius,
                    width: radius * 2,
                    height: radius * 2
                )),
                with: .color(.white)
            )
        }

        for index in 0..<10 {
            let spark = 0.5 + 0.5 * sin(time * 6 + Double(index) * 1.7)
            guard spark > 0.62 || burst != nil else { continue }
            let x = width * (0.12 + Double(index) * 0.08)
            let y = height * (0.18 + Double(index % 4) * 0.12)
            let arm = width * 0.012 * (burst == nil ? spark : (burst ?? 0))
            var star = Path()
            star.move(to: CGPoint(x: x - arm, y: y))
            star.addLine(to: CGPoint(x: x + arm, y: y))
            star.move(to: CGPoint(x: x, y: y - arm))
            star.addLine(to: CGPoint(x: x, y: y + arm))
            context.stroke(star, with: .color(Color(red: 1, green: 0.95, blue: 0.75).opacity(fade * spark)), lineWidth: 1.4)
        }
    }

    private static func flake(_ index: Int) -> SeasonalFlair.Particle {
        var generator = SeededGenerator(seed: UInt64(index) &* 0x9E3779B97F4A7C15 &+ 41)
        return SeasonalFlair.Particle(
            x: Double.random(in: 0...1, using: &generator),
            y: Double.random(in: 0...1, using: &generator),
            size: Double.random(in: 0.2...1, using: &generator),
            delay: 0,
            drift: Double.random(in: -0.08...0.08, using: &generator),
            spin: Double.random(in: 0...6, using: &generator),
            tone: Double.random(in: 0...1, using: &generator)
        )
    }
}

/// Snow and lights behind the new tab while Winter Holidays is on. It does not take taps.
struct HolidayBackdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                Canvas { context, size in
                    HolidayArt.drawLoop(&context, size: size, time: 0.4)
                }
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
                    Canvas { context, size in
                        HolidayArt.drawLoop(&context, size: size, time: timeline.date.timeIntervalSinceReferenceDate)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
