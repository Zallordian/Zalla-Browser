import SwiftUI

/// Layout facts the Unlock sheet and the tests share, so the buy button cannot drift back into the scroll.
enum UnlockSheetLayout {
    static let pinsCallToAction = true
    static let showsThemePreview = true
    static let maxBenefitDetailLength = 110
    /// Extra space so the last Include row, Search shortcuts, clears the pinned Unlock button.
    static let scrollBottomPadding: CGFloat = 88
}

/// Upsell for Zalla Unlock. The price comes from StoreKit. The buy and restore buttons stay pinned.
struct ZallaUnlockSheet: View {
    @ObservedObject private var unlock = ZallaUnlock.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var highlight = 0

    private var packs: [ThemePack] { ThemePacks.all.filter { $0.themeID.requiresUnlock } }
    private var benefits: [ZallaUnlockBenefits.Item] { ZallaUnlockBenefits.unlockItems() }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        preview
                        header
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Includes")
                                .font(.headline)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(benefits) { item in
                                benefit(item)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, UnlockSheetLayout.scrollBottomPadding)
                }
                purchaseBar
            }
            .navigationTitle(ZallaUnlockProduct.Copy.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityHint("Closes Zalla Unlock")
                }
            }
            .task { await unlock.loadProduct() }
            .task { await cycle() }
        }
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Theme packs")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(packs.enumerated()), id: \.element.id) { index, pack in
                        previewCard(pack, highlighted: index == highlight)
                    }
                }
                .padding(.vertical, 2)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Theme pack preview")
            .accessibilityIdentifier("unlock.preview")
        }
    }

    private func previewCard(_ pack: ThemePack, highlighted: Bool) -> some View {
        let theme = ZallaTheme.theme(for: pack.themeID)
        return VStack(alignment: .leading, spacing: 8) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(theme.gradient)
                .frame(width: 112, height: 72)
                .overlay(alignment: .bottomLeading) {
                    Image(systemName: pack.symbolName)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(8)
                        .accessibilityHidden(true)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.white.opacity(highlighted && !reduceMotion ? 0.9 : 0), lineWidth: 2)
                }
            Text(pack.name)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .frame(width: 112, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(pack.name) theme pack")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(ZallaUnlockProduct.Copy.subtitle)
                .font(.subheadline.weight(.semibold))
            Text(ZallaUnlockProduct.Copy.note)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func benefit(_ item: ZallaUnlockBenefits.Item) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.symbolName)
                .font(.body.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.subheadline.weight(.semibold))
                Text(item.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var purchaseBar: some View {
        VStack(spacing: 8) {
            if unlock.isUnlocked {
                Label(ZallaUnlockProduct.Copy.unlocked, systemImage: "checkmark.seal.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            } else {
                buyControl
                Button("Restore Purchases") {
                    Task { await unlock.restore() }
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .disabled(unlock.isBusy)
                .accessibilityHint("Checks this Apple Account for an earlier purchase")
                .accessibilityIdentifier("unlock.restore")
            }
            Text(footerText)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.bar)
    }

    @ViewBuilder
    private var buyControl: some View {
        if unlock.loadState == .loading || unlock.loadState == .idle, displayPrice == nil {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .accessibilityLabel("Loading the price")
        } else if let price = displayPrice {
            Button {
                Task { await unlock.purchase() }
            } label: {
                Text(ZallaUnlockBenefits.Copy.buyTitle(price: price))
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .disabled(unlock.isBusy || (unlock.product == nil && !showsSamplePrice))
            .accessibilityHint("Buys Zalla Unlock once through the App Store")
            .accessibilityIdentifier("unlock.buy")
        } else {
            VStack(spacing: 8) {
                Text(ZallaUnlockProduct.unavailableMessage(loadFailed: unlock.loadFailed))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button(ZallaUnlockProduct.Copy.tryAgain) {
                    Task { await unlock.loadProduct() }
                }
            }
        }
    }

    /// StoreKit's price when the App Store answered. Debug preview runs show the shelf price so the button can be checked.
    private var displayPrice: String? {
        if let price = unlock.product?.displayPrice, !price.isEmpty { return price }
        if showsSamplePrice { return "$1.99" }
        return nil
    }

    private var showsSamplePrice: Bool {
        #if DEBUG
        return DebugLaunch.showsSamplePrice
        #else
        return false
        #endif
    }

    private var footerText: String {
        switch unlock.purchaseState {
        case .pending:
            return ZallaUnlockProduct.Copy.pending
        case .failed(let message), .message(let message):
            return message
        case .idle, .purchasing, .restoring:
            return "Blocking trackers and common ads, Privacy Shield, and image export stay free."
        }
    }

    private func cycle() async {
        guard !reduceMotion, packs.count > 1 else { return }
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            if Task.isCancelled { return }
            highlight = (highlight + 1) % packs.count
        }
    }
}
