import SwiftUI

/// Settings screen for bang-style search shortcuts. Adding one needs Zalla Unlock.
struct SearchShortcutsView: View {
    @ObservedObject private var unlock = ZallaUnlock.shared
    @State private var custom: [SearchShortcut] = SearchShortcuts.load()
    @State private var showAdd = false
    @State private var showUpsell = false

    var body: some View {
        List {
            if !unlock.isUnlocked {
                Section {
                    Button {
                        showUpsell = true
                    } label: {
                        Label(SearchShortcuts.Copy.locked, systemImage: "lock.fill")
                    }
                    .accessibilityHint("Opens Zalla Unlock")
                }
            }
            Section("Built in") {
                ForEach(SearchShortcuts.builtIn) { shortcut in
                    shortcutRow(shortcut)
                }
            }
            Section("Yours") {
                if custom.isEmpty {
                    Text("No custom shortcuts yet.")
                        .foregroundStyle(.secondary)
                }
                ForEach(custom) { shortcut in
                    shortcutRow(shortcut)
                }
                .onDelete(perform: delete)
                Button(SearchShortcuts.Copy.add) {
                    if unlock.isUnlocked { showAdd = true } else { showUpsell = true }
                }
                .accessibilityHint(unlock.isUnlocked ? "Adds a shortcut stored on this iPhone" : "Opens Zalla Unlock")
            }
        }
        .navigationTitle(SearchShortcuts.Copy.title)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Text(SearchShortcuts.Copy.footer)
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .sheet(isPresented: $showAdd) {
            SearchShortcutEditor(existing: custom) { shortcut in
                custom.append(shortcut)
                SearchShortcuts.save(custom)
            }
        }
        .sheet(isPresented: $showUpsell) { ZallaUnlockSheet() }
        .accessibilityIdentifier("settings.searchShortcuts")
    }

    private func shortcutRow(_ shortcut: SearchShortcut) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("!\(shortcut.bang)  \(shortcut.name)")
                .font(.body.weight(.semibold))
            Text(shortcut.template)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(shortcut.name), code !\(shortcut.bang)")
    }

    private func delete(at offsets: IndexSet) {
        guard unlock.isUnlocked else { return }
        custom.remove(atOffsets: offsets)
        SearchShortcuts.save(custom)
    }
}

private struct SearchShortcutEditor: View {
    let existing: [SearchShortcut]
    let onSave: (SearchShortcut) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var bang = ""
    @State private var name = ""
    @State private var template = "https://"
    @State private var issue: SearchShortcuts.Validation?

    var body: some View {
        NavigationStack {
            Form {
                TextField(SearchShortcuts.Copy.bang, text: $bang)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityHint("Letters and numbers, without the exclamation mark")
                TextField(SearchShortcuts.Copy.name, text: $name)
                TextField(SearchShortcuts.Copy.template, text: $template)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .accessibilityHint("An https address. Put a percent sign and the letter s where the search words go")
                if let issue {
                    Text(SearchShortcuts.message(for: issue))
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            .navigationTitle(SearchShortcuts.Copy.add)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                }
            }
        }
    }

    private func save() {
        if let issue = SearchShortcuts.validate(bang: bang, name: name, template: template, existing: existing) {
            self.issue = issue
            return
        }
        onSave(SearchShortcuts.normalized(bang: bang, name: name, template: template))
        dismiss()
    }
}
