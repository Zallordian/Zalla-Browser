import Foundation
#if canImport(StoreKit)
import StoreKit
#endif
#if canImport(UIKit)
import UIKit
#endif

/// Decides when Zalla may ask for an App Store rating. The decision is pure so it can be tested
/// without showing a prompt. Counters stay on this iPhone. Nothing is sent anywhere.
enum ReviewPrompt {
    static let sessionsKey = "reviewSessionCount"
    static let pagesKey = "reviewPagesLoaded"
    static let daysKey = "reviewSessionDays"
    static let askedVersionKey = "reviewAskedVersion"
    static let burnHoldKey = "reviewHoldAfterBurn"
    static let sessionMinimum = 3
    static let dayMinimum = 2
    static let pageMinimum = 10
    static let privacyMinimum = 1

    /// Set by the browser while the address bar is being edited, so a prompt never covers the keyboard.
    static var addressEditing = false

    static func shouldAsk(
        sessions: Int,
        days: Int,
        pages: Int,
        privacyWins: Int,
        askedVersion: String?,
        currentVersion: String,
        isPrivate: Bool,
        isOnboarding: Bool,
        isEditingAddress: Bool,
        hasPageError: Bool,
        burnedThisSession: Bool,
        suppressed: Bool
    ) -> Bool {
        if suppressed || isPrivate || isOnboarding || isEditingAddress || hasPageError || burnedThisSession {
            return false
        }
        if currentVersion.isEmpty { return false }
        if askedVersion == currentVersion { return false }
        let returnedAcrossDays = sessions >= sessionMinimum && days >= dayMinimum
        let happyBrowsing = pages >= pageMinimum && privacyWins >= privacyMinimum
        return returnedAcrossDays || happyBrowsing
    }

    static func noteSession(in defaults: UserDefaults = .standard, now: Date = Date()) {
        defaults.set(defaults.integer(forKey: sessionsKey) + 1, forKey: sessionsKey)
        var days = defaults.stringArray(forKey: daysKey) ?? []
        let today = dayStamp(now)
        if days.last != today {
            days.append(today)
            if days.count > 14 { days.removeFirst(days.count - 14) }
            defaults.set(days, forKey: daysKey)
        }
        // A new session is far enough from Burn It All to ask again if the other rules pass.
        defaults.set(false, forKey: burnHoldKey)
    }

    static func notePage(in defaults: UserDefaults = .standard) {
        defaults.set(defaults.integer(forKey: pagesKey) + 1, forKey: pagesKey)
    }

    /// Call when Burn It All starts. The prompt stays quiet for the rest of this session.
    static func noteBurn(in defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: burnHoldKey)
    }

    static func distinctDays(in defaults: UserDefaults = .standard) -> Int {
        Set(defaults.stringArray(forKey: daysKey) ?? []).count
    }

    static func dayStamp(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// After something helpful happened, ask at most once for this version.
    static func considerAsking(
        isPrivate: Bool,
        isEditingAddress: Bool = addressEditing,
        hasPageError: Bool = false,
        privacyWins: Int = PrivacyReport.load().overall.blocks,
        in defaults: UserDefaults = .standard
    ) {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let onboarding = defaults.bool(forKey: "hasCompletedOnboarding") == false
        var suppressed = false
        #if DEBUG
        suppressed = DebugLaunch.suppressesReview
        #endif
        guard shouldAsk(
            sessions: defaults.integer(forKey: sessionsKey),
            days: distinctDays(in: defaults),
            pages: defaults.integer(forKey: pagesKey),
            privacyWins: privacyWins,
            askedVersion: defaults.string(forKey: askedVersionKey),
            currentVersion: version,
            isPrivate: isPrivate,
            isOnboarding: onboarding,
            isEditingAddress: isEditingAddress,
            hasPageError: hasPageError,
            burnedThisSession: defaults.bool(forKey: burnHoldKey),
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
