import PhotosUI
import SwiftUI
import UIKit

/// The user's own new tab photo. It is resized and stored on this device only.
enum NewTabPhotoStore {
    static let revisionKey = "newTabPhotoRevision"
    private static let maxDimension: CGFloat = 1600
    private static var cached: UIImage?
    private static var cachedAverage: LogoRGB?

    static var fileURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Zalla", isDirectory: true)
            .appendingPathComponent("newtab-background.jpg")
    }

    static var exists: Bool {
        FileManager.default.fileExists(atPath: fileURL.path)
    }

    /// The saved photo, or nil when none was chosen.
    static func image() -> UIImage? {
        if let cached { return cached }
        guard let data = try? Data(contentsOf: fileURL), let image = UIImage(data: data) else { return nil }
        cached = image
        return image
    }

    /// The photo's average color as it looks on the page (with the dimming layer), so the logo and text can pick
    /// a color that reads on it. Worked out once per photo.
    static func averageColor() -> LogoRGB {
        if let cachedAverage { return cachedAverage }
        var average = LogoRGB(r: 0.5, g: 0.5, b: 0.5)
        if let cgImage = image()?.cgImage,
           let context = CGContext(
            data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
           ),
           let pixels = context.data?.assumingMemoryBound(to: UInt8.self) {
            context.interpolationQuality = .high
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            average = LogoRGB(r: Double(pixels[0]) / 255, g: Double(pixels[1]) / 255, b: Double(pixels[2]) / 255)
        }
        let dimmed = LogoContrast.photoBackground(average: average)
        cachedAverage = dimmed
        return dimmed
    }

    /// Downsizes and saves picked photo data. Returns false when the data is not an image.
    @discardableResult
    static func save(_ data: Data) -> Bool {
        guard let original = UIImage(data: data) else { return false }
        let target = CGSize(width: maxDimension, height: maxDimension)
        let scaled = original.preparingThumbnail(of: target) ?? original
        guard let jpeg = scaled.jpegData(compressionQuality: 0.85) else { return false }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try jpeg.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            return false
        }
        cached = scaled
        cachedAverage = nil
        return true
    }

    static func remove() {
        try? FileManager.default.removeItem(at: fileURL)
        cached = nil
        cachedAverage = nil
    }
}

/// Draws the new tab background for a resolved choice.
struct NewTabBackgroundView: View {
    let background: NewTabBackground
    let theme: ZallaTheme
    let washIntensity: Double
    let photo: UIImage?

    var body: some View {
        Group {
            switch background {
            case .standard:
                standardBackground
            case .preset(let id):
                if let preset = NewTabCatalog.preset(id: id) {
                    NewTabPresetFill(preset: preset)
                        .overlay { NewTabDecorView(decor: preset.decor) }
                } else {
                    standardBackground
                }
            case .photo:
                photoBackground
            }
        }
        .ignoresSafeArea()
    }

    private var standardBackground: some View {
        Color(uiColor: .systemGroupedBackground)
            .overlay(alignment: .top) {
                RadialGradient(
                    colors: [theme.primary.opacity(washIntensity), .clear],
                    center: .top,
                    startRadius: 20,
                    endRadius: 420
                )
            }
    }

    @ViewBuilder
    private var photoBackground: some View {
        if let photo {
            GeometryReader { geo in
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .overlay(Color.black.opacity(0.3))
            }
        } else {
            standardBackground
        }
    }
}

/// A generated gradient for a preset.
struct NewTabPresetFill: View {
    let preset: NewTabPreset

    var body: some View {
        let colors = preset.colors.map { ZallaTheme.hex($0) }
        switch preset.style {
        case .linear:
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
        case .radial:
            RadialGradient(colors: colors, center: .top, startRadius: 20, endRadius: 640)
        }
    }
}

/// Background picker opened from the pencil on the new tab page.
struct NewTabBackgroundSheet: View {
    @AppStorage(NewTabBackground.storageKey) private var storedValue = NewTabBackground.standard.storageValue
    @AppStorage(NewTabPhotoStore.revisionKey) private var photoRevision = 0
    @ObservedObject private var unlock = ZallaUnlock.shared
    @Environment(\.dismiss) private var dismiss
    @State private var pickerItem: PhotosPickerItem?
    @State private var showUpsell = false
    @State private var photoMessage: String?

    private var current: NewTabBackground { NewTabBackground(storageValue: storedValue) }
    private let columns = [GridItem(.adaptive(minimum: 84), spacing: 12)]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                        Label(NewTabPhotoStore.exists ? "Choose a different photo" : "Choose a photo", systemImage: "photo")
                    }
                    if NewTabPhotoStore.exists {
                        Button {
                            storedValue = NewTabBackground.photo.storageValue
                        } label: {
                            HStack {
                                Label("Use my photo", systemImage: "photo.fill")
                                Spacer()
                                if current == .photo {
                                    Image(systemName: "checkmark").font(.body.weight(.semibold))
                                }
                            }
                        }
                        Button("Remove my photo", role: .destructive) {
                            NewTabPhotoStore.remove()
                            photoRevision += 1
                            if current == .photo { storedValue = NewTabBackground.standard.storageValue }
                        }
                    }
                    if let photoMessage {
                        Text(photoMessage).font(.footnote).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Your photo")
                } footer: {
                    Text("Your photo is resized and kept on this device. Zalla never uploads it.")
                }

                Section {
                    LazyVGrid(columns: columns, spacing: 14) {
                        standardTile
                        ForEach(NewTabCatalog.free) { preset in
                            presetTile(preset)
                        }
                    }
                    .padding(.vertical, 6)
                } header: {
                    Text("Included")
                }

                ForEach(NewTabCatalog.packs) { pack in
                    Section {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(NewTabCatalog.presets(inPack: pack.id)) { preset in
                                presetTile(preset)
                            }
                        }
                        .padding(.vertical, 6)
                    } header: {
                        HStack(spacing: 6) {
                            Text(pack.name)
                            if !unlock.isUnlocked {
                                Image(systemName: "lock.fill").font(.caption2)
                            }
                        }
                    } footer: {
                        if pack.id == NewTabCatalog.packs.last?.id && !unlock.isUnlocked {
                            Text("Background packs are part of Zalla Unlock.")
                        }
                    }
                }
            }
            .navigationTitle("New tab background")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task { await importPhoto(item) }
            }
            .sheet(isPresented: $showUpsell) {
                ZallaUnlockSheet()
            }
        }
    }

    private var standardTile: some View {
        swatch(name: "Standard", selected: current == .standard, locked: false) {
            Color(uiColor: .systemGroupedBackground)
                .overlay(alignment: .top) {
                    RadialGradient(colors: [Color.accentColor.opacity(0.35), .clear], center: .top, startRadius: 4, endRadius: 90)
                }
        } action: {
            storedValue = NewTabBackground.standard.storageValue
        }
    }

    private func presetTile(_ preset: NewTabPreset) -> some View {
        let locked = preset.requiresUnlock && !unlock.isUnlocked
        return swatch(
            name: preset.name,
            selected: current == .preset(preset.id) && !locked,
            locked: locked
        ) {
            NewTabPresetFill(preset: preset)
        } action: {
            if locked {
                showUpsell = true
            } else {
                storedValue = NewTabBackground.preset(preset.id).storageValue
            }
        }
    }

    private func swatch<Fill: View>(
        name: String,
        selected: Bool,
        locked: Bool,
        @ViewBuilder fill: () -> Fill,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                fill()
                    .frame(height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: selected ? 3 : 1)
                    }
                    .overlay(alignment: .topTrailing) {
                        if locked {
                            Image(systemName: "lock.fill")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(6)
                                .background(Color.black.opacity(0.45), in: Circle())
                                .padding(6)
                        } else if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.body)
                                .foregroundStyle(.white, Color.accentColor)
                                .padding(6)
                        }
                    }
                Text(name)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(locked ? "\(name), requires Zalla Unlock" : name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func importPhoto(_ item: PhotosPickerItem) async {
        defer { pickerItem = nil }
        guard let data = try? await item.loadTransferable(type: Data.self), NewTabPhotoStore.save(data) else {
            photoMessage = "That photo could not be used. Try a different one."
            return
        }
        photoMessage = nil
        photoRevision += 1
        storedValue = NewTabBackground.photo.storageValue
    }
}

/// Stars for the Space pack, leaves for Jungle, embers for Volcano, bubbles for Deep Ocean, pixel stars for Retro
/// Arcade, neon tubes for Neon City, frost for Arctic, and petals for Cherry Blossom. Drawn once, never animated.
struct NewTabDecorView: View {
    let decor: NewTabPreset.Decor

    var body: some View {
        switch decor {
        case .none:
            EmptyView()
        case .stars:
            Canvas { context, size in
                var seed: UInt64 = 0x9E3779B97F4A7C15
                func next() -> Double {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    return Double((seed >> 33) & 0xFFFF) / 65535.0
                }
                for _ in 0..<70 {
                    let x = next() * size.width
                    let y = next() * size.height
                    let r = 0.6 + next() * 1.4
                    let alpha = 0.25 + next() * 0.65
                    let rect = CGRect(x: x, y: y, width: r * 2, height: r * 2)
                    context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(alpha)))
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        case .leaves:
            GeometryReader { geo in
                ZStack {
                    leaf(size: 120, angle: -20, opacity: 0.16)
                        .position(x: 10, y: 40)
                    leaf(size: 90, angle: 35, opacity: 0.12)
                        .position(x: geo.size.width - 20, y: 120)
                    leaf(size: 150, angle: 160, opacity: 0.14)
                        .position(x: geo.size.width - 10, y: geo.size.height - 60)
                    leaf(size: 100, angle: 200, opacity: 0.12)
                        .position(x: 20, y: geo.size.height - 140)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        case .embers:
            Canvas { context, size in
                var seed: UInt64 = 0x1B873593A1B2C3D4
                func next() -> Double {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    return Double((seed >> 33) & 0xFFFF) / 65535.0
                }
                for _ in 0..<46 {
                    let x = next() * size.width
                    // More embers low on the page, like heat rising from below.
                    let y = size.height * (1 - next() * next())
                    let r = 0.7 + next() * 1.8
                    let alpha = 0.25 + next() * 0.6
                    let heat = next()
                    let color = Color(red: 1.0, green: 0.35 + 0.4 * heat, blue: 0.1)
                    let rect = CGRect(x: x, y: y, width: r * 2, height: r * 2)
                    context.fill(Path(ellipseIn: rect), with: .color(color.opacity(alpha)))
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        case .bubbles:
            Canvas { context, size in
                var seed: UInt64 = 0x7F4A7C15D1E2F3A4
                func next() -> Double {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    return Double((seed >> 33) & 0xFFFF) / 65535.0
                }
                for _ in 0..<26 {
                    let x = next() * size.width
                    let y = next() * size.height
                    let r = 2.0 + next() * 9.0
                    let alpha = 0.18 + next() * 0.4
                    let rect = CGRect(x: x, y: y, width: r * 2, height: r * 2)
                    context.stroke(Path(ellipseIn: rect), with: .color(Color(red: 0.8, green: 1.0, blue: 1.0).opacity(alpha)), lineWidth: 1)
                    let shine = CGRect(x: x + r * 0.45, y: y + r * 0.4, width: r * 0.45, height: r * 0.35)
                    context.fill(Path(ellipseIn: shine), with: .color(Color.white.opacity(alpha)))
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        case .pixels:
            Canvas { context, size in
                var seed: UInt64 = 0x5DEECE66D0BADF00
                func next() -> Double {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    return Double((seed >> 33) & 0xFFFF) / 65535.0
                }
                let colors: [Color] = [
                    Color(red: 1.0, green: 0.31, blue: 0.69),
                    Color(red: 0.31, green: 0.55, blue: 1.0),
                    Color(red: 1.0, green: 0.89, blue: 0.35)
                ]
                let unit = 4.0
                for i in 0..<48 {
                    let x = (next() * size.width / unit).rounded(.down) * unit
                    let y = (next() * size.height / unit).rounded(.down) * unit
                    let side = unit * (next() > 0.8 ? 2 : 1)
                    let alpha = 0.35 + next() * 0.6
                    context.fill(Path(CGRect(x: x, y: y, width: side, height: side)), with: .color(colors[i % 3].opacity(alpha)))
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        case .neon:
            Canvas { context, size in
                var seed: UInt64 = 0x2077C0DE5EED1234
                func next() -> Double {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    return Double((seed >> 33) & 0xFFFF) / 65535.0
                }
                let magenta = Color(red: 1.0, green: 0.2, blue: 0.75)
                let cyan = Color(red: 0.2, green: 0.92, blue: 1.0)
                for i in 0..<5 {
                    let y = (0.12 + 0.19 * Double(i) + next() * 0.04) * size.height
                    var line = Path()
                    line.move(to: CGPoint(x: 0, y: y))
                    line.addLine(to: CGPoint(x: size.width, y: y))
                    let color = i % 2 == 0 ? magenta : cyan
                    context.stroke(line, with: .color(color.opacity(0.12)), lineWidth: 8)
                    context.stroke(line, with: .color(color.opacity(0.4)), lineWidth: 1.5)
                }
                for _ in 0..<10 {
                    let x = next() * size.width
                    let y = next() * size.height
                    let length = 24 + next() * 70
                    let color = next() > 0.5 ? magenta : cyan
                    var bar = Path()
                    bar.move(to: CGPoint(x: x, y: y))
                    bar.addLine(to: CGPoint(x: x, y: y + length))
                    context.stroke(bar, with: .color(color.opacity(0.35)), lineWidth: 2)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        case .frost:
            Canvas { context, size in
                var seed: UInt64 = 0x1CEBE46F20ABCDEF
                func next() -> Double {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    return Double((seed >> 33) & 0xFFFF) / 65535.0
                }
                for _ in 0..<44 {
                    let x = next() * size.width
                    let y = next() * size.height
                    let r = 0.8 + next() * 2.2
                    let alpha = 0.25 + next() * 0.5
                    let rect = CGRect(x: x, y: y, width: r * 2, height: r * 2)
                    context.fill(Path(ellipseIn: rect), with: .color(Color.white.opacity(alpha)))
                }
                for _ in 0..<6 {
                    let x = next() * size.width
                    let y = next() * size.height
                    let reach = 5 + next() * 8
                    var star = Path()
                    star.move(to: CGPoint(x: x - reach, y: y))
                    star.addLine(to: CGPoint(x: x + reach, y: y))
                    star.move(to: CGPoint(x: x, y: y - reach))
                    star.addLine(to: CGPoint(x: x, y: y + reach))
                    context.stroke(star, with: .color(Color.white.opacity(0.55)), lineWidth: 1)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        case .petals:
            Canvas { context, size in
                var seed: UInt64 = 0xC4E881055011ABCD
                func next() -> Double {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    return Double((seed >> 33) & 0xFFFF) / 65535.0
                }
                for _ in 0..<22 {
                    let x = next() * size.width
                    let y = next() * size.height
                    let length = 10 + next() * 16
                    let angle = next() * Double.pi * 2
                    let alpha = 0.18 + next() * 0.32
                    var layer = context
                    layer.translateBy(x: x, y: y)
                    layer.rotate(by: .radians(angle))
                    let rect = CGRect(x: -length * 0.3, y: -length / 2, width: length * 0.6, height: length)
                    layer.fill(Path(ellipseIn: rect), with: .color(Color(red: 1.0, green: 0.78, blue: 0.86).opacity(alpha)))
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        case .dunes:
            Canvas { context, size in
                var path = Path()
                path.move(to: CGPoint(x: 0, y: size.height * 0.72))
                path.addQuadCurve(to: CGPoint(x: size.width, y: size.height * 0.64), control: CGPoint(x: size.width * 0.45, y: size.height * 0.48))
                path.addLine(to: CGPoint(x: size.width, y: size.height))
                path.addLine(to: CGPoint(x: 0, y: size.height))
                path.closeSubpath()
                context.fill(path, with: .color(Color.white.opacity(0.14)))
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        case .lanterns:
            Canvas { context, size in
                let spots: [(CGFloat, CGFloat)] = [(0.22, 0.28), (0.7, 0.22), (0.48, 0.62)]
                for spot in spots {
                    let rect = CGRect(x: size.width * spot.0, y: size.height * spot.1, width: 14, height: 22)
                    context.fill(Path(roundedRect: rect, cornerRadius: 6), with: .color(Color.white.opacity(0.22)))
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        case .rain:
            Canvas { context, size in
                for index in 0..<10 {
                    let x = size.width * (0.08 + CGFloat(index) * 0.09)
                    let y = size.height * (0.12 + CGFloat(index % 4) * 0.16)
                    var line = Path()
                    line.move(to: CGPoint(x: x, y: y))
                    line.addLine(to: CGPoint(x: x + 6, y: y + 18))
                    context.stroke(line, with: .color(Color.white.opacity(0.28)), lineWidth: 1.5)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func leaf(size: CGFloat, angle: Double, opacity: Double) -> some View {
        Image(systemName: "leaf.fill")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .rotationEffect(.degrees(angle))
            .foregroundStyle(Color.white.opacity(opacity))
    }
}
