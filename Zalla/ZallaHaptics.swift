import CoreHaptics
import UIKit

/// Tasteful taps for Burn It All, closing tabs, toggles, reorder, pull to refresh, and long press menus.
/// The Settings switch is on by default. UIKit already stays quiet when System Haptics is off.
enum ZallaHaptics {
    enum Kind: Equatable {
        case light
        case medium
        case selection
        case success
        case warning
        case burnStart
        case burnSettle
    }

    static func shouldPlay(enabled: Bool, hardwareSupportsHaptics: Bool) -> Bool {
        enabled && hardwareSupportsHaptics
    }

    static var hardwareSupportsHaptics: Bool {
        CHHapticEngine.capabilitiesForHardware().supportsHaptics
    }

    static func play(_ kind: Kind, enabled: Bool = BrowsingPolish.hapticsOn) {
        guard shouldPlay(enabled: enabled, hardwareSupportsHaptics: hardwareSupportsHaptics) else { return }
        switch kind {
        case .light:
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .medium:
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .selection:
            UISelectionFeedbackGenerator().selectionChanged()
        case .success:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning:
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .burnStart:
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        case .burnSettle:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }
}
