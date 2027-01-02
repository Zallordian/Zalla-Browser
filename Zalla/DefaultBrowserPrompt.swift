import Foundation
import SwiftUI
import UIKit

/// Gentle reminder to make Zalla the default browser. Foundation logic is separate from the card so tests can step time.
enum DefaultBrowserPrompt {
    static let storageKey = "defaultBrowserPrompt"
    static let maxDismissals = 3
    /// Remind again only after this many days of app use.
    static let reminderDays = 8

    struct Record: Codable, Equatable {
        var dismissals = 0
        var neverAsk = false
        var lastShownAt: Date?
        var openedSettings = false
    }

    enum Copy {
        static let title = "Make Zalla your default"
        static let detail = "Open links from other apps in Zalla."
        static let openSettings = "Open Settings"
        static let notNow = "Not now"
        static let never = "Don't ask again"
    }

    static func load(from defaults: UserDefaults = .standard) -> Record {
        guard let data = defaults.data(forKey: storageKey),
              let record = try? JSONDecoder().decode(Record.self, from: data) else { return Record() }
        return record
    }

    static func save(_ record: Record, to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(record) else { return }
        defaults.set(data, forKey: storageKey)
    }

    /// Whether the card may appear. `alreadyDefault` is nil when iOS cannot say.
    static func shouldShow(record: Record, alreadyDefault: Bool?, now: Date = Date()) -> Bool {
        if alreadyDefault == true { return false }
        if record.neverAsk { return false }
        if record.dismissals >= maxDismissals { return false }
        guard let last = record.lastShownAt else { return true }
        return now.timeIntervalSince(last) >= Double(reminderDays) * 24 * 60 * 60
    }

    static func markShown(_ record: Record, at date: Date = Date()) -> Record {
        var copy = record
        copy.lastShownAt = date
        return copy
    }

    static func dismiss(_ record: Record, at date: Date = Date()) -> Record {
        var copy = record
        copy.dismissals += 1
        copy.lastShownAt = date
        return copy
    }

    static func neverAsk(_ record: Record, at date: Date = Date()) -> Record {
        var copy = record
        copy.neverAsk = true
        copy.lastShownAt = date
        return copy
    }

    /// True when this iOS can say whether Zalla is the default browser. Nil means the check is unavailable
    /// or the system refused the answer, including when the call is rate limited.
    @MainActor
    static func alreadyDefault() -> Bool? {
        if #available(iOS 18.2, *) {
            return try? UIApplication.shared.isDefault(.webBrowser)
        }
        return nil
    }

    static func settingsURL() -> URL? {
        if #available(iOS 18.3, *) {
            if let url = URL(string: UIApplication.openDefaultApplicationsSettingsURLString) {
                return url
            }
        }
        return URL(string: UIApplication.openSettingsURLString)
    }

    @MainActor
    static func openSettings() {
        guard let url = settingsURL() else { return }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }
}

/// The card shown after onboarding. It matches the active theme and stays out of the way of the page.
struct DefaultBrowserPromptCard: View {
    let theme: ZallaTheme
    var onOpenSettings: () -> Void
    var onDismiss: () -> Void
    var onNever: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(DefaultBrowserPrompt.Copy.title)
                .font(.headline)
            Text(DefaultBrowserPrompt.Copy.detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Button(DefaultBrowserPrompt.Copy.openSettings, action: onOpenSettings)
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderedProminent)
                    .tint(theme.primary)
                Button(DefaultBrowserPrompt.Copy.notNow, action: onDismiss)
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
            }
            Button(DefaultBrowserPrompt.Copy.never, action: onNever)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("defaultBrowser.prompt")
    }
}

/// Shows the default browser card when the reminder schedule says it is due.
struct DefaultBrowserPromptHost: View {
    let theme: ZallaTheme
    @State private var visible = false

    var body: some View {
        Group {
            if visible {
                DefaultBrowserPromptCard(
                    theme: theme,
                    onOpenSettings: {
                        var record = DefaultBrowserPrompt.load()
                        record.openedSettings = true
                        record.lastShownAt = Date()
                        DefaultBrowserPrompt.save(record)
                        visible = false
                        DefaultBrowserPrompt.openSettings()
                    },
                    onDismiss: {
                        DefaultBrowserPrompt.save(DefaultBrowserPrompt.dismiss(DefaultBrowserPrompt.load()))
                        visible = false
                    },
                    onNever: {
                        DefaultBrowserPrompt.save(DefaultBrowserPrompt.neverAsk(DefaultBrowserPrompt.load()))
                        visible = false
                    }
                )
            }
        }
        .allowsHitTesting(visible)
        .accessibilityHidden(!visible)
        .onAppear {
            let record = DefaultBrowserPrompt.load()
            guard DefaultBrowserPrompt.shouldShow(record: record, alreadyDefault: DefaultBrowserPrompt.alreadyDefault()) else { return }
            DefaultBrowserPrompt.save(DefaultBrowserPrompt.markShown(record))
            visible = true
        }
    }
}
