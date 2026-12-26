import SwiftUI

/// Burn It All's full-screen effect: GPU fire with turbulent flames, a jagged charred burn edge that consumes the
/// page, smoke, embers, and a glow on the Zalla mark before a fresh tab. Drawn with a Metal shader up to 120 frames
/// a second. With Reduce Motion, or with the effect switched off in Settings, it is a quick fade.
/// The timing lives in BurnFire.swift. This view only draws. The wipe and the reset to a fresh tab happen in BrowserStore
/// whether or not this ever appears.
struct BurnOverlay: View {
    let plan: BurnEffectPlan

    var body: some View {
        // The clock comes from the plan's start time, not from view state, so rebuilding this view
        // (for example when the tabs go away behind it) can never replay the fire.
        TimelineView(.animation(minimumInterval: 1.0 / 120.0)) { timeline in
            let t = BurnFire.progress(startedAt: plan.startedAt, now: timeline.date, duration: plan.duration)
            ZStack {
                switch plan.style {
                case .fire:
                    if t >= 1 {
                        Color.black.ignoresSafeArea()
                    } else {
                        FireScene(t: t, duration: plan.duration)
                    }
                    burnFinish(t: t)
                case .fade:
                    Color(uiColor: .systemBackground)
                        .opacity(0.96 * BurnFire.smooth(t))
                        .ignoresSafeArea()
                    clearingLabel(light: false)
                        .opacity(t >= 1 ? 1 : 0)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(BurnCopy.overlayAccessibility)
    }

    @ViewBuilder
    private func burnFinish(t: Double) -> some View {
        ZStack {
            clearingLabel(light: true)
                .opacity(BurnFire.labelOpacity(at: t) * (1 - BurnFire.logoOpacity(at: t)))
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(red: 1.0, green: 0.55, blue: 0.16).opacity(0.55),
                                Color(red: 1.0, green: 0.28, blue: 0.05).opacity(0.12),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 4,
                            endRadius: 78
                        )
                    )
                    .frame(width: 156, height: 156)
                    .opacity(BurnFire.logoGlow(at: t))
                VStack(spacing: 10) {
                    Image("ZallaMark")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 54, height: 54)
                        .foregroundStyle(.white)
                    Text("Zalla")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.92))
                }
                .opacity(BurnFire.logoOpacity(at: t))
            }
        }
        .allowsHitTesting(false)
    }

    private func clearingLabel(light: Bool) -> some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
                .tint(light ? Color.white : Color.secondary)
            Text("Clearing browsing data...")
                .font(.subheadline)
                .foregroundStyle(light ? Color.white.opacity(0.85) : Color.secondary)
        }
        .padding(32)
    }
}

/// One frame of the GPU fire: the live page stays visible above a jagged burn edge until the fire consumes it.
private struct FireScene: View {
    let t: Double
    let duration: Double

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let time = Float(t * duration)
            let intensity = Float(BurnFire.intensity(at: t))
            let burnFront = Float(BurnFire.burnFront(at: t))
            let smoke = Float(BurnFire.smoke(at: t))
            let settle = Float(BurnFire.settle(at: t))
            let shimmer = Float(BurnFire.shimmer(at: t))
            Rectangle()
                .fill(Color.black)
                .colorEffect(
                    ShaderLibrary.zallaBurnFire(
                        .float2(Float(size.width), Float(size.height)),
                        .float(time),
                        .float(Float(t)),
                        .float(intensity),
                        .float(burnFront),
                        .float(smoke),
                        .float(settle)
                    )
                )
                .distortionEffect(
                    ShaderLibrary.zallaHeatShimmer(
                        .float2(Float(size.width), Float(size.height)),
                        .float(time),
                        .float(shimmer)
                    ),
                    maxSampleOffset: CGSize(width: 10, height: 8)
                )
        }
        .ignoresSafeArea()
        .background(Color.clear)
        // Keep taps from reaching the page while the fire is running, even where the shader is transparent.
        .overlay {
            Color.black.opacity(0.001)
                .ignoresSafeArea()
        }
        .allowsHitTesting(true)
    }
}
