import Foundation
#if canImport(StoreKit)
import StoreKit
#endif
#if canImport(UIKit)
import UIKit
#endif

/// Decides when Zalla may ask for an App Store rating. The decision is pure so it can be tested
/// without showing a prompt.
enum ReviewPrompt {
    static let sessionsKey = "reviewSessionCount"
    static let pagesKey = "reviewPagesLoaded"
    static let askedVersionKey = "reviewAskedVersion"
    static let sessionMinimum = 3
    static let pageMinimum = 10

    static func shouldAsk(
        sessions: Int,
        pages: Int,
        askedVersion: String?,
        currentVersion: String,
        isPrivate: Bool,
        isOnboarding: Bool,
        suppressed: Bool
    ) -> Bool {
        if suppressed || isPrivate || isOnboarding { return false }
        if currentVersion.isEmpty { return false }
        if askedVersion == currentVersion { return false }
        return sessions >= sessionMinimum && pages >= pageMinimum
    }

    static func noteSession(in defaults: UserDefaults = .standard) {
        defaults.set(defaults.integer(forKey: sessionsKey) + 1, forKey: sessionsKey)
    }

    static func notePage(in defaults: UserDefaults = .standard) {
        defaults.set(defaults.integer(forKey: pagesKey) + 1, forKey: pagesKey)
    }

    /// After something helpful happened, ask at most once for this version.
    static func considerAsking(isPrivate: Bool, in defaults: UserDefaults = .standard) {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let onboarding = defaults.bool(forKey: "hasCompletedOnboarding") == false
        var suppressed = false
        #if DEBUG
        suppressed = DebugLaunch.suppressesReview
        #endif
        guard shouldAsk(
            sessions: defaults.integer(forKey: sessionsKey),
            pages: defaults.integer(forKey: pagesKey),
            askedVersion: defaults.string(forKey: askedVersionKey),
            currentVersion: version,
            isPrivate: isPrivate,
            isOnboarding: onboarding,
            suppressed: suppressed
        ) else { return }
        guard requestReview() else { return }
        defaults.set(version, forKey: askedVersionKey)
    }

    @discardableResult
    private static func requestReview() -> Bool {
        #if canImport(StoreKit) && canImport(UIKit)
        guard let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else { return false }
        SKStoreReviewController.requestReview(in: scene)
        return true
        #else
        return false
        #endif
    }
}
