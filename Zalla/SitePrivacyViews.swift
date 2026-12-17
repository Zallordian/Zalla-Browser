import SwiftUI

/// What Zalla did on the current site, and the switches for that site, one tap from the address bar or the menu.
struct SitePrivacySheet: View {
    @ObservedObject var tab: BrowserTab
    @ObservedObject private var blocker = ContentBlocker.shared
    @State private var httpsAllowed = false

    private var snapshot: SitePrivacySnapshot? {
        SitePrivacy.snapshot(
            url: tab.url,
            settings: blocker.settings,
            httpsException: httpsAllowed
        )
    }

    var body: some View {
        List {
            if let snapshot {
                Section {
                    countRow(SitePrivacy.Copy.links, snapshot.linksCleaned)
                    countRow(SitePrivacy.Copy.upgrades, snapshot.httpsUpgrades)
                    countRow(SitePrivacy.Copy.banners, snapshot.bannersClosed)
                } header: {
                    Text(snapshot.host)
                } footer: {
                    Text(snapshot.hasCounts ? "Saved on this iPhone." : SitePrivacy.Copy.empty)
                }
                Section {
                    Toggle(isOn: blockingBinding(snapshot.host)) {
                        Text(SitePrivacy.Copy.blocking)
                    }
                    .disabled(!blocker.settings.isEnabled)
                    .accessibilityHint(SitePrivacy.Copy.blockingHint)
                    Toggle(isOn: httpBinding(snapshot.host)) {
                        Text(SitePrivacy.Copy.http)
                    }
                    .accessibilityHint(SitePrivacy.Copy.httpHint)
                }
            } else {
                Text("Open a site to see it here.")
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(SitePrivacy.Copy.title)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("site.privacy.sheet")
        .onAppear {
            if let host = tab.url?.host {
                httpsAllowed = HTTPSOnlySession.exceptions.contains(host)
            }
        }
    }

    private func countRow(_ title: String, _ value: Int) -> some View {
        LabeledContent(title, value: value.formatted())
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(title), \(value)")
    }

    private func blockingBinding(_ host: String) -> Binding<Bool> {
        Binding(
            get: { blocker.settings.isEnabled && blocker.isBlockingOn(forHost: host) },
            set: { blocker.setBlocking($0, forHost: host) }
        )
    }

    private func httpBinding(_ host: String) -> Binding<Bool> {
        Binding(
            get: { httpsAllowed },
            set: { on in
                httpsAllowed = on
                if on {
                    HTTPSOnlySession.exceptions.allow(host)
                } else {
                    HTTPSOnlySession.exceptions.remove(host)
                }
            }
        )
    }
}

/// The row in the Menu. One tap opens the site sheet.
struct SitePrivacyMenuRow: View {
    @Binding var sheet: BrowserSheet?

    var body: some View {
        Button {
            sheet = .sitePrivacy
        } label: {
            Label(SitePrivacy.Copy.title, systemImage: "shield.lefthalf.filled")
        }
        .accessibilityHint("Shows what Zalla did here and the switches for this site")
        .accessibilityIdentifier("site.privacy.menu")
    }
}
