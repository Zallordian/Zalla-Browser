import SwiftUI

/// Font, size, spacing, and background for Reader. Saved on this iPhone.
struct ReaderSettingsView: View {
    @Binding var settings: ReaderSettings
    var onChange: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Reader")
                .font(.headline)
            Picker("Font", selection: $settings.font) {
                ForEach(ReaderFont.allCases) { font in
                    Text(font.title).tag(font)
                }
            }
            .pickerStyle(.segmented)
            HStack {
                Text("Text size")
                Slider(value: $settings.textSize, in: ReaderSettings.minSize...ReaderSettings.maxSize)
            }
            HStack {
                Text("Line spacing")
                Slider(value: $settings.lineSpacing, in: ReaderSettings.minSpacing...ReaderSettings.maxSpacing)
            }
            Picker("Background", selection: $settings.background) {
                ForEach(ReaderBackground.allCases) { background in
                    Text(background.title).tag(background)
                }
            }
            .pickerStyle(.segmented)
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onChange(of: settings) { _, newValue in
            newValue.save()
            onChange()
        }
    }
}
