import SwiftUI
import Translation

/// Runs Apple's on-device translator when the page menu asks. Hidden on iOS 17.
struct PageTranslationHost: View {
    @ObservedObject var tab: BrowserTab
    @Binding var requestID: Int

    var body: some View {
        if #available(iOS 18.0, *) {
            PageTranslationSessionHost(tab: tab, requestID: $requestID)
        }
    }
}

@available(iOS 18.0, *)
private struct PageTranslationSessionHost: View {
    @ObservedObject var tab: BrowserTab
    @Binding var requestID: Int
    @State private var configuration: TranslationSession.Configuration?

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .translationTask(configuration) { session in
                await tab.runTranslation(session: session)
            }
            .onChange(of: requestID) { _, value in
                guard value > 0 else { return }
                let target = Locale.Language(identifier: PageTranslation.targetLanguageCode())
                if configuration == nil {
                    configuration = TranslationSession.Configuration(target: target)
                } else {
                    configuration?.invalidate()
                }
            }
    }
}

/// A small bar after a page is translated, with a way back to the original text.
struct TranslationBanner: View {
    var onRevert: () -> Void

    var body: some View {
        HStack {
            Text("Translated on this iPhone")
                .font(.footnote.weight(.semibold))
            Spacer()
            Button("Show Original", action: onRevert)
                .font(.footnote.weight(.semibold))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .padding(.horizontal, 16)
    }
}
