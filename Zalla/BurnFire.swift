import Foundation

/// The phases of the Burn It All fire effect, as fractions of its total time (0 at the start, 1 at the end).
/// Fire ignites at the bottom, a jagged burn edge sweeps up and consumes the page, then embers and the Zalla mark settle.
/// Everything here is plain math, so the timing can be tested without drawing anything.
enum BurnPhase: Equatable {
    case rise
    case blaze
    case breakApart
    case embers
}

enum BurnFire {
    static let riseEnd = 0.18
    static let blazeEnd = 0.58
    static let breakEnd = 0.80

    static func clamp(_ value: Double) -> Double { min(max(value, 0), 1) }

    /// How far along the effect is, 0 to 1, from when it started. Time alone decides it, so it can never restart.
    static func progress(startedAt: Date, now: Date, duration: Double) -> Double {
        guard duration > 0 else { return 1 }
        return clamp(now.timeIntervalSince(startedAt) / duration)
    }

    static func smooth(_ value: Double) -> Double {
        let x = clamp(value)
        return x * x * (3 - 2 * x)
    }

    static func phase(at t: Double) -> BurnPhase {
        let x = clamp(t)
        if x < riseEnd { return .rise }
        if x < blazeEnd { return .blaze }
        if x < breakEnd { return .breakApart }
        return .embers
    }

    /// How far the jagged burn edge has climbed, 0 at the bottom of the screen and past 1 once the page is gone.
    static func burnFront(at t: Double) -> Double {
        let x = clamp(t)
        if x < 0.06 { return 0.03 * smooth(x / 0.06) }
        if x < 0.64 { return 0.03 + 1.12 * smooth((x - 0.06) / 0.58) }
        return 1.15
    }

    /// How much of the browser has been consumed, 0 to 1. Tied to the burn edge, fully gone before the settle.
    static func cover(at t: Double) -> Double {
        clamp(burnFront(at: t))
    }

    /// The overall strength of the fire light, 0 to 1: up with ignition, steady through the burn, gone as the void settles.
    static func intensity(at t: Double) -> Double {
        let x = clamp(t)
        if x < riseEnd { return smooth(x / riseEnd) }
        if x < blazeEnd { return 1 }
        return 1 - smooth((x - blazeEnd) / (0.90 - blazeEnd))
    }

    /// The plain "Clearing browsing data..." label fades in as the fire goes out.
    static func labelOpacity(at t: Double) -> Double {
        smooth((clamp(t) - 0.90) / 0.10)
    }

    /// Heat shimmer strength, strongest while the fire fills the screen.
    static func shimmer(at t: Double) -> Double {
        intensity(at: t) * 0.85
    }

    /// Glow that lights the screen edges.
    static func edgeGlow(at t: Double) -> Double {
        intensity(at: t)
    }

    /// How far the page has been eaten by the burn edge, 0 to 1.
    static func charCurl(at t: Double) -> Double {
        cover(at: t)
    }

    /// Smoke and leftover ash drift after the burn edge finishes climbing.
    static func smoke(at t: Double) -> Double {
        let x = clamp(t)
        if x < 0.50 { return 0 }
        if x < 0.72 { return smooth((x - 0.50) / 0.22) }
        return 1 - smooth((x - 0.78) / 0.22)
    }

    /// The Zalla mark fades in as the fire goes out.
    static func logoOpacity(at t: Double) -> Double {
        smooth((clamp(t) - 0.84) / 0.12)
    }

    /// Soft glow behind the Zalla mark during the settle.
    static func logoGlow(at t: Double) -> Double {
        let appear = logoOpacity(at: t)
        let fade = 1 - smooth((clamp(t) - 0.96) / 0.04)
        return appear * fade
    }

    /// How far the fire has settled into a clean black void, 0 to 1.
    static func settle(at t: Double) -> Double {
        smooth((clamp(t) - 0.78) / 0.22)
    }
}
