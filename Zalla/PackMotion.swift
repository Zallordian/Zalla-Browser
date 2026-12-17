import Foundation

/// A few dots for the Sahara, Lantern, and Monsoon refresh transitions.
/// Eight dots, drawn once per refresh. Reduce Motion draws none of them.
enum PackMotion {
    static let particleCount = 8

    enum Style: Equatable {
        case heat
        case lanterns
        case rain
    }

    struct Dot: Equatable {
        var x: Double
        var y: Double
        var alpha: Double
        var length: Double
    }

    static func style(for kind: ThemeTransitionKind) -> Style? {
        switch kind {
        case .heat: return .heat
        case .lanterns: return .lanterns
        case .rain: return .rain
        default: return nil
        }
    }

    static func dots(style: Style, progress: Double, reduceMotion: Bool) -> [Dot] {
        guard !reduceMotion else { return [] }
        let t = min(1, max(0, progress))
        return (0..<particleCount).map { index in
            let slot = Double(index) / Double(particleCount)
            switch style {
            case .heat:
                let rise = (slot * 0.35 + t * 0.25).truncatingRemainder(dividingBy: 1)
                return Dot(x: 0.12 + slot * 0.76, y: 0.82 - rise * 0.55, alpha: 0.35 + 0.4 * (1 - abs(t - 0.5) * 2), length: 0.012)
            case .lanterns:
                let rise = (slot + t * 0.45).truncatingRemainder(dividingBy: 1)
                return Dot(x: 0.18 + slot * 0.64, y: 1.05 - rise * 1.15, alpha: 0.45, length: 0.02)
            case .rain:
                let fall = (slot * 0.2 + t).truncatingRemainder(dividingBy: 1)
                return Dot(x: 0.08 + slot * 0.84, y: fall, alpha: 0.55, length: 0.06)
            }
        }
    }
}
