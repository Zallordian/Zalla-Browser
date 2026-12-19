import SwiftUI
import UniformTypeIdentifiers

/// Export and import a settings file through the system share sheet and document picker. The file never leaves
/// the device unless the person chooses to send it.
struct SettingsBackupView: View {
    @ObservedObject private var unlock = ZallaUnlock.shared
    @State private var showImporter = false
    @State private var shareURL: URL?
    @State private var message: String?
    @State private var showUpsell = false

    var body: some View {
        List {
            if !unlock.isUnlocked {
                Section {
                    Button {
                        showUpsell = true
                    } label: {
                        Label(SettingsBackup.Copy.locked, systemImage: "lock.fill")
                    }
                    .accessibilityHint("Opens Zalla Unlock")
                }
            }
            Section {
                Button(SettingsBackup.Copy.export) { export() }
                    .disabled(!unlock.isUnlocked)
                    .accessibilityHint("Creates a settings file you can save or send")
                Button(SettingsBackup.Copy.import) {
                    if unlock.isUnlocked { showImporter = true } else { showUpsell = true }
                }
                .accessibilityHint("Opens a settings file saved on this iPhone")
            } footer: {
                Text(message ?? SettingsBackup.Copy.footer)
            }
        }
        .navigationTitle(SettingsBackup.Copy.title)
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
            importFile(result)
        }
        .sheet(isPresented: Binding(get: { shareURL != nil }, set: { if !$0 { shareURL = nil } })) {
            if let shareURL {
                ActivityShareSheet(items: [shareURL])
            }
        }
        .sheet(isPresented: $showUpsell) { ZallaUnlockSheet() }
        .accessibilityIdentifier("settings.backup")
    }

    private func export() {
        guard unlock.isUnlocked else { showUpsell = true; return }
        do {
            let data = try SettingsBackup.exportData()
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(SettingsBackup.filename)
            try data.write(to: url, options: .atomic)
            shareURL = url
            message = SettingsBackup.Copy.exported
        } catch {
            message = "The settings file could not be written."
        }
    }

    private func importFile(_ result: Result<URL, Error>) {
        guard unlock.isUnlocked else { return }
        switch result {
        case .failure:
            message = "That file could not be opened."
        case .success(let url):
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else {
                message = "That file could not be read."
                return
            }
            switch SettingsBackup.importData(data) {
            case .success(let document):
                let loaded = ContentBlockingSettings.load()
                ContentBlocker.shared.update { settings in
                    settings.allowedHosts = loaded.allowedHosts
                    settings.customBlockedHosts = loaded.customBlockedHosts
                    settings.hiddenElements = loaded.hiddenElements
                }
                if let icon = AppIconPreference(rawValue: document.appIcon) {
                    AppIconPreference.apply(icon)
                }
                message = SettingsBackup.Copy.imported
            case .failure(let failure):
                message = SettingsBackup.message(for: failure)
            }
        }
    }
}
