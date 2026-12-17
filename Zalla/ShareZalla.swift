import SwiftUI

/// One tap in Settings that opens the system share sheet for Zalla's App Store page.
struct ShareZallaButton<Label: View>: View {
    @ViewBuilder var label: () -> Label
    @State private var showShare = false

    var body: some View {
        Button {
            showShare = true
        } label: {
            label()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shares the Zalla page on the App Store")
        .accessibilityIdentifier("settings.shareZalla")
        .sheet(isPresented: $showShare) {
            ActivityShareSheet(items: [AboutLinks.appStore])
        }
    }
}
