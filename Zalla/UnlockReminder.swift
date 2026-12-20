import Foundation
import SwiftUI

/// A quiet reminder for people who passed on Zalla Unlock during setup and still have not bought it.
/// Shown in the theme picker, and again after several sessions or about a week. Two shows at most.
/// Dismissing it, or unlocking, hides it for good.
enum UnlockReminder {
    static let storageKey = "unlockReminder"
    static let maxShows = 2
    /// Several visits, not the first afternoon.
    static let sessionMinimum = 4
    static let dayMinimum = 7

    enum Surface: String, Codable {
        case themePicker
        case later
    }

    struct Record: Codable, Equatable {
        var skippedOnboarding = false
        var shows = 0
        var dismissed = false
        var sessionCount = 0
        var skippedAt: Date?
        var lastShownSession = 0
    }

    enum Copy {
        static let title = "Zalla Unlock"
        static let detail = "Theme packs, search shortcuts, and a backup of your settings, whenever you want them."
        static let see = "See what's included"
        static let notNow = "Not now"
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

    static func markSkipped(at date: Date = Date(), in defaults: UserDefaults = .standard) {
        var record = load(from: defaults)
        guard !record.skippedOnboarding else { return }
        record.skippedOnboarding = true
        record.skippedAt = date
        save(record, to: defaults)
    }

    static func dismiss(in defaults: UserDefaults = .standard) {
        var record = load(from: defaults)
        record.dismissed = true
        save(record, to: defaults)
    }

    /// One counted visit. Pure, so tests can step through sessions without launching the app.
    static func recordSession(_ record: Record) -> Record {
        var copy = record
        copy.sessionCount += 1
        return copy
    }

    /// One counted appearance. Does not go past the cap.
    static func recordShow(_ record: Record) -> Record {
        var copy = record
        guard copy.shows < maxShows else { return copy }
        copy.shows += 1
        copy.lastShownSession = copy.sessionCount
        return copy
    }

    static func shouldShow(surface: Surface, record: Record, unlocked: Bool, now: Date = Date()) -> Bool {
        guard !unlocked, record.skippedOnboarding, !record.dismissed, record.shows < maxShows else { return false }
        // One reminder in a visit. A second look waits for another session, and only while under the cap.
        if record.shows > 0, record.lastShownSession == record.sessionCount { return false }
        switch surface {
        case .themePicker:
            return true
        case .later:
            return waitedLongEnough(record, now: now)
        }
    }

    static func waitedLongEnough(_ record: Record, now: Date) -> Bool {
        if record.sessionCount >= sessionMinimum { return true }
        guard let skippedAt = record.skippedAt else { return false }
        return now.timeIntervalSince(skippedAt) >= Double(dayMinimum) * 24 * 60 * 60
    }

    private static var didNoteSession = false
    private static var shownSurfaces: Set<String> = []

    static func noteSession(in defaults: UserDefaults = .standard) {
        guard !didNoteSession else { return }
        didNoteSession = true
        save(recordSession(load(from: defaults)), to: defaults)
    }

    static func noteShown(surface: Surface, in defaults: UserDefaults = .standard) {
        guard !shownSurfaces.contains(surface.rawValue) else { return }
        let current = load(from: defaults)
        guard shouldShow(surface: surface, record: current, unlocked: ZallaUnlockCache.load(from: defaults)) else { return }
        shownSurfaces.insert(surface.rawValue)
        save(recordShow(current), to: defaults)
    }
}

/// The small card. It takes no space until the reminder is actually due.
struct UnlockReminderBanner: View {
    let surface: UnlockReminder.Surface
    var onDismiss: () -> Void = {}
    @ObservedObject private var unlock = ZallaUnlock.shared
    @State private var visible = false
    @State private var showUnlock = false

    var body: some View {
        Group {
            if visible, !unlock.isUnlocked {
                card
            }
        }
        .onAppear {
            // The parent already decided this reminder is due. Stay up even if noting the show uses up this visit.
            visible = true
            UnlockReminder.noteShown(surface: surface)
        }
        .onChange(of: unlock.isUnlocked) { _, unlocked in
            if unlocked { visible = false }
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(UnlockReminder.Copy.title)
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 8)
                Button(UnlockReminder.Copy.notNow) { hide() }
                    .font(.subheadline)
                    .accessibilityLabel("Dismiss unlock reminder")
                    .accessibilityHint("Hides this reminder")
            }
            Text(UnlockReminder.Copy.detail)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(UnlockReminder.Copy.see) { showUnlock = true }
                .font(.subheadline.weight(.semibold))
                .accessibilityHint("Opens Zalla Unlock")
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("unlock.reminder")
        .sheet(isPresented: $showUnlock) { ZallaUnlockSheet() }
    }

    private func hide() {
        visible = false
        UnlockReminder.dismiss()
        onDismiss()
    }
}
