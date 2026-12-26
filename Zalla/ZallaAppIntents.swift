import AppIntents
import Foundation

/// Shortcuts and Siri actions. Each one opens Zalla. Burn It All only shows the usual confirmation.
struct NewPrivateTabIntent: AppIntent {
    static var title: LocalizedStringResource = "New Private Tab"
    static var description = IntentDescription("Opens a private tab in Zalla.")
    static var openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickActionRouter.shared.pending = .newPrivateTab
        return .result()
    }
}

struct BurnItAllIntent: AppIntent {
    static var title: LocalizedStringResource = "Burn It All"
    static var description = IntentDescription("Opens Zalla and asks before burning.")
    static var openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickActionRouter.shared.pending = .burn
        return .result()
    }
}

struct OpenZallaSearchIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Zalla Search"
    static var description = IntentDescription("Opens Zalla with the address bar ready.")
    static var openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickActionRouter.shared.pending = .search
        return .result()
    }
}

struct ZallaAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: NewPrivateTabIntent(),
            phrases: [
                "New private tab in \(.applicationName)",
                "Open a private tab in \(.applicationName)"
            ],
            shortTitle: "New Private Tab",
            systemImageName: "eye.slash"
        )
        AppShortcut(
            intent: BurnItAllIntent(),
            phrases: [
                "Burn it all in \(.applicationName)",
                "Ask \(.applicationName) to burn it all"
            ],
            shortTitle: "Burn It All",
            systemImageName: "flame"
        )
        AppShortcut(
            intent: OpenZallaSearchIntent(),
            phrases: [
                "Search in \(.applicationName)",
                "Open \(.applicationName) search"
            ],
            shortTitle: "Search",
            systemImageName: "magnifyingglass"
        )
    }
}

/// Routing used by tests without talking to Siri.
enum ZallaIntentRouting {
    static func action(forIntentNamed name: String) -> QuickAction? {
        switch name {
        case "NewPrivateTabIntent": return .newPrivateTab
        case "BurnItAllIntent": return .burn
        case "OpenZallaSearchIntent": return .search
        default: return nil
        }
    }

    static func burnAlwaysConfirms() -> Bool {
        QuickAction.burn.step == .confirmBurn
    }
}
