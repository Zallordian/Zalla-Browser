import SwiftUI

extension Color {
    init(_ rgb: HomeWeatherRGB) {
        self.init(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}

/// Soft 3D condition art drawn with shapes and gradients. Cropped by the card edge.
struct HomeWeatherIllustrationView: View {
    let kind: HomeWeatherIllustration
    var reduceMotion: Bool = false
    var isActive: Bool = true

    var body: some View {
        Group {
            if reduceMotion || !isActive {
                art(at: 0)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: false)) { context in
                    art(at: context.date.timeIntervalSinceReferenceDate)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func art(at time: TimeInterval) -> some View {
        switch kind {
        case .sun:
            sunArt(pulse: reduceMotion ? 0 : 0.04 * sin(time * 0.7))
        case .moon:
            moonArt(twinkle: reduceMotion ? 0.7 : 0.45 + 0.35 * abs(sin(time * 0.8)))
        case .cloudyNight:
            cloudyNightArt(twinkle: reduceMotion ? 0.7 : 0.45 + 0.35 * abs(sin(time * 0.8)))
        case .rain:
            rainArt()
        case .snow:
            snowArt()
        case .fog:
            fogArt()
        case .overcast:
            overcastArt()
        }
    }

    private func sunArt(pulse: Double) -> some View {
        ZStack {
            ForEach(0..<3, id: \.self) { ring in
                Circle()
                    .stroke(Color.white.opacity(0.18 - Double(ring) * 0.04), lineWidth: 10)
                    .frame(width: 118 + CGFloat(ring) * 28, height: 118 + CGFloat(ring) * 28)
            }
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 1.0, green: 0.96, blue: 0.62),
                            Color(red: 1.0, green: 0.78, blue: 0.22),
                            Color(red: 0.98, green: 0.58, blue: 0.12)
                        ],
                        center: .topLeading,
                        startRadius: 4,
                        endRadius: 70
                    )
                )
                .frame(width: 92, height: 92)
                .shadow(color: Color.yellow.opacity(0.55 + pulse), radius: 18, y: 2)
            Circle()
                .fill(Color.white.opacity(0.35))
                .frame(width: 28, height: 18)
                .blur(radius: 4)
                .offset(x: -16, y: -18)
        }
        .offset(x: 28, y: -8)
    }

    private func moonArt(twinkle: Double) -> some View {
        ZStack {
            starDot(x: -46, y: -28, opacity: twinkle)
            starDot(x: -18, y: -48, opacity: twinkle * 0.8)
            starDot(x: 22, y: -36, opacity: twinkle * 0.65)
            crescentMoon
                .offset(x: 18, y: -10)
        }
    }

    private func cloudyNightArt(twinkle: Double) -> some View {
        ZStack {
            starDot(x: -52, y: -18, opacity: twinkle)
            starDot(x: -28, y: -42, opacity: twinkle * 0.75)
            starDot(x: 8, y: -50, opacity: twinkle * 0.6)
            crescentMoon
                .scaleEffect(0.78)
                .offset(x: 36, y: -34)
            weatherCloud(
                top: Color(red: 0.96, green: 0.90, blue: 0.98),
                bottom: Color(red: 0.78, green: 0.70, blue: 0.92)
            )
            .offset(x: 10, y: 16)
        }
    }

    private func rainArt() -> some View {
        ZStack {
            weatherCloud(
                top: Color.white.opacity(0.96),
                bottom: Color(red: 0.78, green: 0.92, blue: 0.86)
            )
            .offset(x: 8, y: -18)
            rainStreaks
                .offset(x: 6, y: 28)
            lightningBolt
                .offset(x: 10, y: 30)
        }
    }

    private func snowArt() -> some View {
        ZStack {
            weatherCloud(
                top: Color.white,
                bottom: Color(red: 0.82, green: 0.88, blue: 0.98)
            )
            .offset(x: 6, y: -16)
            snowflake(size: 16).offset(x: -18, y: 28)
            snowflake(size: 12).offset(x: 8, y: 40)
            snowflake(size: 18).offset(x: 30, y: 24)
            snowflake(size: 10).offset(x: 46, y: 42)
        }
    }

    private func fogArt() -> some View {
        VStack(spacing: 10) {
            fogBand(width: 120, opacity: 0.55)
            fogBand(width: 96, opacity: 0.42)
            fogBand(width: 132, opacity: 0.34)
        }
        .offset(x: 16, y: 6)
    }

    private func overcastArt() -> some View {
        ZStack {
            weatherCloud(
                top: Color.white.opacity(0.92),
                bottom: Color(red: 0.78, green: 0.84, blue: 0.90)
            )
            .scaleEffect(0.86)
            .offset(x: -8, y: -18)
            weatherCloud(
                top: Color.white,
                bottom: Color(red: 0.70, green: 0.78, blue: 0.86)
            )
            .offset(x: 18, y: 14)
        }
    }

    private var crescentMoon: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [
                        Color(red: 1.0, green: 0.96, blue: 0.72),
                        Color(red: 0.98, green: 0.78, blue: 0.28)
                    ],
                    center: .topLeading,
                    startRadius: 2,
                    endRadius: 40
                )
            )
            .frame(width: 54, height: 54)
            .mask(
                Circle()
                    .overlay(
                        Circle()
                            .offset(x: 16, y: -4)
                            .blendMode(.destinationOut)
                    )
                    .compositingGroup()
            )
            .shadow(color: Color.yellow.opacity(0.45), radius: 10)
    }

    private func weatherCloud(top: Color, bottom: Color) -> some View {
        let fill = LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom)
        return ZStack {
            Ellipse().fill(fill).frame(width: 86, height: 40).offset(y: 12)
            Ellipse().fill(fill).frame(width: 48, height: 48).offset(x: -18, y: 0)
            Ellipse().fill(fill).frame(width: 58, height: 54).offset(x: 16, y: -6)
        }
        .shadow(color: Color.black.opacity(0.14), radius: 8, y: 5)
    }

    private var rainStreaks: some View {
        HStack(spacing: 8) {
            ForEach(0..<5, id: \.self) { index in
                Capsule()
                    .fill(Color.white.opacity(0.55 - Double(index % 2) * 0.12))
                    .frame(width: 3, height: CGFloat(16 + (index % 3) * 4))
                    .rotationEffect(.degrees(18))
            }
        }
    }

    private var lightningBolt: some View {
        Path { path in
            path.move(to: CGPoint(x: 18, y: 0))
            path.addLine(to: CGPoint(x: 6, y: 18))
            path.addLine(to: CGPoint(x: 16, y: 18))
            path.addLine(to: CGPoint(x: 4, y: 40))
            path.addLine(to: CGPoint(x: 22, y: 16))
            path.addLine(to: CGPoint(x: 12, y: 16))
            path.closeSubpath()
        }
        .fill(
            LinearGradient(
                colors: [Color(red: 1.0, green: 0.92, blue: 0.35), Color(red: 0.98, green: 0.72, blue: 0.12)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .frame(width: 28, height: 42)
        .shadow(color: Color.yellow.opacity(0.55), radius: 6)
    }

    private func snowflake(size: CGFloat) -> some View {
        Image(systemName: "snowflake")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(Color.white.opacity(0.92))
            .shadow(color: Color.white.opacity(0.4), radius: 3)
    }

    private func fogBand(width: CGFloat, opacity: Double) -> some View {
        Capsule()
            .fill(Color.white.opacity(opacity))
            .frame(width: width, height: 16)
            .blur(radius: 1.2)
    }

    private func starDot(x: CGFloat, y: CGFloat, opacity: Double) -> some View {
        Circle()
            .fill(Color.white.opacity(opacity))
            .frame(width: 4, height: 4)
            .offset(x: x, y: y)
    }
}
