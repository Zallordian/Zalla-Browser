import SwiftUI
import UIKit
import QuickLook
import UniformTypeIdentifiers
import WebKit

struct BrowserView: View {
    @ObservedObject var browser: BrowserStore
    @AppStorage("appearance") private var appearance = "System"
    @AppStorage("themeID") private var themeID = ZallaThemeID.zallaRed.rawValue
    @AppStorage("useCustomAccent") private var useCustomAccent = false
    @AppStorage("customAccentHex") private var customAccentHex = "E33B4F"
    @State private var sheet: BrowserSheet?

    private var theme: ZallaTheme {
        ZallaTheme.resolved(themeID: themeID, useCustom: useCustomAccent, customHex: customAccentHex)
    }

    var body: some View {
        Group {
            if let tab = browser.selected {
                TabContent(browser: browser, tab: tab, sheet: $sheet)
                    .id(tab.id)
            } else if browser.isBurning {
                // Burn It All draws its own label over this. Nothing else may show one underneath.
                (browser.burnPlan?.style == .fade ? Color(uiColor: .systemBackground) : Color.black)
                    .ignoresSafeArea()
            } else {
                ProgressView("Clearing browsing data...")
            }
        }
        .tint(theme.primary)
        // While a private tab is locked, VoiceOver must not read the page hidden behind the lock screen.
        .accessibilityHidden(browser.privateLocked && browser.selected?.isPrivate == true)
        .preferredColorScheme(appearance == "Dark" ? .dark : appearance == "Light" ? .light : nil)
        .sheet(item: $sheet) { item in
            NavigationStack {
                switch item {
                case .tabs: TabsView(browser: browser)
                case .library: LibraryView(browser: browser)
                case .history: LibraryView(browser: browser, startsOnHistory: true)
                case .privacyReport:
                    if let tab = browser.selected {
                        PrivacyReportView(tab: tab)
                    }
                case .sitePrivacy:
                    if let tab = browser.selected {
                        SitePrivacySheet(tab: tab)
                    }
                case .settings: SettingsView(browser: browser)
                case .menu: BrowserMenuSheet(browser: browser, sheet: $sheet)
                case .downloads: DownloadsView(browser: browser)
                case .pageZoom:
                    if let tab = browser.selected {
                        PageZoomSheet(tab: tab)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .presentationDetents(detents(for: item))
            .presentationContentInteraction(item == .menu ? .scrolls : .resizes)
            .presentationDragIndicator(.visible)
        }
        .onChange(of: browser.isBurning) { _, _ in
            // Burn It All starts and ends with no sheet open.
            sheet = nil
        }
        .onChange(of: browser.pendingQuickAction) { _, action in
            if let action { runQuickAction(action) }
        }
        .onAppear {
            if let action = browser.pendingQuickAction { runQuickAction(action) }
        }
        .overlay {
            if browser.privateLocked, browser.selected?.isPrivate == true {
                PrivateLockView(browser: browser)
            }
        }
        .overlay {
            if browser.isBurning {
                BurnOverlay(plan: browser.burnPlan ?? BurnEffectPlan.make(reduceMotion: false))
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .bottom) {
            if !browser.isBurning {
                DefaultBrowserPromptHost(theme: theme)
                    .padding(.bottom, 88)
            }
        }
        .sheet(item: $browser.imageExport) { request in
            ImageExportSheet(request: request)
                .presentationDetents([.medium, .large])
        }
        .alert("Local storage", isPresented: Binding(
            get: { browser.storageError != nil },
            set: { if !$0 { browser.storageError = nil } }
        )) {
            Button("OK") { browser.storageError = nil }
        } message: { Text(browser.storageError ?? "") }
        .alert("Translate Page", isPresented: Binding(
            get: { browser.selected?.translationMessage != nil },
            set: { if !$0 { browser.selected?.translationMessage = nil } }
        )) {
            Button("OK") { browser.selected?.translationMessage = nil }
        } message: { Text(browser.selected?.translationMessage ?? "") }
    }
}

extension BrowserView {
    /// Carries out an app icon quick action or widget link. Anything open on top (a sheet) is put away first,
    /// then the step runs. Burn only opens its confirmation.
    private func runQuickAction(_ action: QuickAction) {
        browser.pendingQuickAction = nil
        let hadSheet = sheet != nil
        if action.step != .openLibrary { sheet = nil }
        Task { @MainActor in
            // Give a closing sheet a moment before the address bar or the confirmation takes over.
            if hadSheet, action.step == .focusAddressBar || action.step == .confirmBurn {
                try? await Task.sleep(nanoseconds: 450_000_000)
            }
            switch action.step {
            case .newTab: browser.openNewTabFromQuickAction()
            case .newPrivateTab: await browser.openPrivateTab()
            case .focusAddressBar: browser.requestAddressFocus()
            case .openLibrary: sheet = .library
            case .confirmBurn: browser.burnConfirmRequest += 1
            }
        }
    }

    private func detents(for item: BrowserSheet) -> Set<PresentationDetent> {
        switch item {
        case .menu: return [.medium, .large]
        case .pageZoom: return [.height(300)]
        default: return [.large]
        }
    }
}

enum BrowserSheet: String, Identifiable {
    case tabs, library, settings, menu, downloads, pageZoom, history, privacyReport, sitePrivacy
    var id: String { rawValue }
}

private struct TabContent: View {
    @ObservedObject var browser: BrowserStore
    @ObservedObject var tab: BrowserTab
    @Binding var sheet: BrowserSheet?
    @AppStorage(SearchEngine.storageKey) private var searchEngine = SearchEngine.defaultEngine.rawValue
    @AppStorage(SearchEngine.customTemplateKey) private var customSearchTemplate = ""
    @AppStorage("themeID") private var themeID = ZallaThemeID.zallaRed.rawValue
    @AppStorage("useCustomAccent") private var useCustomAccent = false
    @AppStorage("customAccentHex") private var customAccentHex = "E33B4F"
    @AppStorage(ToolbarStyle.storageKey) private var toolbarStyleRaw = ToolbarStyle.classic.rawValue
    @AppStorage(AddressBarPlacement.storageKey) private var addressBarPlacementRaw = AddressBarPlacement.bottom.rawValue
    @AppStorage(ToolbarLayout.storageKey) private var toolbarLayoutData = Data()
    @AppStorage(SearchBarWidth.storageKey) private var searchBarWidthValue = SearchBarWidth.full
    @AppStorage(ImmersiveLayout.storageKey) private var immersiveLayout = ImmersiveLayout.defaultEnabled
    @AppStorage(BarLayout.storageKey) private var barLayoutRaw = BarLayout.defaultLayout.rawValue
    @AppStorage(PageColor.storageKey) private var statusBarMatchesPage = PageColor.defaultEnabled
    @AppStorage(ScrollChrome.underStatusBarKey) private var pageUnderStatusBarOn = ScrollChrome.underStatusBarDefault
    @AppStorage(ScrollChrome.collapseKey) private var collapseOnScrollOn = ScrollChrome.collapseDefault
    @AppStorage("appearance") private var appearance = "System"
    @AppStorage(AppBanner.storageKey) private var appBannersOn = AppBanner.defaultEnabled
    @ObservedObject private var appBannerSession = AppBannerSession.shared
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(ThemePacks.transitionsKey) private var transitionsOn = true
    @AppStorage(ThemeTransitionSpeed.storageKey) private var transitionSpeedRaw = ThemeTransitionSpeed.normal.rawValue
    @ObservedObject private var unlockState = ZallaUnlock.shared
    @AppStorage(SwipeNavigation.storageKey) private var swipeNavigationOn = true
    @State private var address = ""
    @State private var showShare = false
    @State private var showShareChoices = false
    @State private var showWebPageFormats = false
    @State private var showExportShare = false
    @State private var exportShareURL: URL?
    @State private var confirmBurn = false
    @State private var showReaderSettings = false
    @State private var readerSettings = ReaderSettings.load()
    @State private var isEditingCompactAddress = false
    @State private var isEditingClassicAddress = false
    /// Plain state, not FocusState. The address field is a UIKit view, and FocusState drops when the text changes.
    @State private var addressFocused = false

    @State private var holdKind: HoldRevealKind?
    @State private var holdItems: [HoldRevealItem] = []
    @State private var holdHighlightedID: Int?
    @State private var suppressNextNavTap = false
    @State private var holdMenuFrame: CGRect = .zero
    @State private var chromeTipMessage: String?
    @State private var holdRevealTipMessage: String?
    @State private var pendingHoldRevealTip = false
    @AppStorage(ChromeModeTips.compactSeenKey) private var hasSeenCompactTip = false
    @AppStorage(ChromeModeTips.topBarSeenKey) private var hasSeenTopBarTip = false
    @AppStorage(ChromeModeTips.holdRevealSeenKey) private var hasSeenHoldRevealTip = false
    @AppStorage(ChromeModeTips.quickActionSeenKey) private var hasSeenQuickActionTip = false
    @State private var quickActionOpen = false
    @State private var quickActionFrame: CGRect = .zero
    @State private var showSearchPageInfo = false
    @State private var suppressSearchTap = false
    @Namespace private var addressNamespace
    /// Measured heights of the floating chrome (inside the safe area) so content can scroll clear of it.
    @State private var topChromeHeight: CGFloat = 0
    @State private var bottomChromeHeight: CGFloat = 0
    /// Home indicator inset of the device, remembered while the keyboard is away (immersive layout).
    @State private var homeIndicatorInset: CGFloat = 0
    /// How far the keyboard covers the bottom of the screen. The bar follows this in the keyboard's own animation.
    @State private var keyboardOverlap: CGFloat = 0
    /// The color scheme actually applied for the status bar text. It follows `statusBarScheme`, but a switch between
    /// light and dark waits a moment so a page that flickers near mid gray does not flip the whole app back and forth.
    @State private var appliedStatusBarScheme: ColorScheme?
    /// Bumped when the page color under the clock changes, so the status bar style is applied again after a scroll.
    @State private var statusBarRefresh = 0
    /// True while the bottom toolbar is shrunk to the address pill because the page scrolled down (Build 35).
    @State private var toolbarCollapsed = false
    /// Build 44: how far the page follows a swipe on the Safari style pill.
    @State private var pageSwipeOffset: CGFloat = 0
    @AppStorage(BrowsingPolish.pillSwipeKey) private var pillSwipeOn = BrowsingPolish.pillSwipeDefault
    @AppStorage(BrowsingPolish.snapshotsKey) private var snapshotsOn = BrowsingPolish.snapshotsDefault
    @AppStorage(BrowsingPolish.hapticsKey) private var hapticsOn = BrowsingPolish.hapticsDefault
    @AppStorage(BrowsingPolish.quietAccentKey) private var quietAccentOn = BrowsingPolish.quietAccentDefault
    @AppStorage(BrowsingPolish.titleCrossfadeKey) private var titleCrossfadeOn = BrowsingPolish.titleCrossfadeDefault

    private var theme: ZallaTheme {
        ZallaTheme.resolved(themeID: themeID, useCustom: useCustomAccent, customHex: customAccentHex)
    }
    private var toolbarStyle: ToolbarStyle {
        ToolbarStyle(rawValue: toolbarStyleRaw) ?? .classic
    }
    private var addressBarPlacement: AddressBarPlacement {
        AddressBarPlacement(rawValue: addressBarPlacementRaw) ?? .bottom
    }
    private var toolbarLayout: ToolbarLayout {
        ToolbarLayout.decode(toolbarLayoutData)
    }
    /// The "Open in the app" banner to show now, if any: the page has the tag, the setting is on, and it was not dismissed.
    private var visibleAppBanner: AppBannerInfo? {
        guard appBannersOn, !addressFocused, let info = tab.appBanner,
              !appBannerSession.isDismissed(info.hostKey, isPrivate: tab.isPrivate) else { return nil }
        return info
    }

    /// Tries the app's universal link and nothing else. If the app is not installed the system refuses and
    /// nothing happens. Either way the banner goes away for this host until Zalla closes.
    private func openAppBanner(_ info: AppBannerInfo) {
        appBannerSession.dismiss(info.hostKey, isPrivate: tab.isPrivate)
        guard let target = AppBanner.openURL(for: info, pageURL: tab.url) else { return }
        UIApplication.shared.open(target, options: [.universalLinksOnly: true], completionHandler: nil)
    }

    /// What to paint above the page, and whether the status bar text should lean light or dark.
    private var statusBarPlan: PageColor.StatusBarPlan {
        PageColor.plan(
            immersive: immersiveLayout,
            matchPage: statusBarMatchesPage,
            hasPage: tab.hasPage,
            sample: tab.isReaderActive ? nil : tab.pageColor,
            appearance: appearance,
            isDark: tab.pageColorIsDark,
            underStatusBar: pageRunsUnderStatusBar
        )
    }
    /// Build 35: the page runs under a transparent status bar, like Safari, when the address bar is at the bottom.
    private var pageRunsUnderStatusBar: Bool {
        ScrollChrome.pageUnderStatusBar(
            enabled: pageUnderStatusBarOn,
            immersive: immersiveLayout,
            bottomBar: addressBarPlacement == .bottom,
            supported: ObscuredInsets.isSupported
        )
    }
    /// Whether scrolling may shrink the bottom toolbar right now.
    private var canCollapseToolbar: Bool {
        let editing = addressFocused || isEditingClassicAddress || isEditingCompactAddress
        return ScrollChrome.canCollapse(
            enabled: collapseOnScrollOn,
            bottomBar: addressBarPlacement == .bottom,
            quickAction: toolbarStyle == .quickAction,
            hasPage: tab.hasPage,
            editing: editing
        )
    }
    private var showsCollapsedToolbar: Bool {
        toolbarCollapsed && canCollapseToolbar
    }
    private var bottomBarPadding: CGFloat {
        // Build 45: the Safari style bar sits a fixed gap above the bottom of the screen, like Safari.
        if usesSafariBar {
            return SafariBarMetrics.bottomInset(collapsed: showsCollapsedToolbar, homeIndicatorInset: homeIndicatorInset)
        }
        return ScrollChrome.bottomPadding(
            collapsed: showsCollapsedToolbar,
            immersive: bottomBarFloats,
            homeIndicatorInset: homeIndicatorInset
        )
    }
    private func setToolbarCollapsed(_ collapsed: Bool) {
        guard collapsed != toolbarCollapsed else { return }
        // Build 36: one spring for the whole morph. Reduce Motion gets a plain fade (no scaling, see the modifiers).
        let animation: Animation = reduceMotion
            ? .easeInOut(duration: 0.2)
            : (usesSafariBar
                ? .spring(response: SafariBarMetrics.springResponse, dampingFraction: SafariBarMetrics.springDamping)
                : .spring(response: 0.35, dampingFraction: 0.86))
        withAnimation(animation) {
            toolbarCollapsed = collapsed
        }
    }
    /// A tap on the address bar: while collapsed it brings the full bar back, otherwise it starts editing.
    private func tapClassicAddress() {
        if showsCollapsedToolbar {
            setToolbarCollapsed(false)
        } else {
            beginClassicAddressEditing()
        }
    }
    /// Moves the bottom bar with the keyboard, using the keyboard's own duration.
    private func followKeyboard(_ note: Notification) {
        let duration = (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? NSNumber)?.doubleValue ?? 0.25
        let end = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue ?? .zero
        let overlap = KeyboardLift.overlap(screenHeight: UIScreen.main.bounds.height, keyboardMinY: end.minY)
        // Layout only. This must never write address focus, and it must ignore a repeated frame,
        // or the keyboard notification and the bar layout can feed each other until the app hangs.
        guard KeyboardLift.shouldUpdate(current: keyboardOverlap, next: overlap) else { return }
        let animation: Animation? = reduceMotion ? nil : .timingCurve(0.17, 0.59, 0.4, 1, duration: duration)
        withAnimation(animation) {
            keyboardOverlap = overlap
        }
    }

    private func setAddressFocused(_ focused: Bool) {
        guard AddressFieldFocus.changed(from: addressFocused, to: focused) else { return }
        addressFocused = focused
    }

    private func tapCompactAddress() {
        if showsCollapsedToolbar {
            setToolbarCollapsed(false)
        } else {
            beginCompactAddressEditing()
        }
    }
    /// Safe-area edges the page layer extends into. On iOS 26 the page runs under the transparent status bar.
    /// Before iOS 26 the frame still starts below the clock, because WebKit has no public obscured inset there.
    private var webSurfaceIgnoredEdges: Edge.Set {
        PageInsets.frameStartsBelowStatusBar(
            stripPainted: false,
            obscuredInsetsSupported: ObscuredInsets.isSupported
        ) ? [.bottom, .horizontal] : .all
    }
    /// A control dimension: a little smaller in the immersive layout, unchanged for the solid bars.
    private func barSize(_ value: CGFloat) -> CGFloat {
        ImmersiveLayout.size(value, immersive: immersiveLayout)
    }
    private var barIconFont: Font {
        immersiveLayout ? .subheadline.weight(.semibold) : .body.weight(.semibold)
    }
    /// Bottom inset for page content. In the immersive layout the capsule sits inside the home indicator
    /// inset the system already adds, so that slack is not counted twice.
    private var bottomContentInset: CGFloat {
        ImmersiveLayout.bottomContentInset(
            barHeight: bottomChromeHeight,
            homeIndicatorInset: homeIndicatorInset,
            immersive: bottomBarFloats
        )
    }

    /// The page, bars, and overlays. Split from `body` so the compiler type-checks the long modifier chain in two parts.
    private var pageContent: some View {
        ZStack {
            // Page layer runs edge to edge, under the chrome and into the safe areas.
            if tab.hasPage {
                WebSurface(
                    webView: tab.webView,
                    chromeInsets: UIEdgeInsets(top: topChromeHeight, left: 0, bottom: bottomContentInset, right: 0),
                    canCollapse: canCollapseToolbar,
                    isCollapsed: toolbarCollapsed,
                    onCollapseChange: { collapsed in setToolbarCollapsed(collapsed) },
                    onScrollSettle: {
                        tab.scheduleVisibleEdge(afterScreenUpdates: true)
                        statusBarRefresh += 1
                    }
                )
                // Container only: the keyboard still resizes the page like before. While the status bar strip is
                // painted the page frame starts below the clock (top safe area respected), so a site's fixed
                // header is not hidden under the strip. Otherwise edge to edge, and `PageInsets` keeps fixed
                // headers below the clock and the bars (Build 54).
                .overlay(alignment: .top) {
                    if snapshotsOn, let snapshot = tab.transitionSnapshot {
                        TransitionSnapshotView(image: snapshot)
                    }
                }
                .animation(.easeOut(duration: 0.18), value: tab.transitionSnapshot)
                .offset(x: pageSwipeOffset)
                .ignoresSafeArea(.container, edges: webSurfaceIgnoredEdges)
            } else {
                NewTabView(
                    browser: browser,
                    tab: tab,
                    onOpenLibrary: { sheet = .library },
                    onOpenTabs: { sheet = .tabs },
                    onBurn: { confirmBurn = true },
                    onPrivateTab: { Task { await browser.openPrivateTab() } },
                    onPrivacyReport: { sheet = .privacyReport },
                    onReader: { tab.toggleReaderMode(dark: colorScheme == .dark) },
                    onFind: { tab.findOnPage() },
                    onDesktop: { tab.toggleDesktopSite() },
                    onDownloads: { sheet = .downloads },
                    onHistory: { sheet = .history },
                    onSettings: { sheet = .settings },
                    onShare: { showShareChoices = true },
                    onSelectTab: { chosen in browser.selectedID = chosen.id },
                    bottomChromeInset: bottomContentInset
                )
                .fadesInOnAppear()
                .safeAreaPadding(.top, topChromeHeight)
                .overlay(alignment: .trailing) { newTabForwardSwipe }
                .offset(x: pageSwipeOffset)
            }

            if pageSwipeOffset != 0 {
                TabSwipeNeighbor(
                    image: swipeNeighbor(for: Double(pageSwipeOffset))?.previewImage,
                    offset: pageSwipeOffset,
                    width: UIScreen.main.bounds.width
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }

            #if DEBUG
            if DebugLaunch.forcesPrivateLock, tab.isPrivate, !browser.privateLocked {
                VStack {
                    HStack {
                        Spacer()
                        Button("Lock private tabs") { browser.lockPrivateTabsIfNeeded() }
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(.regularMaterial, in: Capsule())
                    }
                    Spacer()
                }
                .padding(.top, topChromeHeight + 8)
                .padding(.trailing, 12)
            }
            #endif

            if let fallback = tab.httpsFallback {
                ZStack {
                    Color(uiColor: .systemBackground)
                        .ignoresSafeArea()
                    HTTPSFallbackView(
                        host: fallback.host,
                        theme: theme,
                        onGoBack: { tab.leaveHTTPSFallback() },
                        onContinue: { tab.continueOverHTTP() }
                    )
                    .safeAreaPadding(.top, topChromeHeight)
                    .safeAreaPadding(.bottom, bottomContentInset)
                }
            }

            if let failure = tab.pageError {
                ZStack {
                    Color(uiColor: .systemBackground)
                        .ignoresSafeArea()
                    FriendlyErrorView(
                        error: failure,
                        theme: theme,
                        onRetry: { tab.retryFailedPage() },
                        onDismiss: { tab.dismissError() }
                    )
                    .safeAreaPadding(.top, topChromeHeight)
                    .safeAreaPadding(.bottom, bottomContentInset)
                }
            }

            Group {
                if tab.isPickingElement {
                    ElementPickerBanner(onCancel: { tab.cancelElementPicker() })
                        .padding(.top, topChromeHeight + 8)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .transition(.opacity)
                }
            }
            .motion(.fade, value: tab.isPickingElement)
            .zIndex(5)

            // Only while a PDF control or download notice is on screen. An empty stretched frame
            // here covered Home search.
            if tab.isShowingPDF || tab.downloadNotice != nil {
                VStack(spacing: 0) {
                    PDFTabActions(browser: browser, tab: tab)
                        .padding(.top, topChromeHeight + 8)
                    Spacer(minLength: 0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .zIndex(5)
            }

            ThemeTransitionOverlay(
                plan: ThemePacks.activeTransition(
                    themeID: themeID,
                    useCustomAccent: useCustomAccent,
                    unlocked: unlockState.isUnlocked,
                    enabled: transitionsOn,
                    reduceMotion: reduceMotion,
                    speed: ThemeTransitionSpeed(stored: transitionSpeedRaw)
                ),
                pulse: tab.refreshPulse
            )
            .zIndex(4)

            chromeLayer

            PageTranslationHost(tab: tab, requestID: $tab.translationRequest)
                .allowsHitTesting(false)

            if tab.isPageTranslated {
                VStack {
                    Spacer()
                    TranslationBanner { tab.revertTranslation() }
                        .padding(.bottom, bottomContentInset + 12)
                }
                .zIndex(7)
            }

            if tab.isReaderActive {
                VStack {
                    HStack {
                        Spacer()
                        Button {
                            readerSettings = ReaderSettings.load()
                            showReaderSettings = true
                        } label: {
                            Text("Aa")
                                .font(.headline)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(.regularMaterial, in: Capsule())
                        }
                        .accessibilityLabel("Reader settings")
                    }
                    .padding(.top, topChromeHeight + 8)
                    .padding(.trailing, 12)
                    Spacer()
                }
                .zIndex(7)
            }

            if showReaderSettings, tab.isReaderActive {
                VStack {
                    Spacer()
                    ReaderSettingsView(settings: $readerSettings) {
                        tab.reloadReader(settings: readerSettings)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, bottomContentInset + 12)
                    Button("Done") { showReaderSettings = false }
                        .font(.subheadline.weight(.semibold))
                        .padding(.bottom, 8)
                }
                .zIndex(8)
            }

            Group {
                if let toast = tab.toast {
                    Text(toast)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: Capsule())
                        .shadow(color: .black.opacity(0.2), radius: 8, y: 2)
                        .padding(.top, topChromeHeight + 56)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .transition(.opacity.combined(with: .offset(y: -8)))
                        .allowsHitTesting(false)
                }
            }
            .motion(.pop, value: tab.toast)
            .zIndex(6)

            if holdKind != nil, !holdItems.isEmpty {
                holdRevealOverlay
            }

            if quickActionOpen, toolbarStyle == .quickAction {
                QuickActionFan(
                    anchor: quickActionFrame,
                    placement: addressBarPlacement,
                    theme: theme,
                    entries: quickActionEntries,
                    onDismiss: { withMotion(.fade, reduceMotion: reduceMotion) { quickActionOpen = false } }
                )
                .transition(.opacity)
                .zIndex(15)
            }
        }
        .background(pageGutter.ignoresSafeArea())
        // Clock and battery follow the page. The strip itself stays transparent, with no color fill and no fade.
        .background(StatusBarStyleHost(style: statusBarIconStyle, refresh: statusBarRefresh))
        .onAppear { syncUnderPageColor() }
        .onChange(of: tab.pageColor) { _, _ in
            syncUnderPageColor()
            statusBarRefresh += 1
        }
        .background {
            // Reads the device bottom inset (home indicator) for the immersive layout.
            GeometryReader { geo in
                Color.clear.preference(key: HomeIndicatorInsetKey.self, value: geo.safeAreaInsets.bottom)
            }
            .allowsHitTesting(false)
        }
        .onPreferenceChange(HomeIndicatorInsetKey.self) { value in
            if let inset = ImmersiveLayout.homeIndicatorInset(fromSafeAreaBottom: value) {
                homeIndicatorInset = inset
            }
        }
        .onChange(of: tab.url) { _, url in
            // A new page starts with the full toolbar.
            setToolbarCollapsed(false)
            if !addressFocused {
                address = url?.absoluteString ?? ""
                isEditingClassicAddress = false
            }
        }
        .onChange(of: browser.addressFocusRequestedAt) { _, _ in startAddressFocusRequest() }
        .onChange(of: tab.canGoBack) { was, now in
            // Build 44: one light tap when Back first shows up in the Safari style bar.
            if usesSafariBar, BrowsingHaptic.backAppeared(was: was, now: now, sameTab: true) {
                BrowsingHaptic.play(.backAppeared, enabled: hapticsOn)
            }
        }
        .onAppear { slideInAfterTabSwipe() }
        // Build 39: a keyboard for a field on the page brings the full toolbar back, like address editing does.
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            setToolbarCollapsed(false)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            followKeyboard(note)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { note in
            followKeyboard(note)
        }
        .onChange(of: browser.burnConfirmRequest) { _, _ in confirmBurn = true }
        .onChange(of: addressFocused) { _, focused in
            ReviewPrompt.addressEditing = focused || isEditingClassicAddress || isEditingCompactAddress
            if focused {
                setToolbarCollapsed(false)
                if toolbarStyle == .classic {
                    isEditingClassicAddress = true
                    address = AddressDisplay.editingText(url: tab.url).isEmpty ? address : AddressDisplay.editingText(url: tab.url)
                    if address.isEmpty {
                        address = tab.url?.absoluteString ?? ""
                    }
                }
            } else {
                if isEditingCompactAddress {
                    // Collapse Compact chrome when the field resigns (submit, cancel, or blur).
                    withMotion(.bar, reduceMotion: reduceMotion) {
                        isEditingCompactAddress = false
                    }
                    address = tab.url?.absoluteString ?? ""
                }
                if isEditingClassicAddress {
                    isEditingClassicAddress = false
                    address = tab.url?.absoluteString ?? ""
                }
            }
        }
        .onAppear {
            address = tab.url?.absoluteString ?? ""
            startAddressFocusRequest()
            if toolbarStyle == .compact, !hasSeenCompactTip {
                chromeTipMessage = ChromeModeTips.compactMessage
            } else if toolbarStyle == .quickAction, !hasSeenQuickActionTip {
                chromeTipMessage = ChromeModeTips.quickActionMessage
            } else if addressBarPlacement == .top, !hasSeenTopBarTip {
                chromeTipMessage = ChromeModeTips.topBarMessage
            }
        }
        .confirmationDialog("Share", isPresented: $showShareChoices, titleVisibility: .visible) {
            Button("Share Link") { showShare = true }
            Button("Print") { printCurrentPage() }
                .disabled(!tab.hasPage)
            Button("Save as PDF") { saveCurrentPage(.pdf) }
                .disabled(!tab.hasPage)
            Button("Save as Web Page") { showWebPageFormats = true }
                .disabled(!tab.hasPage)
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Save as Web Page", isPresented: $showWebPageFormats, titleVisibility: .visible) {
            Button("Web Archive") { saveCurrentPage(.webArchive) }
            Button("HTML") { saveCurrentPage(.html) }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $showShare) {
            if let url = tab.url { ActivityShareSheet(items: [url]) }
        }
        .sheet(isPresented: $showExportShare) {
            if let exportShareURL {
                ActivityShareSheet(items: [exportShareURL])
            }
        }
        .flameConfirmation(isPresented: $confirmBurn, browser: browser)
    }

    private func printCurrentPage() {
        PageExportActions.printPage(in: tab)
    }

    private func saveCurrentPage(_ format: PageSaveFormat) {
        Task { @MainActor in
            guard let file = await PageExportActions.export(format, in: tab, store: browser) else { return }
            exportShareURL = file
            showExportShare = true
        }
    }

    var body: some View {
        pageContent
        .alert(tab.externalPrompt?.title ?? "Open this link?", isPresented: Binding(
            get: { tab.externalPrompt != nil },
            set: { if !$0 { tab.dismissExternalPrompt() } }
        )) {
            let prompt = tab.externalPrompt
            Button(prompt?.confirmTitle ?? "Open") {
                tab.openExternalPrompt(prompt)
            }
            Button("Cancel", role: .cancel) { tab.dismissExternalPrompt() }
        }
        .alert("Compact toolbar", isPresented: Binding(
            get: { chromeTipMessage == ChromeModeTips.compactMessage },
            set: { if !$0 { chromeTipMessage = nil; hasSeenCompactTip = true } }
        )) {
            Button("Got it") { chromeTipMessage = nil; hasSeenCompactTip = true }
        } message: {
            Text(ChromeModeTips.compactMessage)
        }
        .alert("Quick Action", isPresented: Binding(
            get: { chromeTipMessage == ChromeModeTips.quickActionMessage },
            set: { if !$0 { chromeTipMessage = nil; hasSeenQuickActionTip = true } }
        )) {
            Button("Got it") { chromeTipMessage = nil; hasSeenQuickActionTip = true }
        } message: {
            Text(ChromeModeTips.quickActionMessage)
        }
        .alert("Address bar on top", isPresented: Binding(
            get: { chromeTipMessage == ChromeModeTips.topBarMessage },
            set: { if !$0 { chromeTipMessage = nil; hasSeenTopBarTip = true } }
        )) {
            Button("Got it") { chromeTipMessage = nil; hasSeenTopBarTip = true }
        } message: {
            Text(ChromeModeTips.topBarMessage)
        }
        .alert("History peek", isPresented: Binding(
            get: { holdRevealTipMessage != nil },
            set: { if !$0 { holdRevealTipMessage = nil; hasSeenHoldRevealTip = true } }
        )) {
            Button("Got it") { holdRevealTipMessage = nil; hasSeenHoldRevealTip = true }
        } message: {
            Text(holdRevealTipMessage ?? ChromeModeTips.holdRevealMessage)
        }
        .onChange(of: toolbarStyleRaw) { _, newValue in
            quickActionOpen = false
            if newValue == ToolbarStyle.compact.rawValue, !hasSeenCompactTip {
                chromeTipMessage = ChromeModeTips.compactMessage
            } else if newValue == ToolbarStyle.quickAction.rawValue, !hasSeenQuickActionTip {
                chromeTipMessage = ChromeModeTips.quickActionMessage
            }
        }
        .onChange(of: addressBarPlacementRaw) { _, newValue in
            quickActionOpen = false
            if newValue == AddressBarPlacement.top.rawValue, !hasSeenTopBarTip {
                chromeTipMessage = ChromeModeTips.topBarMessage
            }
        }
    }

    /// Floating chrome over the page. Empty space between the bars passes touches through to the page.
    private var chromeLayer: some View {
        VStack(spacing: 0) {
            // Everything stacked at the top: the app banner, then a top address bar. Its height is what content
            // insets measure.
            VStack(spacing: 0) {
                if let banner = visibleAppBanner {
                    AppBannerView(
                        info: banner,
                        accent: theme.primary,
                        onOpen: { openAppBanner(banner) },
                        onDismiss: { appBannerSession.dismiss(banner.hostKey, isPrivate: tab.isPrivate) }
                    )
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
                if addressBarPlacement == .top {
                    topChrome
                        .padding(.top, immersiveLayout ? ImmersiveLayout.topGap : 0)
                        .solidHitArea(!immersiveLayout)
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: visibleAppBanner)
            .background(ChromeHeightReader(key: TopChromeHeightKey.self))
            // The gap between the bars is not a control. Let Home search and the page take the tap.
            Spacer(minLength: 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            if let error = tab.errorMessage {
                // Build 39: the notice always draws above the toolbar and pill, and keeps its full height when the
                // keyboard leaves little room (the space above it gives way first).
                errorBanner(error)
                    .layoutPriority(1)
                    .zIndex(1)
            }
            if addressFocused, address.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2 {
                SearchSuggestionBox(
                    query: address,
                    engine: SearchEngine(rawValue: searchEngine) ?? .brave
                ) { pick in
                    address = pick
                    submitAddress()
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 6)
            }
            Group {
                if addressBarPlacement == .bottom {
                    bottomChrome
                        .simultaneousGesture(pillSwipeGesture, including: pillSwipeActive ? .all : .subviews)
                } else if toolbarStyle == .classic {
                    classicNavOnly
                }
            }
            // The controls sit above the home indicator, clear of the rounded corners.
            // Build 37: while collapsed the pill also rises clear of the home indicator, in the same spring.
            .padding(.bottom, keyboardOverlap > 0 ? keyboardOverlap + 8 : bottomBarPadding)
            // Solid bars own their whole band. Floating controls only catch touches on themselves,
            // so the page stays live in the gaps between them.
            .solidHitArea(!bottomBarFloats)
            .background(ChromeHeightReader(key: BottomChromeHeightKey.self))
        }
        // Immersive: the bar group runs to the physical bottom edge. Keyboard lift is applied explicitly
        // so the bar moves once, with the keyboard, instead of jumping and then settling.
        .ignoresSafeArea(.container, edges: bottomBarFloats ? .bottom : [])
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .onPreferenceChange(TopChromeHeightKey.self) { topChromeHeight = $0 }
        .onPreferenceChange(BottomChromeHeightKey.self) { height in
            // While the bar is collapsed the page keeps the full bar's inset, so the end of the page never
            // hides behind the bar and the scroll range does not jump when it changes size.
            if !showsCollapsedToolbar { bottomChromeHeight = height }
        }
    }

    private func errorBanner(_ error: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(error)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                Button("Reload") {
                    tab.dismissError()
                    tab.webView.reload()
                }
                .font(.caption.weight(.semibold))
                Button("Stay on page") {
                    tab.dismissError()
                }
                .font(.caption.weight(.semibold))
                Spacer(minLength: 0)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private var holdRevealOverlay: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.28)
                .ignoresSafeArea()
                .onTapGesture { dismissHoldReveal() }

            HoldRevealMenu(items: holdItems, highlightedID: holdHighlightedID) { item in
                    commitHoldReveal(id: item.id)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, addressBarPlacement == .top ? 36 : 110)
                .background(
                    GeometryReader { geo in
                        Color.clear.preference(key: HoldMenuFrameKey.self, value: geo.frame(in: .global))
                    }
                )
                .onPreferenceChange(HoldMenuFrameKey.self) { holdMenuFrame = $0 }
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .global)
                        .onChanged { value in
                            holdHighlightedID = HoldRevealMenu.highlightedID(
                                at: value.location,
                                items: holdItems,
                                in: UIScreen.main.bounds,
                                menuFrame: holdMenuFrame
                            ) ?? holdHighlightedID
                        }
                        .onEnded { value in
                            let id = HoldRevealMenu.highlightedID(
                                at: value.location,
                                items: holdItems,
                                in: UIScreen.main.bounds,
                                menuFrame: holdMenuFrame
                            ) ?? holdHighlightedID
                            if let id {
                                commitHoldReveal(id: id)
                            } else {
                                dismissHoldReveal()
                            }
                        }
                )
        }
        .transition(.opacity)
        .zIndex(20)
    }

    /// A thin strip on the right edge of the new tab page. Swiping in from it goes forward to the page this tab
    /// stepped back from. Only present when there is a page to go forward to.
    @ViewBuilder
    private var newTabForwardSwipe: some View {
        if swipeNavigationOn, tab.canGoForward {
            Color.clear
                .frame(width: 24)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 12)
                        .onEnded { value in
                            if EdgeSwipe.shouldCommit(translation: Double(value.translation.width), velocity: 0, side: .right) {
                                ZallaHaptics.play(.selection, enabled: hapticsOn)
                                tab.goForward()
                            }
                        }
                )
                .accessibilityHidden(true)
        }
    }

    private func beginHoldReveal(_ kind: HoldRevealKind) {
        let history: [HistoryListItem]
        switch kind {
        case .back: history = tab.backHistoryItems()
        case .forward: history = tab.forwardHistoryItems()
        }
        guard !history.isEmpty else { return }
        suppressNextNavTap = true
        holdKind = kind
        holdItems = history.map { HoldRevealItem(id: $0.id, title: $0.title, subtitle: $0.host) }
        holdHighlightedID = holdItems.first?.id
        ZallaHaptics.play(.medium, enabled: hapticsOn)
        if !hasSeenHoldRevealTip {
            pendingHoldRevealTip = true
        }
    }

    private func commitHoldReveal(id: Int) {
        guard let kind = holdKind,
              let match = (kind == .back ? tab.backHistoryItems() : tab.forwardHistoryItems())
                .first(where: { $0.id == id }) else {
            dismissHoldReveal()
            return
        }
        tab.goToHistoryListItem(match, direction: kind)
        dismissHoldReveal()
    }

    private func dismissHoldReveal() {
        holdKind = nil
        holdItems = []
        holdHighlightedID = nil
        holdMenuFrame = .zero
        if pendingHoldRevealTip, !hasSeenHoldRevealTip {
            pendingHoldRevealTip = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                holdRevealTipMessage = ChromeModeTips.holdRevealMessage
            }
        } else {
            pendingHoldRevealTip = false
        }
    }

    @ViewBuilder
    private var topChrome: some View {
        switch toolbarStyle {
        case .classic:
            classicAddressBlock(includeNav: false)
                .padding(.horizontal, ImmersiveLayout.controlSideInset)
                .padding(.top, immersiveLayout ? 0 : 8)
                .padding(.bottom, immersiveLayout ? 6 : 8)
        case .compact:
            compactToolbar
        case .quickAction:
            quickActionToolbar
        }
    }

    @ViewBuilder
    private var bottomChrome: some View {
        if usesSafariBar {
            safariToolbar
        } else {
            legacyBottomChrome
        }
    }

    @ViewBuilder
    private var legacyBottomChrome: some View {
        switch toolbarStyle {
        case .classic:
            classicToolbar
        case .compact:
            compactToolbar
        case .quickAction:
            quickActionToolbar
        }
    }

    private var classicToolbar: some View {
        VStack(spacing: 10) {
            classicAddressBlock(includeNav: true)
        }
        .padding(.horizontal, ImmersiveLayout.controlSideInset)
        .padding(.top, immersiveLayout ? 0 : 10)
        .padding(.bottom, immersiveLayout ? 0 : 6)
    }

    private var classicNavOnly: some View {
        VStack(spacing: 0) {
            classicNavRow
        }
        .padding(.horizontal, ImmersiveLayout.controlSideInset)
        .padding(.top, immersiveLayout ? 0 : 8)
        .padding(.bottom, immersiveLayout ? 0 : 6)
    }

    private var statusBarScheme: ColorScheme? {
        guard appearance == "System" else { return nil }
        switch statusBarPlan.schemeOverride {
        case .some(.dark): return .dark
        case .some(.light): return .light
        case .none: return nil
        }
    }

    /// Moves to the wanted status bar scheme at once when switching to or from "no override", and after a short wait
    /// when switching between light and dark. A newer wanted scheme cancels the wait.
    @MainActor
    private func applyStatusBarScheme() async {
        let target = statusBarScheme
        if target == nil || appliedStatusBarScheme == nil {
            appliedStatusBarScheme = target
            return
        }
        try? await Task.sleep(nanoseconds: 200_000_000)
        if Task.isCancelled { return }
        appliedStatusBarScheme = target
    }

    /// Nothing is painted behind the page. A sampled page color here showed up as a solid band behind the
    /// status bar and the floating bottom bar. Overscroll still uses the page color on the web view itself.
    private var pageGutter: Color { Color.clear }

    private func syncUnderPageColor() {
        PageBackdrop.apply(sample: tab.pageColor, to: tab.webView)
    }

    /// Clock and battery glyphs. `.dark` means a dark page, so the glyphs are light.
    private var statusBarIconStyle: UIStatusBarStyle {
        switch statusBarPlan.schemeOverride {
        case .dark: return .lightContent
        case .light: return .darkContent
        case nil: return appearance == "Light" ? .darkContent : .lightContent
        }
    }

    @ViewBuilder
    private func classicAddressBlock(includeNav: Bool) -> some View {
        VStack(spacing: showsCollapsedToolbar ? 0 : 10) {
            if tab.isLoading {
                TabProgressBar(progress: tab.loadProgress, tint: theme.primary)
                    .accessibilityLabel("Page loading")
            }
            classicAddressField
            if includeNav {
                // Build 36: while collapsed the buttons fade and shrink away in place; the row stays in the hierarchy.
                classicNavRow
                    .modifier(CollapsingControls(collapsed: showsCollapsedToolbar, reduceMotion: reduceMotion, zeroWidth: false))
            }
        }
    }

    private var classicAddressField: some View {
        HStack(spacing: showsCollapsedToolbar ? 0 : 10) {
            // Build 37: the lock steps aside while collapsed so the domain sits in the middle of the pill.
            classicAddressLeading
                .modifier(CollapsingControls(collapsed: showsCollapsedToolbar, reduceMotion: reduceMotion, zeroWidth: true))
            if addressFocused || isEditingClassicAddress {
                AddressSelectAllField(
                    placeholder: "Search or enter a website",
                    text: $address,
                    wantsFocus: addressFocused,
                    onFocusChange: { setAddressFocused($0) },
                    onSubmit: { submitAddress() },
                    accessibilityLabel: "Search or website address"
                )
                .onAppear {
                    if isEditingClassicAddress || isEditingCompactAddress {
                        setAddressFocused(true)
                    }
                }
            } else {
                Text(AddressDisplay.collapsedLabel(url: tab.url, hasPage: tab.hasPage))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: showsCollapsedToolbar ? .center : .leading)
                    .contentShape(Rectangle())
                    .onTapGesture { tapClassicAddress() }
                    .accessibilityLabel("Address, \(AddressDisplay.collapsedLabel(url: tab.url, hasPage: tab.hasPage))")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint("Shows the full URL for editing")
                    .accessibilityIdentifier("address.bar")
            }
            Button {
                tab.reloadOrStop()
            } label: {
                Image(systemName: tab.isLoading ? "xmark" : "arrow.clockwise")
                    .contentTransition(.symbolEffect(.replace))
                    .motion(.pop, value: tab.isLoading)
            }
            .accessibilityLabel(tab.isLoading ? "Stop loading" : "Reload")
            .accessibilityIdentifier("address.reload")
            .frame(minWidth: 44, minHeight: 44)
            .modifier(CollapsingControls(collapsed: showsCollapsedToolbar, reduceMotion: reduceMotion, zeroWidth: true))
        }
        .padding(.leading, 16)
        .padding(.trailing, showsCollapsedToolbar ? 16 : 6)
        .frame(minHeight: showsCollapsedToolbar ? barSize(38) : barSize(52))
        .modifier(ClassicAddressSurface(immersive: immersiveLayout, isDark: colorScheme == .dark))
        .contentShape(Capsule())
        .motion(.bar, value: addressFocused || isEditingClassicAddress)
        .onTapGesture {
            if !(addressFocused || isEditingClassicAddress) {
                tapClassicAddress()
            }
        }
        // The width slider only narrows the resting bar; editing uses the full width.
        .searchBarWidth(addressFocused || isEditingClassicAddress ? SearchBarWidth.full : searchBarWidthValue)
        .modifier(CollapsingAddressBar(collapsed: showsCollapsedToolbar, reduceMotion: reduceMotion))
    }

    /// Classic button row, built from the customizable toolbar layout.
    private var classicNavRow: some View {
        HStack {
            ForEach(Array(toolbarLayout.classic.enumerated()), id: \.element) { index, kind in
                if index > 0 {
                    Spacer()
                }
                classicItem(kind)
                    .modifier(FloatingCircle(
                        size: barSize(48),
                        active: true,
                        isDark: colorScheme == .dark
                    ))
            }
        }
    }

    @ViewBuilder
    private func classicItem(_ kind: ToolbarItemKind) -> some View {
        switch kind {
        case .back:
            holdNavButton(
                label: "Back",
                icon: "chevron.left",
                enabled: tab.canGoBack,
                kind: .back
            ) { tab.goBack() }
        case .forward:
            holdNavButton(
                label: "Forward",
                icon: "chevron.right",
                enabled: tab.canGoForward,
                kind: .forward
            ) { tab.goForward() }
        case .share:
            control("Share page", icon: "square.and.arrow.up") { showShareChoices = true }.disabled(tab.url == nil)
        case .tabs:
            tabsButton
        case .menu:
            Button { sheet = .menu } label: {
                Image(systemName: immersiveLayout ? "ellipsis" : "ellipsis.circle").font(.title3)
                    .frame(minWidth: barSize(44), minHeight: barSize(44))
            }
            .accessibilityLabel("Browser menu")
        default:
            control(toolbarTitle(kind), icon: toolbarSymbol(kind)) { performToolbarItem(kind) }
                .disabled(!isToolbarItemEnabled(kind))
        }
    }

    // MARK: - Customizable toolbar items

    private func isToolbarItemEnabled(_ kind: ToolbarItemKind) -> Bool {
        switch kind {
        case .back: return tab.canGoBack
        case .forward: return tab.canGoForward
        case .reload, .reader, .find, .desktopSite, .pageZoom: return tab.hasPage
        case .share, .addBookmark: return tab.url != nil
        default: return true
        }
    }

    private func toolbarTitle(_ kind: ToolbarItemKind) -> String {
        switch kind {
        case .reload: return tab.isLoading ? "Stop" : kind.title
        case .reader: return tab.isReaderActive ? "Exit Reader" : kind.title
        case .desktopSite: return tab.prefersDesktopSite ? "Mobile Site" : kind.title
        default: return kind.title
        }
    }

    private func toolbarSymbol(_ kind: ToolbarItemKind) -> String {
        switch kind {
        case .reload: return tab.isLoading ? "xmark" : kind.symbolName
        case .desktopSite: return tab.prefersDesktopSite ? "iphone" : kind.symbolName
        default: return kind.symbolName
        }
    }

    private func performToolbarItem(_ kind: ToolbarItemKind) {
        switch kind {
        case .address: beginCompactAddressEditing()
        case .back: tab.goBack()
        case .forward: tab.goForward()
        case .reload:
            tab.reloadOrStop()
        case .share: showShareChoices = true
        case .tabs: sheet = .tabs
        case .newTab: browser.addTab()
        case .bookmarks: sheet = .library
        case .addBookmark: browser.bookmark(tab)
        case .reader: tab.toggleReaderMode(dark: colorScheme == .dark)
        case .find: tab.findOnPage()
        case .desktopSite: tab.toggleDesktopSite()
        case .pageZoom: sheet = .pageZoom
        case .downloads: sheet = .downloads
        case .burn: confirmBurn = true
        case .menu: sheet = .menu
        }
    }

    @ViewBuilder
    private var classicAddressLeading: some View {
        if addressFocused || isEditingClassicAddress || !tab.hasPage {
            Image(systemName: tab.isPrivate ? "eye.slash" : "magnifyingglass")
                .foregroundStyle(.secondary)
        } else {
            connectionSecurityAffordance(font: .footnote, textFont: .caption.weight(.semibold))
        }
    }

    @ViewBuilder
    private func connectionSecurityAffordance(font: Font, textFont: Font) -> some View {
        let security = ConnectionSecurity.evaluate(
            url: tab.url,
            hasPage: tab.hasPage,
            hasOnlySecureContent: tab.hasOnlySecureContent
        )
        switch security {
        case .secure, .notSecure:
            Button {
                sheet = .sitePrivacy
            } label: {
                if security == .secure {
                    Image(systemName: "lock.fill")
                        .font(font)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Not Secure")
                        .font(textFont)
                        .foregroundStyle(.orange)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(security.accessibilityLabel ?? "Connection")
            .accessibilityHint("Shows what Zalla did on this site and the switches for it")
            .accessibilityIdentifier("site.privacy")
        case .none:
            EmptyView()
        }
    }

    /// Whether the address field has focus and something really holds the keyboard.
    private var addressKeyboardIsUp: Bool {
        SearchFocus.isSatisfied(fieldFocused: addressFocused, keyboardHolderExists: UIResponder.currentFirstResponder() != nil)
    }

    /// The Search action (app icon or widget). The request can arrive before this screen exists (cold launch) or
    /// while Zalla is not active yet, so ask, check, and ask again until the keyboard is up or the request expires.
    private func startAddressFocusRequest() {
        guard SearchFocus.isPending(requestedAt: browser.addressFocusRequestedAt, now: Date()) else { return }
        Task { @MainActor in
            for _ in 0..<SearchFocus.maxAttempts {
                let pending = SearchFocus.isPending(requestedAt: browser.addressFocusRequestedAt, now: Date())
                guard pending else { return }
                if SearchFocus.shouldAsk(pending: pending, isActive: UIApplication.shared.applicationState == .active) {
                    focusAddressBarFromOutside()
                }
                try? await Task.sleep(nanoseconds: SearchFocus.retryNanoseconds)
                if addressKeyboardIsUp {
                    browser.addressFocusRequestedAt = nil
                    return
                }
            }
        }
    }

    /// Puts the cursor in whichever address bar this toolbar style has.
    private func focusAddressBarFromOutside() {
        if addressFocused {
            // Focus was set while the keyboard could not show yet. Set it again.
            if UIResponder.currentFirstResponder() == nil {
                addressFocused = false
                focusAddressFieldSelectingAll()
            }
            return
        }
        switch toolbarStyle {
        case .compact: beginCompactAddressEditing()
        case .quickAction: beginQuickActionAddressEditing()
        case .classic: beginClassicAddressEditing()
        }
    }

    private func beginClassicAddressEditing() {
        address = AddressDisplay.editingText(url: tab.url)
        isEditingClassicAddress = true
        focusAddressFieldSelectingAll()
    }

    /// Focuses the address field after it enters the hierarchy. The field selects the whole URL on that focus.
    private func focusAddressFieldSelectingAll() {
        DispatchQueue.main.async {
            addressFocused = true
        }
    }

    // MARK: - Quick Action chrome

    /// Quick Action: outlined search pill on the left, crimson center control, tabs button on the right.
    /// Both sides are equal-width containers so the center control stays centered.
    /// Tapping the center control fans out Back, Forward, Reload, Tabs, New Tab, and Share. Menu is a
    /// toolbar button beside Tabs (on the outer edge by default), placed by Customize Toolbar.
    /// Tapping the search pill, or pressing and holding the center control, opens address editing.
    private var quickActionToolbar: some View {
        VStack(spacing: 8) {
            if tab.isLoading {
                TabProgressBar(progress: tab.loadProgress, tint: theme.primary).padding(.horizontal, 24)
            }
            if isEditingCompactAddress {
                // Reuse the Compact editing pill so focus, submit, and cancel behave the same.
                // The matched geometry lets the search pill grow into the full-width editor.
                compactPill
                    .matchedGeometryEffect(id: "quickActionAddress", in: addressNamespace)
                    .padding(.horizontal, ImmersiveLayout.controlSideInset)
            } else {
                HStack(spacing: 12) {
                    quickActionSearchPill
                        .matchedGeometryEffect(id: "quickActionAddress", in: addressNamespace)
                        .searchBarWidth(searchBarWidthValue)
                        .frame(maxWidth: .infinity)
                    quickActionButton
                    HStack(spacing: 8) {
                        Spacer(minLength: 0)
                        ForEach(toolbarLayout.quickActionBar) { kind in
                            quickActionBarItem(kind)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, ImmersiveLayout.controlSideInset)
            }
        }
        .padding(.top, immersiveLayout ? 0 : 6)
        .padding(.bottom, immersiveLayout ? 0 : 8)
    }

    /// Outlined search pill: clear fill with a faint accent tint, accent capsule stroke matching the
    /// tabs button, accent magnifier, and the host (with the lock or Not Secure indicator) or Search.
    /// Press and hold to peek the full page title and host without opening the editor.
    private var quickActionSearchPill: some View {
        Button {
            if suppressSearchTap {
                suppressSearchTap = false
                return
            }
            beginQuickActionAddressEditing()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(theme.primary)
                if tab.hasPage {
                    connectionSecurityAffordance(font: .caption2, textFont: .caption2.weight(.semibold))
                }
                Text(AddressDisplay.quickActionPillLabel(title: compactTitle, url: tab.url, hasPage: tab.hasPage))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(height: barSize(36))
            .modifier(QuickActionPillSurface(immersive: immersiveLayout, tint: theme.primary))
            .overlay(Capsule(style: .continuous).stroke(theme.primary, lineWidth: 1.7))
            .frame(minHeight: barSize(44))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.4).onEnded { _ in showQuickActionPageInfo() }
        )
        .overlay(alignment: addressBarPlacement == .top ? .topLeading : .bottomLeading) {
            if showSearchPageInfo, tab.hasPage {
                quickActionPageInfoBubble
                    .offset(y: addressBarPlacement == .top ? 52 : -52)
                    .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: addressBarPlacement == .top ? .topLeading : .bottomLeading)))
            }
        }
        .accessibilityLabel("Search or enter address")
        .accessibilityValue(quickActionPageAccessibilityValue)
        .accessibilityHint("Opens the address field")
        .accessibilityIdentifier("address.bar")
    }

    /// Current page for VoiceOver: title first, then host.
    private var quickActionPageAccessibilityValue: String {
        AddressDisplay.pageSummary(title: compactTitle, url: tab.url, hasPage: tab.hasPage)
    }

    private var quickActionPageInfoBubble: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(compactTitle)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(2)
            if let host = AddressDisplay.friendlyHost(from: tab.url) {
                HStack(spacing: 4) {
                    connectionSecurityAffordance(font: .caption2, textFont: .caption2.weight(.semibold))
                    Text(host)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(width: 230, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func showQuickActionPageInfo() {
        // On a new tab there is nothing to show, so let the tap open the editor as usual.
        guard tab.hasPage else { return }
        suppressSearchTap = true
        ZallaHaptics.play(.light, enabled: hapticsOn)
        withMotion(.pop, reduceMotion: reduceMotion) { showSearchPageInfo = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            withMotion(.fade, reduceMotion: reduceMotion) { showSearchPageInfo = false }
            // The release after a hold may not reach the button (for example after sliding off).
            suppressSearchTap = false
        }
    }

    private var quickActionTabsButton: some View {
        Button { sheet = .tabs } label: {
            quickActionSideLabel {
                Text("\(browser.tabs.count)")
                    .font(.subheadline.bold())
            }
        }
        .accessibilityLabel("Tabs, \(browser.tabs.count) open")
        .contextMenu { tabsContextMenu }
    }

    @ViewBuilder
    private func quickActionBarItem(_ kind: ToolbarItemKind) -> some View {
        if kind == .tabs {
            quickActionTabsButton
        } else {
            Button { performToolbarItem(kind) } label: {
                Image(systemName: toolbarSymbol(kind))
                    .font(barIconFont)
                    .frame(width: barSize(44), height: barSize(44))
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .contentShape(Rectangle())
            }
            .disabled(!isToolbarItemEnabled(kind))
            .accessibilityLabel(toolbarTitle(kind))
        }
    }

    /// Accent-outlined rounded square matching the Classic tabs button, on a faint material tile
    /// so it stays legible when floating over page content.
    private func quickActionSideLabel<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .frame(width: barSize(24), height: barSize(26))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(lineWidth: 1.7))
            .frame(width: barSize(44), height: barSize(44))
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
    }

    private var quickActionButton: some View {
        QuickActionGlyph(theme: theme, isOpen: false, diameter: barSize(QuickActionGlyph.size))
            .opacity(quickActionOpen ? 0 : 1)
            .background(
                GeometryReader { geo in
                    Color.clear.preference(key: QuickActionFrameKey.self, value: geo.frame(in: .global))
                }
            )
            .onPreferenceChange(QuickActionFrameKey.self) { quickActionFrame = $0 }
            .onTapGesture { openQuickAction() }
            .onLongPressGesture(minimumDuration: 0.4) {
                ZallaHaptics.play(.medium, enabled: hapticsOn)
                beginQuickActionAddressEditing()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Quick actions")
            .accessibilityHint(quickActionHint)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { openQuickAction() }
            .accessibilityAction(named: "Search or enter address") { beginQuickActionAddressEditing() }
    }

    private var quickActionHint: String {
        let titles = toolbarLayout.quickActionFan.map(\.title)
        return "Shows " + ListFormatter.localizedString(byJoining: titles)
    }

    private var quickActionEntries: [QuickActionEntry] {
        toolbarLayout.quickActionFan.map { item -> QuickActionEntry in
            switch item {
            case .back:
                return QuickActionEntry(
                    item: item,
                    enabled: tab.canGoBack,
                    action: { tab.goBack() },
                    onHold: { showQuickActionHistory(.back) }
                )
            case .forward:
                return QuickActionEntry(
                    item: item,
                    enabled: tab.canGoForward,
                    action: { tab.goForward() },
                    onHold: { showQuickActionHistory(.forward) }
                )
            case .reload:
                return QuickActionEntry(
                    item: item,
                    enabled: tab.hasPage,
                    titleOverride: tab.isLoading ? "Stop" : nil,
                    symbolOverride: tab.isLoading ? "xmark" : nil
                ) {
                    tab.reloadOrStop()
                }
            case .tabs:
                return QuickActionEntry(item: item, badge: "\(browser.tabs.count)") { sheet = .tabs }
            default:
                return QuickActionEntry(
                    item: item,
                    enabled: isToolbarItemEnabled(item),
                    titleOverride: toolbarTitle(item),
                    symbolOverride: toolbarSymbol(item)
                ) {
                    performToolbarItem(item)
                }
            }
        }
    }

    /// Press and hold Back or Forward in the fan: close the fan, then show the same history peek
    /// Classic and Compact use. Tap a page in the list to open it.
    private func showQuickActionHistory(_ kind: HoldRevealKind) {
        quickActionOpen = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            beginHoldReveal(kind)
            // No Back or Forward button owns this touch, so do not swallow the next nav tap.
            suppressNextNavTap = false
        }
    }

    private func openQuickAction() {
        guard !quickActionOpen else { return }
        if addressFocused { addressFocused = false }
        withMotion(.fade, reduceMotion: reduceMotion) {
            quickActionOpen = true
        }
    }

    private func beginQuickActionAddressEditing() {
        quickActionOpen = false
        beginCompactAddressEditing()
    }

    // MARK: - Build 42 Safari style bar

    /// True when the bottom bar is drawn the Safari way: slim, floating, no band behind it.
    private var usesSafariBar: Bool {
        BarLayout.usesSafariBar(layout: BarLayout.stored(barLayoutRaw), style: toolbarStyle, placement: addressBarPlacement)
    }
    /// The bottom bar floats over the page in the immersive layout and always in Safari style.
    private var bottomBarFloats: Bool {
        immersiveLayout || usesSafariBar
    }
    /// Back, Forward, the pill, Tabs, More, in the order the toolbar editor keeps (the Compact list).
    /// Build 43: Back and Forward leave the bar entirely when there is nowhere to go, like Safari, and the pill grows
    /// into their space in the same spring. The row itself is `SafariBarRow`, a small view of its own.
    private var safariToolbar: some View {
        SafariBarRow(
            leading: SafariBarMetrics.segments(
                SafariBarMetrics.visibleItems(toolbarLayout.compactLeading, canGoBack: tab.canGoBack, canGoForward: tab.canGoForward)
            ),
            trailing: SafariBarMetrics.segments(
                SafariBarMetrics.visibleItems(toolbarLayout.compactTrailing, canGoBack: tab.canGoBack, canGoForward: tab.canGoForward)
            ),
            sideInset: SafariBarMetrics.sideInset(screenWidth: UIScreen.main.bounds.width),
            collapsed: false,
            editing: isEditingCompactAddress,
            reduceMotion: reduceMotion,
            item: { segment in safariSegment(segment) },
            pill: {
                safariPill
                    .searchBarWidth(isEditingCompactAddress ? SearchBarWidth.full : searchBarWidthValue)
            }
        )
    }

    @ViewBuilder
    private func safariSegment(_ segment: SafariBarSegment) -> some View {
        switch segment {
        case .single(let kind):
            safariItem(kind)
        case .nav(let kinds):
            // Always the capsule, so going from one button to two resizes the same glass instead of swapping it.
            safariNavCapsule(kinds)
        }
    }

    /// Build 45: Back and Forward share one glass capsule, like Safari.
    private func safariNavCapsule(_ kinds: [ToolbarItemKind]) -> some View {
        HStack(spacing: 0) {
            ForEach(kinds) { kind in
                safariNavButton(kind)
                    .frame(width: SafariBarMetrics.width(of: .nav(kinds)) / CGFloat(max(kinds.count, 1)), height: SafariBarMetrics.buttonSize)
                    .transition(.opacity)
            }
        }
        .background(.ultraThinMaterial, in: Capsule(style: .continuous))
        .overlay(Capsule(style: .continuous).stroke(Color.primary.opacity(0.08), lineWidth: 1))
        .shadow(color: .black.opacity(0.16), radius: 10, y: 3)
    }

    @ViewBuilder
    private func safariNavButton(_ kind: ToolbarItemKind) -> some View {
        if kind == .forward {
            compactHoldCircle(icon: "chevron.right", enabled: tab.canGoForward, label: "Forward", kind: .forward,
                              size: SafariBarMetrics.buttonSize, quiet: quietAccentOn, chrome: false) { tab.goForward() }
        } else {
            compactHoldCircle(icon: "chevron.left", enabled: tab.canGoBack, label: "Back", kind: .back,
                              size: SafariBarMetrics.buttonSize, quiet: quietAccentOn, chrome: false) { tab.goBack() }
        }
    }

    @ViewBuilder
    private func safariItem(_ kind: ToolbarItemKind) -> some View {
        switch kind {
        case .back:
            compactHoldCircle(icon: "chevron.left", enabled: tab.canGoBack, label: "Back", kind: .back,
                              size: SafariBarMetrics.buttonSize, quiet: quietAccentOn) { tab.goBack() }
        case .forward:
            compactHoldCircle(icon: "chevron.right", enabled: tab.canGoForward, label: "Forward", kind: .forward,
                              size: SafariBarMetrics.buttonSize, quiet: quietAccentOn) { tab.goForward() }
        case .tabs:
            safariCircle(icon: "square.on.square", enabled: true, label: "Tabs, \(browser.tabs.count) open",
                          quiet: quietAccentOn) { sheet = .tabs }
                .contextMenu { tabsContextMenu }
        case .menu:
            safariCircle(icon: "ellipsis", enabled: true, label: "Browser menu", quiet: quietAccentOn) {
                sheet = .menu
            }
        case .share:
            safariCircle(icon: "square.and.arrow.up", enabled: tab.url != nil, label: "Share page",
                          quiet: quietAccentOn) { showShareChoices = true }
        default:
            safariCircle(icon: toolbarSymbol(kind), enabled: isToolbarItemEnabled(kind), label: toolbarTitle(kind),
                          quiet: quietAccentOn) { performToolbarItem(kind) }
        }
    }

    /// The pill's content is `SafariPillView`; only the editing field stays here because it owns the focus state.
    private var safariPill: some View {
        SafariPillView(
            title: compactTitle,
            hasPage: tab.hasPage,
            isLoading: tab.isLoading,
            collapsed: false,
            editing: isEditingCompactAddress,
            showsTabsInPill: !toolbarLayout.compact.contains(.tabs),
            reduceMotion: reduceMotion,
            progress: tab.loadProgress,
            tint: theme.primary,
            crossfadeTitle: titleCrossfadeOn && !reduceMotion,
            onBeginEditing: tapCompactAddress,
            field: { safariAddressField },
            tabsButton: { tabsButtonCompact },
            subtitle: { compactSubtitle },
            reload: { compactReloadButton }
        )
        // Build 44: quiet accent keeps the pill's own buttons neutral too. The loading line keeps the accent.
        .tint(quietAccentOn ? SafariBarButtonStyle.quietColor : theme.primary)
        .modifier(CompactPillInteractionModifier(
            isEditing: isEditingCompactAddress,
            onBeginEditing: tapCompactAddress,
            onCancelEditing: cancelCompactAddressEditing
        ))
        // Contain first so the pill id stays on this container and children keep their own ids and labels.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("address.bar")
    }

    // MARK: Build 44 pill swipe between tabs

    private var pillSwipeActive: Bool {
        pillSwipeOn
            && addressBarPlacement == .bottom
            && !isEditingCompactAddress
            && !isEditingClassicAddress
            && !showsCollapsedToolbar
            && browser.tabs.count > 1
    }

    /// Tabs a pill swipe moves through: the same kind (private or not) and the same tab group as this one.
    private var swipeTabIDs: [UUID] {
        browser.tabs.filter { $0.isPrivate == tab.isPrivate && $0.groupID == tab.groupID }.map(\.id)
    }

    private func swipeNeighbor(for translation: Double) -> BrowserTab? {
        guard let id = TabSwipe.neighbor(in: swipeTabIDs, current: tab.id, translation: translation) else { return nil }
        return browser.tabs.first { $0.id == id }
    }

    private var pillSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 16)
            .onChanged { value in
                let dx = Double(value.translation.width)
                guard abs(dx) > abs(Double(value.translation.height)) else { return }
                let hasNeighbor = swipeNeighbor(for: dx) != nil
                pageSwipeOffset = CGFloat(TabSwipe.displayedOffset(translation: dx, hasNeighbor: hasNeighbor))
            }
            .onEnded { value in
                let dx = Double(value.translation.width)
                let width = Double(UIScreen.main.bounds.width)
                let target = swipeNeighbor(for: dx)
                let commit = TabSwipe.shouldCommit(
                    translation: dx,
                    predictedEnd: Double(value.predictedEndTranslation.width),
                    width: width,
                    hasNeighbor: target != nil
                )
                guard commit, let target else {
                    withAnimation(swipeSpring) { pageSwipeOffset = 0 }
                    return
                }
                // The new tab's page starts where its preview was and springs into place (see slideInAfterTabSwipe).
                browser.pendingSwipeEntryOffset = CGFloat(dx < 0 ? width + dx : -width + dx)
                BrowsingHaptic.play(.tabSwitch, enabled: hapticsOn)
                browser.selectedID = target.id
            }
    }

    private var swipeSpring: Animation {
        reduceMotion
            ? .easeInOut(duration: 0.2)
            : .spring(response: SafariBarMetrics.springResponse, dampingFraction: SafariBarMetrics.springDamping)
    }

    private func slideInAfterTabSwipe() {
        guard let start = browser.pendingSwipeEntryOffset else { return }
        browser.pendingSwipeEntryOffset = nil
        guard !reduceMotion else { return }
        pageSwipeOffset = start
        DispatchQueue.main.async {
            withAnimation(swipeSpring) { pageSwipeOffset = 0 }
        }
    }

    @ViewBuilder
    private var safariAddressField: some View {
        Image(systemName: tab.isPrivate ? "eye.slash" : "magnifyingglass")
            .foregroundStyle(.secondary)
        AddressSelectAllField(
            placeholder: "Search or enter a website",
            text: $address,
            wantsFocus: addressFocused,
            onFocusChange: { setAddressFocused($0) },
            onSubmit: { submitAddress() },
            accessibilityLabel: "Search or website address"
        )
        .onAppear {
            setAddressFocused(true)
        }
        Button {
            cancelCompactAddressEditing()
        } label: {
            Image(systemName: "xmark.circle.fill")
                .font(.body)
                .foregroundStyle(.secondary)
        }
        .accessibilityLabel("Cancel address editing")
        .frame(minWidth: 44, minHeight: 44)
    }

    private var compactToolbar: some View {
        VStack(spacing: 8) {
            if tab.isLoading {
                TabProgressBar(progress: tab.loadProgress, tint: theme.primary).padding(.horizontal, 24)
            }
            HStack(spacing: showsCollapsedToolbar ? 0 : 12) {
                // While editing, the side buttons slide away and the pill springs out to fill the row.
                if !isEditingCompactAddress, !toolbarLayout.compactLeading.isEmpty {
                    HStack(spacing: 8) {
                        ForEach(toolbarLayout.compactLeading) { kind in
                            compactItem(kind)
                        }
                    }
                    .modifier(CollapsingControls(collapsed: showsCollapsedToolbar, reduceMotion: reduceMotion, zeroWidth: true))
                    .transition(.move(edge: .leading).combined(with: .opacity))
                }

                compactPill
                    .searchBarWidth(isEditingCompactAddress ? SearchBarWidth.full : searchBarWidthValue)
                    .modifier(CollapsingAddressBar(collapsed: showsCollapsedToolbar, reduceMotion: reduceMotion))

                if !isEditingCompactAddress, !toolbarLayout.compactTrailing.isEmpty {
                    HStack(spacing: 12) {
                        ForEach(toolbarLayout.compactTrailing) { kind in
                            compactItem(kind)
                        }
                    }
                    .modifier(CollapsingControls(collapsed: showsCollapsedToolbar, reduceMotion: reduceMotion, zeroWidth: true))
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .padding(.horizontal, ImmersiveLayout.controlSideInset)
            .padding(.bottom, immersiveLayout ? 0 : 8)
        }
        .background(Color.clear)
    }

    @ViewBuilder
    private func compactItem(_ kind: ToolbarItemKind) -> some View {
        switch kind {
        case .back:
            compactHoldCircle(
                icon: "chevron.left",
                enabled: tab.canGoBack,
                label: "Back",
                kind: .back
            ) { tab.goBack() }
        case .forward:
            compactHoldCircle(
                icon: "chevron.right",
                enabled: tab.canGoForward,
                label: "Forward",
                kind: .forward
            ) { tab.goForward() }
        case .share:
            compactCircle(icon: "square.and.arrow.up", enabled: tab.url != nil, label: "Share page") {
                showShareChoices = true
            }
        case .tabs:
            compactCircle(icon: "square.on.square", enabled: true, label: "Tabs, \(browser.tabs.count) open") {
                sheet = .tabs
            }
            .contextMenu { tabsContextMenu }
        case .menu:
            compactCircle(icon: "ellipsis", enabled: true, label: "Browser menu") {
                sheet = .menu
            }
        default:
            compactCircle(icon: toolbarSymbol(kind), enabled: isToolbarItemEnabled(kind), label: toolbarTitle(kind)) {
                performToolbarItem(kind)
            }
        }
    }

    private var compactPill: some View {
        // Keep the resting pill. The collapsed layout wrapped the address once the side buttons stayed.
        let collapsedPill = false
        return HStack(spacing: collapsedPill ? 0 : 10) {
            if isEditingCompactAddress {
                Image(systemName: tab.isPrivate ? "eye.slash" : "magnifyingglass")
                    .foregroundStyle(.secondary)
                AddressSelectAllField(
                    placeholder: "Search or enter a website",
                    text: $address,
                    wantsFocus: addressFocused,
                    onFocusChange: { setAddressFocused($0) },
                    onSubmit: { submitAddress() },
                    accessibilityLabel: "Search or website address"
                )
                .onAppear {
                    setAddressFocused(true)
                }
                Button {
                    cancelCompactAddressEditing()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel("Cancel address editing")
                .frame(minWidth: 44, minHeight: 44)
            } else {
                // Tabs sits beside the pill when it is one of the bar buttons, so the pill does not repeat it.
                if !toolbarLayout.compact.contains(.tabs) {
                    tabsButtonCompact
                        .modifier(CollapsingControls(collapsed: collapsedPill, reduceMotion: reduceMotion, zeroWidth: true))
                }
                // Grows only while collapsed, so the domain sits in the middle of the small pill.
                Spacer(minLength: 0)
                    .frame(maxWidth: collapsedPill ? .infinity : 0)
                VStack(alignment: .leading, spacing: 1) {
                    // One Text for both states; the words cross-fade from the page title to the domain.
                    Button(action: tapCompactAddress) {
                        Text(collapsedPill ? AddressDisplay.collapsedLabel(url: tab.url, hasPage: tab.hasPage) : compactTitle)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .foregroundStyle(.primary)
                            .contentTransition(.opacity)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("address.provider")
                    .accessibilityHint("Double tap to edit address or search")
                    if tab.hasPage {
                        compactSubtitle
                            .modifier(CollapsingControls(collapsed: collapsedPill, reduceMotion: reduceMotion, zeroWidth: false))
                    }
                }
                Spacer(minLength: 0)
                if tab.hasPage {
                    compactReloadButton
                        .modifier(CollapsingControls(collapsed: collapsedPill, reduceMotion: reduceMotion, zeroWidth: true))
                }
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: collapsedPill ? barSize(38) : barSize(48))
        .background(.ultraThinMaterial, in: Capsule(style: .continuous))
        .overlay(Capsule().stroke(Color.primary.opacity(0.08), lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
        .contentShape(Capsule())
        // Attach tap-to-edit only while collapsed so the TextField keeps pointer events.
        .modifier(CompactPillInteractionModifier(
            isEditing: isEditingCompactAddress,
            onBeginEditing: tapCompactAddress,
            onCancelEditing: cancelCompactAddressEditing
        ))
        // Contain first so the pill id stays on this container and children keep their own ids and labels.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("address.bar")
    }

    /// Lock and host under the page title in the Compact pill.
    private var compactSubtitle: some View {
        HStack(spacing: 4) {
            connectionSecurityAffordance(
                font: .caption2,
                textFont: .caption2.weight(.semibold)
            )
            if let host = CompactAddressChrome.hostSubtitle(url: tab.url, hasPage: tab.hasPage) {
                // A real button, so a tap on the site name starts editing. A plain text view was
                // exposed as a button with no action, and the tap never reached the pill gesture.
                Button(action: tapCompactAddress) {
                    Text(host)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("address.host")
                .accessibilityHint("Double tap to edit address or search")
            }
        }
    }

    private var compactReloadButton: some View {
        Button {
            tab.reloadOrStop()
        } label: {
            Image(systemName: tab.isLoading ? "xmark" : "arrow.clockwise")
                .font(.subheadline.weight(.semibold))
                .contentTransition(.symbolEffect(.replace))
                .motion(.pop, value: tab.isLoading)
        }
        .accessibilityLabel(tab.isLoading ? "Stop loading" : "Reload")
        .accessibilityIdentifier("address.reload")
    }

    private var compactTitle: String {
        CompactAddressChrome.pillTitle(
            hasPage: tab.hasPage,
            pageTitle: tab.title,
            isReaderActive: tab.isReaderActive
        )
    }

    private func beginCompactAddressEditing() {
        address = CompactAddressChrome.editingPrefill(url: tab.url)
        // The keyboard animation moves the bar. A second spring here made the open feel jumpy.
        isEditingCompactAddress = true
        // Focus after the TextField is in the hierarchy.
        focusAddressFieldSelectingAll()
    }

    private func cancelCompactAddressEditing() {
        addressFocused = false
        withMotion(.bar, reduceMotion: reduceMotion) {
            isEditingCompactAddress = false
        }
        address = tab.url?.absoluteString ?? ""
    }

    private func submitAddress() {
        let engine = SearchEngine(rawValue: searchEngine) ?? SearchEngine.defaultEngine
        // Always resolve through AddressResolver so search stays inside Zalla's webview.
        let shortcuts = SearchShortcuts.active(unlocked: ZallaUnlockCache.load())
        guard let url = AddressResolver.resolve(address, engine: engine, customTemplate: customSearchTemplate, shortcuts: shortcuts) else { return }
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return }
        tab.load(url)
        addressFocused = false
        withMotion(.bar, reduceMotion: reduceMotion) {
            isEditingCompactAddress = false
        }
        isEditingClassicAddress = false
    }

    private func compactCircle(icon: String, enabled: Bool, label: String, size: CGFloat? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(barIconFont)
                .frame(width: size ?? barSize(44), height: size ?? barSize(44))
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().stroke(Color.primary.opacity(0.08), lineWidth: 1))
                .shadow(color: .black.opacity(0.16), radius: 10, y: 3)
        }
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(label)
    }

    /// Build 44: a round Safari style button. Quiet draws the icon neutral gray, and accent only while pressed.
    private func safariCircle(icon: String, enabled: Bool, label: String, quiet: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(barIconFont)
                .frame(width: SafariBarMetrics.buttonSize, height: SafariBarMetrics.buttonSize)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().stroke(Color.primary.opacity(0.08), lineWidth: 1))
                .shadow(color: .black.opacity(0.16), radius: 10, y: 3)
        }
        .buttonStyle(SafariBarButtonStyle(accent: theme.primary, quiet: quiet))
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(label)
    }

    private func compactHoldCircle(icon: String, enabled: Bool, label: String, kind: HoldRevealKind, size: CGFloat? = nil, quiet: Bool = false, chrome: Bool = true, action: @escaping () -> Void) -> some View {
        Image(systemName: icon)
            .font(barIconFont)
            // Accent when there is somewhere to go, like the other bar buttons; dim when not.
            .foregroundStyle(quiet ? SafariBarButtonStyle.quietColor : (enabled ? theme.primary : Color.primary))
            .frame(width: size ?? barSize(48), height: size ?? barSize(48))
            // Build 45: inside the shared Back and Forward capsule the button draws no circle of its own.
            .modifier(HoldCircleChrome(on: chrome))
            .opacity(enabled ? 1 : 0.35)
            .accessibilityLabel(label)
            .contentShape(Circle().scale(1.25))
            .onTapGesture {
                if suppressNextNavTap {
                    suppressNextNavTap = false
                    return
                }
                if enabled { action() }
            }
            .simultaneousGesture(holdRevealGesture(
                kind: kind,
                enabled: enabled && !(kind == .back ? tab.backHistoryItems() : tab.forwardHistoryItems()).isEmpty
            ))
    }

    private var tabsButton: some View {
        Button { sheet = .tabs } label: {
            Text("\(browser.tabs.count)").font(.subheadline.bold())
                .frame(width: 24, height: 26)
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(lineWidth: 1.7))
                .frame(minWidth: barSize(44), minHeight: barSize(44))
        }
        .accessibilityLabel("Tabs, \(browser.tabs.count) open")
        .contextMenu { tabsContextMenu }
    }

    private var tabsButtonCompact: some View {
        Button { sheet = .tabs } label: {
            Image(systemName: tab.isReaderActive ? "doc.plaintext" : "square.on.square")
                .font(.subheadline.weight(.semibold))
        }
        .accessibilityLabel("Tabs, \(browser.tabs.count) open")
        .accessibilityIdentifier("address.tabs")
        .contextMenu { tabsContextMenu }
    }

    @ViewBuilder
    private var tabsContextMenu: some View {
        Button {
            browser.addTab()
            sheet = nil
        } label: { Label("New Tab", systemImage: "plus") }
        Button {
            sheet = nil
            Task { await browser.openPrivateTab() }
        } label: { Label("New Private Tab", systemImage: "eye.slash") }
        Divider()
        Button { sheet = .library } label: { Label("Bookmarks", systemImage: "book") }
        Button { sheet = .downloads } label: { Label("Downloads", systemImage: "arrow.down.circle") }
        Button { sheet = .tabs } label: { Label("All Tabs", systemImage: "square.on.square") }
    }

    private func holdNavButton(label: String, icon: String, enabled: Bool, kind: HoldRevealKind, action: @escaping () -> Void) -> some View {
        Image(systemName: icon)
            .foregroundStyle(enabled ? theme.primary : Color.primary)
            .frame(minWidth: barSize(52), minHeight: barSize(52))
            .contentShape(Rectangle())
            .opacity(enabled ? 1 : 0.35)
            .accessibilityLabel(label)
            .onTapGesture {
                if suppressNextNavTap {
                    suppressNextNavTap = false
                    return
                }
                if enabled { action() }
            }
            .simultaneousGesture(holdRevealGesture(
                kind: kind,
                enabled: enabled && !(kind == .back ? tab.backHistoryItems() : tab.forwardHistoryItems()).isEmpty
            ))
    }

    private func holdRevealGesture(kind: HoldRevealKind, enabled: Bool) -> some Gesture {
        LongPressGesture(minimumDuration: 0.28)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
            .onChanged { value in
                guard enabled else { return }
                switch value {
                case .second(true, let drag):
                    if holdKind != kind {
                        beginHoldReveal(kind)
                    }
                    if let drag {
                        holdHighlightedID = HoldRevealMenu.highlightedID(
                            at: drag.location,
                            items: holdItems,
                            in: UIScreen.main.bounds,
                            menuFrame: holdMenuFrame
                        ) ?? holdHighlightedID
                    }
                default:
                    break
                }
            }
            .onEnded { value in
                guard enabled else { return }
                switch value {
                case .second(true, let drag):
                    if let drag {
                        holdHighlightedID = HoldRevealMenu.highlightedID(
                            at: drag.location,
                            items: holdItems,
                            in: UIScreen.main.bounds,
                            menuFrame: holdMenuFrame
                        ) ?? holdHighlightedID
                    }
                    if holdKind != nil, let id = holdHighlightedID {
                        commitHoldReveal(id: id)
                    } else {
                        dismissHoldReveal()
                    }
                default:
                    dismissHoldReveal()
                }
            }
    }

    private func control(_ label: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).frame(minWidth: barSize(44), minHeight: barSize(44)) }
            .accessibilityLabel(label)
    }
}

/// Sets only the clock and battery style. The toolbar keeps the appearance the person chose.
/// Clock and battery glyphs, independent of the toolbar's appearance.
/// SwiftUI's preferred color scheme would restyle the whole bar, so the root controller is asked directly.
private enum StatusBarBridge {
    static var style: UIStatusBarStyle = .default
    private static var installed = false

    static func apply(_ style: UIStatusBarStyle, from controller: UIViewController) {
        self.style = style
        var root: UIViewController = controller
        while let parent = root.parent { root = parent }
        // The style host is not in the hierarchy yet. Wait until it has a parent to restyle.
        guard root !== controller else { return }
        install(on: type(of: root))
        root.setNeedsStatusBarAppearanceUpdate()
    }

    private static func install(on rootClass: UIViewController.Type) {
        guard !installed else { return }
        let selector = #selector(getter: UIViewController.preferredStatusBarStyle)
        guard let method = class_getInstanceMethod(rootClass, selector) else { return }
        let superclass = class_getSuperclass(rootClass)
        let inherited = superclass.flatMap { class_getInstanceMethod($0, selector) }
        let implementation: @convention(block) (AnyObject) -> UIStatusBarStyle = { _ in
            StatusBarBridge.style
        }
        let imp = imp_implementationWithBlock(implementation)
        if method == inherited {
            class_addMethod(rootClass, selector, imp, "q@:")
        } else {
            method_setImplementation(method, imp)
        }
        installed = true
    }
}

private struct StatusBarStyleHost: UIViewControllerRepresentable {
    var style: UIStatusBarStyle
    var refresh: Int = 0

    func makeUIViewController(context: Context) -> StatusBarStyleController {
        StatusBarStyleController()
    }

    func updateUIViewController(_ controller: StatusBarStyleController, context: Context) {
        _ = refresh
        controller.style = style
        StatusBarBridge.apply(style, from: controller)
    }
}

private final class StatusBarStyleController: UIViewController {
    var style: UIStatusBarStyle = .default

    override var preferredStatusBarStyle: UIStatusBarStyle { StatusBarBridge.style }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        StatusBarBridge.apply(style, from: self)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        StatusBarBridge.apply(style, from: self)
    }
}

private struct TopChromeHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct BottomChromeHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// Reports the laid-out height of a chrome bar (its safe-area bleed is not included).
private struct ChromeHeightReader<Key: PreferenceKey>: View where Key.Value == CGFloat {
    let key: Key.Type

    var body: some View {
        GeometryReader { geo in
            Color.clear.preference(key: key, value: geo.size.height)
        }
        // Measures only. Never takes a tap meant for the page.
        .allowsHitTesting(false)
    }
}

extension View {
    /// Solid bars own their whole band for touches. Floating controls catch touches only on themselves.
    @ViewBuilder
    fileprivate func solidHitArea(_ solid: Bool) -> some View {
        if solid {
            contentShape(Rectangle())
        } else {
            self
        }
    }
}

/// Immersive layout: one control floating on its own glass circle over the page.
private struct FloatingCircle: ViewModifier {
    let size: CGFloat
    let active: Bool
    let isDark: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if active {
            content
                .frame(width: size, height: size)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(Color.primary.opacity(isDark ? 0.16 : 0.10), lineWidth: 0.75))
                .shadow(color: .black.opacity(isDark ? 0.35 : 0.16), radius: 10, y: 3)
        } else {
            content
        }
    }
}

/// The Classic address field: a solid grouped capsule, or its own floating glass capsule when immersive.
/// Build 36: the address bar narrows into the small domain pill while the bottom toolbar is collapsed. It stays the
/// same view, so the change is one continuous animation instead of a swap.
private struct CollapsingAddressBar: ViewModifier {
    let collapsed: Bool
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        // The pill keeps its width. Shrinking it while the side buttons stay makes the address wrap.
        content.scaleEffect((collapsed && reduceMotion) ? 1 : 1)
    }
}

/// Build 36: buttons around the address bar fade out (and shrink a little, unless Reduce Motion is on) while the
/// bottom toolbar is collapsed. They give up their space so the pill can sit in the middle, and stop taking taps.
private struct CollapsingControls: ViewModifier {
    let collapsed: Bool
    let reduceMotion: Bool
    /// True for buttons beside the address bar (their width goes to zero), false for a row under it (only its height).
    let zeroWidth: Bool

    func body(content: Content) -> some View {
        // Side buttons stay on screen. Hiding them left a lone address pill after a scroll.
        content.opacity((collapsed && zeroWidth && reduceMotion) ? 1 : 1)
    }
}

private struct ClassicAddressSurface: ViewModifier {
    let immersive: Bool
    let isDark: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if immersive {
            content
                .background(.ultraThinMaterial, in: Capsule(style: .continuous))
                .overlay(Capsule(style: .continuous).strokeBorder(Color.primary.opacity(isDark ? 0.16 : 0.10), lineWidth: 0.75))
                .shadow(color: .black.opacity(isDark ? 0.35 : 0.16), radius: 10, y: 3)
        } else {
            content
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule(style: .continuous))
        }
    }
}

/// The Quick Action search pill: a faint accent tint, plus glass behind it when floating over the page.
private struct QuickActionPillSurface: ViewModifier {
    let immersive: Bool
    let tint: Color

    @ViewBuilder
    func body(content: Content) -> some View {
        if immersive {
            content
                .background(tint.opacity(0.08), in: Capsule(style: .continuous))
                .background(.ultraThinMaterial, in: Capsule(style: .continuous))
                .shadow(color: .black.opacity(0.16), radius: 10, y: 3)
        } else {
            content
                .background(tint.opacity(0.08), in: Capsule(style: .continuous))
        }
    }
}

/// Reports the device safe area bottom (home indicator) to the immersive layout.
private struct HomeIndicatorInsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct HoldMenuFrameKey: PreferenceKey {
    static var defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        value = nextValue()
    }
}

private struct CompactPillInteractionModifier: ViewModifier {
    let isEditing: Bool
    let onBeginEditing: () -> Void
    let onCancelEditing: () -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEditing {
            content
                .onKeyPress(.escape) {
                    onCancelEditing()
                    return .handled
                }
        } else {
            content
                .onTapGesture(perform: onBeginEditing)
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Double tap to edit address or search")
        }
    }
}

private extension UIResponder {

    private static weak var _currentFirstResponder: UIResponder?

    static func currentFirstResponder() -> UIResponder? {
        _currentFirstResponder = nil
        UIApplication.shared.sendAction(#selector(findFirstResponder(_:)), to: nil, from: nil, for: nil)
        return _currentFirstResponder
    }

    @objc private func findFirstResponder(_ sender: Any?) {
        UIResponder._currentFirstResponder = self
    }
}

private struct WebSurface: UIViewRepresentable {
    let webView: WKWebView
    /// Heights of the floating chrome over the page, not counting the device safe area.
    var chromeInsets: UIEdgeInsets = .zero
    /// Build 35: whether scrolling may collapse the bottom toolbar, the collapsed state SwiftUI shows, and where
    /// a change from scrolling is reported.
    var canCollapse = false
    var isCollapsed = false
    var onCollapseChange: (Bool) -> Void = { _ in }
    var onScrollSettle: () -> Void = {}

    func makeCoordinator() -> ScrollCollapseCoordinator {
        ScrollCollapseCoordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        // Every time a tab is shown, make sure its edge swipes are in place and match the Settings switch.
        EdgeNavigation.install(on: webView, enabled: SwipeNavigation.isEnabled)
        Self.apply(chromeInsets, to: webView)
        context.coordinator.attach(webView.scrollView)
        sync(context.coordinator)
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        Self.apply(chromeInsets, to: uiView)
        sync(context.coordinator)
    }

    private func sync(_ coordinator: ScrollCollapseCoordinator) {
        coordinator.canCollapse = canCollapse
        coordinator.onCollapseChange = onCollapseChange
        coordinator.onSettled = onScrollSettle
        coordinator.follow(isCollapsed)
    }

    /// Lets pages scroll fully clear of the translucent chrome, and keeps a site's fixed header and bottom
    /// banners below the status bar and above the bars. The work is in `PageInsets`; the tab's own web view
    /// also redoes it when its safe area changes.
    private static func apply(_ insets: UIEdgeInsets, to webView: WKWebView) {
        if let zallaWebView = webView as? ZallaWebView {
            zallaWebView.chromeInsets = insets
            PageInsets.apply(chrome: insets, to: zallaWebView)
        } else {
            PageInsets.apply(chrome: insets, to: webView)
        }
    }
}

/// `WKWebView.obscuredContentInsets` (iOS 26 SDK and later). Kept in one place so older SDKs and systems skip it.
enum ObscuredInsets {
    static var isSupported: Bool {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { return true }
        #endif
        return false
    }

    @MainActor
    static func apply(_ insets: UIEdgeInsets, to webView: WKWebView) {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            if webView.obscuredContentInsets != insets {
                webView.obscuredContentInsets = insets
            }
        }
        #endif
    }
}

/// WebSurface's coordinator. It watches the page scroll for toolbar collapse, and it asks Zalla to
/// re-read the pixels under the clock when the scroll settles. WebKit keeps its own scroll delegate;
/// these methods forward to it.
@MainActor
final class ScrollCollapseCoordinator: NSObject, UIScrollViewDelegate {
    var canCollapse = false
    var onCollapseChange: (Bool) -> Void = { _ in }
    var onSettled: () -> Void = {}
    private var tracker = ScrollChrome.Tracker()
    private weak var forwarded: UIScrollViewDelegate?
    private var lastSample: TimeInterval = 0

    func attach(_ scrollView: UIScrollView) {
        guard scrollView.delegate !== self else { return }
        forwarded = scrollView.delegate
        scrollView.delegate = self
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        forwarded?.scrollViewDidScroll?(scrollView)
        track(scrollView)
        // While the finger is down, sample at most a few times a second. The settle calls below
        // read the pixels once the page has stopped.
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastSample > 0.35 else { return }
        lastSample = now
        onSettled()
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        forwarded?.scrollViewDidEndDragging?(scrollView, willDecelerate: decelerate)
        if !decelerate { onSettled() }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        forwarded?.scrollViewDidEndDecelerating?(scrollView)
        onSettled()
    }

    override func responds(to aSelector: Selector!) -> Bool {
        if super.responds(to: aSelector) { return true }
        return forwarded?.responds(to: aSelector) ?? false
    }

    override func forwardingTarget(for aSelector: Selector!) -> Any? {
        if forwarded?.responds(to: aSelector) == true { return forwarded }
        return super.forwardingTarget(for: aSelector)
    }

    /// Takes on the state SwiftUI shows, for example after a tap on the pill or a new page.
    func follow(_ collapsed: Bool) {
        guard tracker.collapsed != collapsed else { return }
        tracker.collapsed = collapsed
        tracker.anchor = tracker.lastOffset
    }

    private func track(_ scrollView: UIScrollView) {
        let inset = scrollView.adjustedContentInset
        let offset = scrollView.contentOffset.y + inset.top
        let visibleHeight = scrollView.bounds.height - inset.top - inset.bottom
        let maxOffset = scrollView.contentSize.height - visibleHeight
        guard canCollapse, !KeyboardVisibility.shared.isVisible else {
            let wasCollapsed = tracker.collapsed
            tracker = ScrollChrome.Tracker(collapsed: false, anchor: offset, lastOffset: offset, lastDirection: 0)
            if wasCollapsed {
                let report = onCollapseChange
                Task { @MainActor in report(false) }
            }
            return
        }
        guard scrollView.isDragging || scrollView.isDecelerating else {
            tracker.lastOffset = offset
            tracker.anchor = offset
            return
        }
        let updated = ScrollChrome.next(tracker, offset: offset, maxOffset: maxOffset)
        let changed = updated.collapsed != tracker.collapsed
        tracker = updated
        if changed {
            onCollapseChange(updated.collapsed)
        }
    }
}

/// Build 41: the Menu, Brave style. A privacy card with real counts, My actions, the page list, the library, and
/// All Settings, each in its own rounded card over the page. It follows Light and Dark mode.
private struct BrowserMenuSheet: View {
    @ObservedObject var browser: BrowserStore
    @Binding var sheet: BrowserSheet?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var showShare = false
    @State private var showWebPageFormats = false
    @State private var showExportShare = false
    @State private var exportShareURL: URL?
    @State private var confirmFlame = false
    @State private var showAllPageRows = false
    @AppStorage(MenuTopRow.storageKey) private var menuTopRowData = Data()
    @AppStorage("themeID") private var themeID = ZallaThemeID.zallaRed.rawValue
    @AppStorage("useCustomAccent") private var useCustomAccent = false
    @AppStorage("customAccentHex") private var customAccentHex = "E33B4F"
    @AppStorage("customAccentGradient") private var customAccentGradient = true

    private var theme: ZallaTheme {
        ZallaTheme.resolved(themeID: themeID, useCustom: useCustomAccent, customHex: customAccentHex, gradient: customAccentGradient)
    }

    private var hasPage: Bool { browser.selected?.hasPage ?? false }

    var body: some View {
        List {
            if let tab = browser.selected {
                privacyCardSection(tab)
                actionsSection(tab)
            }
            pageSection
            librarySection
            settingsSection
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, 24, for: .scrollContent)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // Keeps the last row, Site CSS, clear of the sheet edge and the home indicator.
            Color.clear
                .frame(height: 88)
                .accessibilityHidden(true)
        }
        .presentationBackground(.regularMaterial)
        .presentationCornerRadius(28)
        .flameConfirmation(isPresented: $confirmFlame, browser: browser, onBurn: { dismiss() })
        .navigationTitle("Menu")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            settingsToolbarItem
            ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
        }
        .sheet(isPresented: $showShare) {
            if let url = browser.selected?.url {
                ActivityShareSheet(items: [url])
            }
        }
        .confirmationDialog("Save as Web Page", isPresented: $showWebPageFormats, titleVisibility: .visible) {
            Button("Web Archive") { saveFromMenu(.webArchive) }
            Button("HTML") { saveFromMenu(.html) }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $showExportShare) {
            if let exportShareURL {
                ActivityShareSheet(items: [exportShareURL])
            }
        }
    }

    private var printRow: some View {
        Button {
            let tab = browser.selected
            dismiss()
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 450_000_000)
                if let tab { PageExportActions.printPage(in: tab) }
            }
        } label: { Label("Print", systemImage: "printer") }
        .disabled(!hasPage)
    }

    private var savePDFRow: some View {
        Button {
            saveFromMenu(.pdf)
        } label: { Label("Save as PDF", systemImage: "doc.richtext") }
        .disabled(!hasPage)
    }

    private var saveWebPageRow: some View {
        Button {
            showWebPageFormats = true
        } label: { Label("Save as Web Page", systemImage: "doc") }
        .disabled(!hasPage)
    }

    private func saveFromMenu(_ format: PageSaveFormat) {
        guard let tab = browser.selected, tab.hasPage else { return }
        Task { @MainActor in
            guard let file = await PageExportActions.export(format, in: tab, store: browser) else { return }
            exportShareURL = file
            showExportShare = true
        }
    }

    private func privacyCardSection(_ tab: BrowserTab) -> some View {
        Section {
            NavigationLink {
                PrivacyReportView(tab: tab)
            } label: {
                MenuPrivacyCard(
                    counts: PrivacyReport.load().overall,
                    blockingOn: tab.hasPage
                        ? ContentBlocker.shared.settings.shouldBlock(url: tab.url)
                        : ContentBlocker.shared.settings.isEnabled,
                    secure: tab.hasOnlySecureContent && tab.hasPage,
                    hasSite: tab.hasPage
                )
            }
            if tab.hasPage {
                SitePrivacyMenuRow(sheet: $sheet)
            }
        }
    }

    private func actionsSection(_ tab: BrowserTab) -> some View {
        Section {
            MenuActionsGrid(
                tab: tab,
                items: MenuTopRow.decode(menuTopRowData).items,
                tint: theme.primary,
                onAction: { performAction($0, tab: tab) }
            )
        } header: {
            HStack {
                Text("My actions")
                Spacer()
                NavigationLink("Edit") {
                    MenuTopRowEditorView(theme: theme)
                }
                .font(.footnote.weight(.semibold))
                .textCase(nil)
            }
        }
    }

    private var pageSection: some View {
        Section {
            shareRow
            printRow
            savePDFRow
            saveWebPageRow
            findRow
            readerRow
            translateRow
            darkModeRow
            if let tab = browser.selected {
                ListenMenuRows(tab: tab, speaker: browser.speaker, onDone: { dismiss() })
            }
            desktopRow
            if showAllPageRows {
                MenuMorePageRows(browser: browser, sheet: $sheet, onDone: { dismiss() })
            } else if hasPage {
                Button {
                    withAnimation { showAllPageRows = true }
                } label: {
                    Label("Show All...", systemImage: "ellipsis.circle")
                }
            }
        }
    }

    private var shareRow: some View {
        Button {
            showShare = true
        } label: { Label("Share...", systemImage: "square.and.arrow.up") }
        .disabled(browser.selected?.url == nil)
    }

    private var findRow: some View {
        Button {
            let tab = browser.selected
            dismiss()
            // The find bar needs the page, not the sheet, to take focus.
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 450_000_000)
                tab?.findOnPage()
            }
        } label: { Label("Find on Page", systemImage: "text.magnifyingglass") }
        .disabled(!hasPage)
    }

    private var readerRow: some View {
        Button {
            browser.selected?.toggleReaderMode(dark: colorScheme == .dark)
            dismiss()
        } label: {
            Label(browser.selected?.isReaderActive == true ? "Exit Reader" : "Reader Mode", systemImage: "doc.plaintext")
        }
        .disabled(!hasPage)
    }

    private var translateRow: some View {
        Button {
            browser.selected?.requestTranslation()
            dismiss()
        } label: {
            Label(
                browser.selected?.isPageTranslated == true ? "Show Original" : "Translate Page",
                systemImage: "globe"
            )
        }
        .disabled(!hasPage || browser.selected?.isReaderActive == true)
    }

    private var darkModeRow: some View {
        Button {
            guard let tab = browser.selected else { return }
            let url = tab.webView.url ?? tab.url
            let next = !ForceDarkMode.isEnabled(for: url)
            ForceDarkMode.setSite(next, for: url)
            tab.applyForceDarkNow()
            ZallaHaptics.play(.selection)
            dismiss()
        } label: {
            HStack {
                Label("Dark Mode for This Site", systemImage: "moon.fill")
                Spacer()
                if ForceDarkMode.isEnabled(for: browser.selected?.webView.url ?? browser.selected?.url) {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                }
            }
        }
        .disabled(!hasPage)
    }

    private var desktopRow: some View {
        Button {
            browser.selected?.toggleDesktopSite()
            dismiss()
        } label: {
            HStack {
                Label("Request Desktop Site", systemImage: "desktopcomputer")
                Spacer()
                if browser.selected?.prefersDesktopSite == true {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                }
            }
        }
        .disabled(!hasPage)
        .accessibilityValue(browser.selected?.prefersDesktopSite == true ? "On" : "Off")
    }

    private var librarySection: some View {
        Section {
            Button {
                sheet = .library
            } label: { Label("Bookmarks and History", systemImage: "books.vertical") }
            Button {
                sheet = .downloads
            } label: { Label("Downloads", systemImage: "arrow.down.circle") }
            Button {
                sheet = .tabs
            } label: { Label("Tabs and Tab Groups", systemImage: "square.on.square") }
        }
    }

    /// Sits in the menu header on every toolbar layout, so Settings is one tap with no scrolling.
    /// iOS 26 otherwise clamps a leading toolbar item to a circle and the word beside the gear disappears.
    /// The word stays a comfortable size at the largest text setting so it does not crowd Menu or Done.
    @ToolbarContentBuilder
    private var settingsToolbarItem: some ToolbarContent {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .topBarLeading) {
                settingsHeaderButton
            }
            .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarLeading) {
                settingsHeaderButton
            }
        }
        #else
        ToolbarItem(placement: .topBarLeading) {
            settingsHeaderButton
        }
        #endif
    }

    private var settingsHeaderButton: some View {
        Button {
            sheet = .settings
        } label: {
            settingsHeaderLabel
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Settings")
        .accessibilityHint("Opens all settings")
    }

    private var settingsHeaderLabel: some View {
        HStack(spacing: 6) {
            Image(systemName: "gearshape")
                .font(.body.weight(.semibold))
                .foregroundStyle(theme.primary)
                .accessibilityHidden(true)
            Text("Settings")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, 12)
        .frame(minWidth: 44, minHeight: 44)
        .frame(maxWidth: 180)
        // Report the real width. Without this the bar keeps only the gear.
        .fixedSize(horizontal: true, vertical: false)
        .background(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.08), in: Capsule())
    }

    private var settingsSection: some View {
        Section {
            Button {
                sheet = .settings
            } label: { Label("All Settings", systemImage: "gearshape") }
        } footer: {
            Text(BurnCopy.menuFooter)
        }
    }

    /// Every My actions button lands here.
    private func performAction(_ item: MenuTopRowItem, tab: BrowserTab) {
        switch item {
        case .back:
            tab.goBack()
            dismiss()
        case .forward:
            tab.goForward()
            dismiss()
        case .reload:
            tab.reloadOrStop()
            dismiss()
        case .tabs:
            sheet = .tabs
        case .settings:
            sheet = .settings
        case .downloads:
            sheet = .downloads
        case .history:
            sheet = .history
        case .share:
            showShare = true
        case .bookmark:
            browser.bookmark(tab)
            dismiss()
        case .find:
            dismiss()
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 450_000_000)
                tab.findOnPage()
            }
        case .newTab:
            browser.addTab()
            dismiss()
        case .newPrivateTab:
            dismiss()
            Task { await browser.openPrivateTab() }
        case .home:
            tab.goHome()
            dismiss()
        case .reader:
            tab.toggleReaderMode(dark: colorScheme == .dark)
            dismiss()
        case .desktopSite:
            tab.toggleDesktopSite()
            dismiss()
        case .privacyReport:
            sheet = .privacyReport
        case .burn:
            confirmFlame = true
        }
    }
}

/// The rest of the page actions, shown after Show All. Unavailable rows hide themselves, as before.
private struct MenuMorePageRows: View {
    @ObservedObject var browser: BrowserStore
    @Binding var sheet: BrowserSheet?
    let onDone: () -> Void

    var body: some View {
        if let tab = browser.selected, tab.hasPage {
            PageZoomControl(tab: tab)
            if FeatureFlags.videoSaverEnabled {
                VideoSaverMenuRow(tab: tab, browser: browser, sheet: $sheet)
            }
            SiteBlockingMenuRows(tab: tab, onDone: onDone)
            SiteToolsMenuRows(tab: tab)
            NavigationLink {
                PrivacyReportView(tab: tab)
            } label: {
                Label("Privacy Report", systemImage: "checklist")
            }
            Button {
                browser.bookmark(tab)
                onDone()
            } label: { Label("Bookmark Page", systemImage: "bookmark") }
            Button {
                browser.addTab()
                onDone()
            } label: { Label("New Tab", systemImage: "plus") }
        }
    }
}

/// Minus, current percent, plus, and reset for the page zoom of the current site.
private struct PageZoomControl: View {
    @ObservedObject var tab: BrowserTab

    var body: some View {
        HStack(spacing: 12) {
            Label("Page zoom", systemImage: "textformat.size")
            Spacer(minLength: 8)
            Button {
                tab.setPageZoom(PageZoom.previous(before: tab.pageZoom))
            } label: {
                Image(systemName: "minus")
                    .frame(width: 32, height: 32)
            }
            .disabled(tab.pageZoom <= PageZoom.minimum + 0.001)
            .accessibilityLabel("Zoom out")
            Button {
                tab.setPageZoom(PageZoom.defaultLevel)
            } label: {
                Text(PageZoom.percentText(tab.pageZoom))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .frame(minWidth: 52)
            }
            .accessibilityLabel("Reset zoom, now \(PageZoom.percentText(tab.pageZoom))")
            Button {
                tab.setPageZoom(PageZoom.next(after: tab.pageZoom))
            } label: {
                Image(systemName: "plus")
                    .frame(width: 32, height: 32)
            }
            .disabled(tab.pageZoom >= PageZoom.maximum - 0.001)
            .accessibilityLabel("Zoom in")
        }
        .buttonStyle(.borderless)
    }
}

/// Small sheet opened from the toolbar Page Zoom button.
private struct PageZoomSheet: View {
    @ObservedObject var tab: BrowserTab
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                PageZoomControl(tab: tab)
                Button("Reset to 100%") {
                    tab.setPageZoom(PageZoom.defaultLevel)
                }
                .disabled(PageZoom.isDefault(tab.pageZoom))
            } footer: {
                Text(tab.isPrivate
                    ? "Private tabs keep this zoom only until the tab closes."
                    : "Zalla remembers this zoom for \(PageZoom.hostKey(for: tab.url) ?? "this site").")
            }
        }
        .navigationTitle("Page Zoom")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
        }
    }
}

private struct TabsView: View {
    @ObservedObject var browser: BrowserStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmCloseAll = false
    @State private var undoClose: (title: String, url: URL?, isPrivate: Bool)?
    @State private var showUndoClose = false
    @ObservedObject private var unlock = ZallaUnlock.shared
    /// Group chosen in the chip bar; nil shows every tab.
    @State private var groupFilter: UUID?
    @State private var showGroupEditor = false
    @State private var editingGroup: TabGroup?
    /// Tab waiting to join a group that is being created from its menu.
    @State private var tabForNewGroup: BrowserTab?
    @State private var showUpsell = false
    @State private var confirmFlame = false
    @State private var tabQuery = ""
    @State private var showingPrivate = false

    private let columns = [GridItem(.adaptive(minimum: 156), spacing: 16)]

    /// Tabs shown in the grid. Search stays inside the current kind, so private tabs never appear in the normal list.
    private var visibleTabs: [BrowserTab] {
        browser.tabs.filter { tab in
            if tab.isPrivate, browser.privateLocked { return false }
            let item = TabSearchItem(title: tab.title, url: tab.url?.absoluteString ?? "", isPrivate: tab.isPrivate)
            guard !TabSearch.filter([item], query: tabQuery, isPrivate: showingPrivate).isEmpty else { return false }
            guard unlock.isUnlocked, let groupFilter else { return true }
            return tab.groupID == groupFilter
        }
    }

    private var hasBothKinds: Bool {
        browser.tabs.contains { $0.isPrivate } && browser.tabs.contains { !$0.isPrivate } && !browser.privateLocked
    }

    private var tabSearchBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            if hasBothKinds {
                Picker("Which tabs", selection: $showingPrivate) {
                    Text("Tabs").tag(false)
                    Text("Private").tag(true)
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("Which tabs")
            }
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search tabs", text: $tabQuery)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityLabel("Search tabs")
                if !tabQuery.isEmpty {
                    Button {
                        tabQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Clear tab search")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    var body: some View {
        ScrollView {
            tabSearchBar
            groupBar
            if visibleTabs.isEmpty, !tabQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("No tabs match that search.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
            }
            LazyVGrid(columns: columns, spacing: 18) {
                ForEach(visibleTabs) { tab in
                    TabPreviewCard(
                        tab: tab,
                        browser: browser,
                        showsGroups: unlock.isUnlocked,
                        onNewGroup: {
                            tabForNewGroup = tab
                            editingGroup = nil
                            showGroupEditor = true
                        },
                        selected: tab.id == browser.selectedID,
                        select: {
                            browser.selectTab(tab)
                            dismiss()
                        },
                        close: {
                            undoClose = (tab.title, tab.url, tab.isPrivate)
                            browser.close(tab)
                            showUndoClose = true
                        }
                    )
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.92)),
                        removal: .move(edge: .leading).combined(with: .opacity)
                    ))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 18)
            .motion(.card, value: browser.tabs.map(\.id))
        }
        .sheet(isPresented: $showGroupEditor) {
            TabGroupEditor(browser: browser, group: editingGroup, onCreated: { created in
                if let tab = tabForNewGroup { browser.assign(tab, to: created) }
                tabForNewGroup = nil
            })
        }
        .sheet(isPresented: $showUpsell) { ZallaUnlockSheet() }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(showingPrivate ? "Private tabs" : "Your tabs")
        .onAppear { showingPrivate = browser.selected?.isPrivate == true }
        .safeAreaInset(edge: .bottom) {
            Group {
                if showUndoClose, let undoClose {
                    HStack {
                        Text("Tab closed")
                            .font(.subheadline)
                        Spacer()
                        Button("Undo") {
                            if undoClose.isPrivate {
                                let url = undoClose.url
                                Task { await browser.openPrivateTab(url: url) }
                            } else {
                                browser.addTab(url: undoClose.url)
                            }
                            showUndoClose = false
                            self.undoClose = nil
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(.ultraThinMaterial)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                            showUndoClose = false
                        }
                    }
                }
            }
            .motion(.bar, value: showUndoClose)
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Menu("New tab", systemImage: "plus") {
                    Button("Regular tab") {
                        let tab = browser.addTab()
                        if unlock.isUnlocked, let group = browser.groups.first(where: { $0.id == groupFilter }) {
                            browser.assign(tab, to: group)
                        }
                        dismiss()
                    }
                    Button("Private tab") {
                        dismiss()
                        Task { await browser.openPrivateTab() }
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if browser.tabs.count > 1 {
                    Button("Close All", role: .destructive) { confirmCloseAll = true }
                }
            }
            ToolbarItem(placement: .bottomBar) {
                Button {
                    confirmFlame = true
                } label: {
                    Label { Text("Burn It All") } icon: { FlameMark(size: 22) }
                }
                .accessibilityHint(BurnCopy.accessibilityHint)
            }
            ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
        }
        .flameConfirmation(isPresented: $confirmFlame, browser: browser, onBurn: { dismiss() })
        .alert("Close all tabs?", isPresented: $confirmCloseAll) {
            Button("Close All", role: .destructive) {
                showUndoClose = false
                undoClose = nil
                browser.closeAllTabs()
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Opens a fresh tab afterward.")
        }
    }
}

private extension TabsView {
    /// Group chips for Zalla Unlock. Without it, one quiet row explains the feature.
    @ViewBuilder var groupBar: some View {
        if unlock.isUnlocked {
            TabGroupBar(
                browser: browser,
                filter: $groupFilter,
                onNewGroup: {
                    tabForNewGroup = nil
                    editingGroup = nil
                    showGroupEditor = true
                },
                onEdit: { group in
                    editingGroup = group
                    showGroupEditor = true
                }
            )
            .padding(.top, 10)
            .onChange(of: browser.groups) { _, groups in
                if let groupFilter, !groups.contains(where: { $0.id == groupFilter }) { self.groupFilter = nil }
            }
        } else {
            Button {
                showUpsell = true
            } label: {
                Label("Tab groups", systemImage: "lock.fill")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.primary.opacity(0.08), in: Capsule())
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 10)
        }
    }
}

private struct TabPreviewCard: View {
    @ObservedObject var tab: BrowserTab
    @ObservedObject var browser: BrowserStore
    let showsGroups: Bool
    let onNewGroup: () -> Void
    let selected: Bool
    let select: () -> Void
    let close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How far the card is dragged sideways while a swipe is in progress.
    @State private var dragX: CGFloat = 0

    private var tabAccessibilityLabel: String {
        var parts = [tab.title]
        if let host = tab.url?.host, !host.isEmpty { parts.append(host) }
        if tab.isPrivate { parts.append("Private") }
        if tab.isSleeping { parts.append("Sleeping") }
        if selected { parts.append("Selected") }
        return parts.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                Group {
                    if let image = tab.previewImage {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Color(uiColor: .secondarySystemFill)
                            .overlay {
                                Image(systemName: tab.isPrivate ? "eye.slash" : "globe")
                                    .font(.largeTitle)
                                    .foregroundStyle(.secondary)
                            }
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 128)
                .clipped()

                Button(action: close) {
                    Image(systemName: "xmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.55))
                        .padding(10)
                        .contentShape(Rectangle())
                        .frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel("Close \(tab.title)")
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    FaviconView(host: tab.url?.host, size: 16, isPrivate: tab.isPrivate)
                    Text(tab.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    if tab.isPrivate {
                        Text("Private")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.primary.opacity(0.12), in: Capsule())
                    }
                    if tab.isSleeping {
                        Image(systemName: "moon.zzz.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Sleeping")
                    }
                    if showsGroups, let group = browser.group(for: tab) {
                        Circle().fill(group.color.color).frame(width: 9, height: 9)
                            .accessibilityLabel("Group \(group.name)")
                    }
                }
                Text(tab.url?.host ?? "Built around you.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(tabAccessibilityLabel)
            .accessibilityHint("Opens this tab")
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : [.isButton])
            .accessibilityAction { select() }
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(selected ? Color.accentColor : Color.clear, lineWidth: 2)
        }
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .offset(x: dragX)
        .opacity(1 - 0.4 * CardSwipe.progress(translation: Double(dragX)))
        .onTapGesture(perform: select)
        .gesture(
            DragGesture(minimumDistance: CGFloat(CardSwipe.startDistance), coordinateSpace: .global)
                .onChanged { value in
                    // The card follows the finger sideways, like a card in Safari's tab view.
                    guard abs(value.translation.width) > abs(value.translation.height) else { return }
                    dragX = CGFloat(CardSwipe.followOffset(translation: Double(value.translation.width)))
                }
                .onEnded { value in
                    if CardSwipe.shouldClose(
                        translationX: Double(value.translation.width),
                        translationY: Double(value.translation.height),
                        predictedX: Double(value.predictedEndTranslation.width)
                    ) {
                        let away = -UIScreen.main.bounds.width
                        withMotion(.card, reduceMotion: reduceMotion) { dragX = away }
                        DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0 : 0.22)) {
                            close()
                            dragX = 0
                        }
                    } else {
                        // A swipe that did not go far enough springs back.
                        withMotion(.card, reduceMotion: reduceMotion) { dragX = 0 }
                    }
                }
        )
        .contextMenu {
            if showsGroups {
                TabGroupMenu(browser: browser, tab: tab, onNewGroup: onNewGroup)
            }
            Button(role: .destructive, action: close) {
                Label("Close Tab", systemImage: "xmark")
            }
        }
    }
}

private struct LibraryView: View {
    @ObservedObject var browser: BrowserStore
    @Environment(\.dismiss) private var dismiss
    @State private var history = false
    @State private var showImporter = false
    @State private var exportURL: URL?

    init(browser: BrowserStore, startsOnHistory: Bool = false) {
        _browser = ObservedObject(wrappedValue: browser)
        _history = State(initialValue: startsOnHistory)
    }
    @State private var showExporter = false
    @State private var message: String?
    @State private var query = ""
    @State private var renameTarget: SavedPage?
    @State private var renameText = ""

    private var filtered: [SavedPage] {
        let pages = history ? browser.history : browser.bookmarks
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return pages }
        return pages.filter {
            $0.title.localizedCaseInsensitiveContains(trimmed)
                || $0.url.absoluteString.localizedCaseInsensitiveContains(trimmed)
        }
    }

    var body: some View {
        List {
            Picker("Library", selection: $history) {
                Text("Bookmarks").tag(false)
                Text("History").tag(true)
            }.pickerStyle(.segmented)

            Section {
                TextField("Search", text: $query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }

            if !history {
                Section {
                    Button {
                        showImporter = true
                    } label: { Label("Import bookmarks from Safari or Chrome", systemImage: "square.and.arrow.down") }
                    Button {
                        exportBookmarks()
                    } label: { Label("Export bookmarks", systemImage: "square.and.arrow.up") }
                    .disabled(browser.bookmarks.isEmpty)
                }
            }

            if filtered.isEmpty {
                Text(history ? "No browsing history" : "No bookmarks yet").foregroundStyle(.secondary)
            }
            ForEach(filtered) { page in
                Button {
                    browser.selected?.load(page.url)
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        FaviconView(host: page.url.host, size: 24)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(page.title).lineLimit(1)
                            Text(page.url.absoluteString).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: !history) {
                    if !history {
                        Button(role: .destructive) {
                            browser.removeBookmark(id: page.id)
                        } label: { Label("Delete", systemImage: "trash") }
                        Button {
                            renameTarget = page
                            renameText = page.title
                        } label: { Label("Rename", systemImage: "pencil") }
                        .tint(.indigo)
                    }
                }
                .contextMenu {
                    if !history {
                        Button {
                            renameTarget = page
                            renameText = page.title
                        } label: { Label("Rename", systemImage: "pencil") }
                        Button(role: .destructive) {
                            browser.removeBookmark(id: page.id)
                        } label: { Label("Delete", systemImage: "trash") }
                    }
                }
            }
        }
        .motion(.fade, value: history)
        .navigationTitle("Your library")
        .onAppear {
            FaviconStore.shared.prefetchKnownSites(
                shortcuts: HomeShortcuts.load(),
                bookmarks: browser.bookmarks,
                history: browser.history
            )
        }
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: BookmarkHTML.importTypes,
            allowsMultipleSelection: false
        ) { result in
            handleImport(result)
        }
        .sheet(isPresented: $showExporter) {
            if let exportURL {
                ActivityShareSheet(items: [exportURL])
            }
        }
        .alert("Bookmarks", isPresented: Binding(
            get: { message != nil },
            set: { if !$0 { message = nil } }
        )) {
            Button("OK") { message = nil }
        } message: { Text(message ?? "") }
        .alert("Rename bookmark", isPresented: Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )) {
            TextField("Title", text: $renameText)
            Button("Save") {
                if let target = renameTarget {
                    browser.renameBookmark(id: target.id, title: renameText)
                }
                renameTarget = nil
            }
            Button("Cancel", role: .cancel) { renameTarget = nil }
        }
    }

    private func exportBookmarks() {
        do {
            exportURL = try BookmarkHTML.writeTemporaryExport(bookmarks: browser.bookmarks)
            showExporter = true
        } catch {
            message = error.localizedDescription
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            message = error.localizedDescription
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                guard let text = BookmarkHTML.text(from: try Data(contentsOf: url)) else {
                    message = "That file could not be read as text. Export bookmarks as HTML from Safari or Chrome and try again."
                    return
                }
                Task { @MainActor in
                    let pages = await BookmarkHTML.parseInBackground(text)
                    let added = browser.importBookmarks(pages)
                    message = added == 0
                        ? "No new bookmarks were found in that file. Zalla reads the HTML file that Safari, Chrome, and Firefox export."
                        : "Imported \(added) bookmark\(added == 1 ? "" : "s")."
                }
            } catch {
                message = error.localizedDescription
            }
        }
    }
}

private struct DownloadsView: View {
    @ObservedObject var browser: BrowserStore
    /// Off when pushed from Settings, where Done would only step back and the Back button does that already.
    var showsDone = true
    @Environment(\.dismiss) private var dismiss
    @State private var shareURL: URL?
    @State private var showShare = false
    @State private var previewURL: URL?
    @State private var confirmClear = false
    @State private var editingPDF: PDFDocumentItem?
    @State private var showPDFUnlock = false
    @ObservedObject private var pdfUnlock = ZallaUnlock.shared

    var body: some View {
        List {
            if browser.downloads.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "arrow.down.circle")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text("Nothing downloaded yet.")
                        .font(.headline)
                    Text("Files you save from the web land here, ready to open or share.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
                .listRowBackground(Color.clear)
            }
            ForEach(browser.downloads) { record in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Image(systemName: record.symbolName)
                            .foregroundStyle(.tint)
                            .accessibilityHidden(true)
                        Text(record.filename).font(.subheadline.weight(.semibold)).lineLimit(1)
                        if record.isPrivate {
                            Text("Private")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.primary.opacity(0.12), in: Capsule())
                        }
                        Spacer()
                        if record.state == .downloading {
                            ProgressView()
                                .controlSize(.small)
                        }
                        Text(stateLabel(record.state))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text(record.sourceURL.host ?? record.sourceURL.absoluteString)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    HStack {
                        Text(record.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        if let bytes = record.byteCount {
                            Text(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if record.state == .completed, let fileURL = record.localFileURL {
                        HStack {
                            Button("Open") {
                                previewURL = fileURL
                            }
                            Button("Share") {
                                shareURL = fileURL
                                showShare = true
                            }
                            if PDFEditorGate.isPDF(fileURL) {
                                Button {
                                    switch PDFEditorGate.action(unlocked: pdfUnlock.isUnlocked) {
                                    case .edit: editingPDF = PDFDocumentItem(url: fileURL)
                                    case .needsUnlock: showPDFUnlock = true
                                    }
                                } label: {
                                    if pdfUnlock.isUnlocked {
                                        Text("Edit PDF")
                                    } else {
                                        Label("Edit PDF", systemImage: "lock.fill")
                                    }
                                }
                                .accessibilityLabel(pdfUnlock.isUnlocked ? "Edit PDF" : "Edit PDF, needs Zalla Unlock")
                            }
                            Button("Delete", role: .destructive) {
                                browser.removeDownload(record)
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(.borderless)
                    } else if record.state == .failed {
                        if let reason = record.errorMessage, !reason.isEmpty {
                            Text(reason)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        HStack {
                            if DownloadsStore.canRetry(record) {
                                Button("Retry") {
                                    browser.retryDownload(record)
                                }
                            }
                            Button("Delete", role: .destructive) {
                                browser.removeDownload(record)
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(.borderless)
                    }
                }
                .padding(.vertical, 4)
            }
            .onDelete { offsets in
                let items = offsets.map { browser.downloads[$0] }
                items.forEach { browser.removeDownload($0) }
            }

            if !browser.downloads.isEmpty {
                Section {
                    Button("Clear all downloads", role: .destructive) { confirmClear = true }
                }
            }
        }
        .navigationTitle("Downloads")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if showsDone { Button("Done") { dismiss() } }
            }
        }
        .sheet(isPresented: $showShare) {
            if let shareURL {
                ActivityShareSheet(items: [shareURL])
            }
        }
        .quickLookPreview($previewURL)
        .fullScreenCover(item: $editingPDF) { item in PDFEditorView(url: item.url) }
        .sheet(isPresented: $showPDFUnlock) { ZallaUnlockSheet() }
        .alert("Clear all downloads?", isPresented: $confirmClear) {
            Button("Clear all", role: .destructive) { browser.clearAllDownloads() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func stateLabel(_ state: DownloadState) -> String {
        switch state {
        case .downloading: return "Downloading"
        case .completed: return "Done"
        case .failed: return "Did not finish"
        }
    }
}

private struct HomePersonalizationView: View {
    @AppStorage(HomeShortcuts.washIntensityKey) private var washIntensity = 0.35
    @AppStorage(HomeShortcuts.showLogoKey) private var showLogo = true
    @AppStorage(LogoStyle.storageKey) private var logoStyleRaw = LogoStyle.auto.rawValue
    @AppStorage(HomeWelcomeMode.storageKey) private var welcomeModeRaw = HomeWelcomeMode.quotes.rawValue
    @AppStorage(HomeWelcomeMode.userNameKey) private var userName = ""
    @AppStorage(HomeShortcuts.showSliderKey) private var showSlider = true
    @AppStorage(HomeShortcuts.showRecentHistoryKey) private var showRecentHistory = true
    @State private var confirmReset = false

    var body: some View {
        Form {
            Section {
                Toggle("Home slider", isOn: $showSlider)
                Toggle("Recently visited", isOn: $showRecentHistory)
                    .disabled(!showSlider)
                NavigationLink("Choose and reorder widgets") {
                    HomeWidgetsCustomizeView()
                }
            } header: {
                Text("Widgets")
            } footer: {
                Text("Swipe the top of a new tab to see your widgets. Tools and Weather can be turned on here. Weather stays off until you turn it on. Recent pages never appear in private tabs.")
            }
            Section("New tab") {
                Toggle("Show Zalla logo", isOn: $showLogo)
                if showLogo {
                    Picker("Logo style", selection: $logoStyleRaw) {
                        ForEach(LogoStyle.allCases) { style in
                            Text(style.rawValue).tag(style.rawValue)
                        }
                    }
                }
                Picker("Welcome", selection: $welcomeModeRaw) {
                    ForEach(HomeWelcomeMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode.rawValue)
                    }
                }
                if welcomeModeRaw == HomeWelcomeMode.name.rawValue {
                    TextField("Your name", text: $userName)
                        .textInputAutocapitalization(.words)
                }
                VStack(alignment: .leading) {
                    Text("Background wash")
                    Slider(value: $washIntensity, in: 0...0.6, step: 0.05)
                }
            }
            Section {
                Button("Reset the new tab page", role: .destructive) { confirmReset = true }
            } footer: {
                Text("Shortcuts themselves are edited from the pencil on the new tab page. Reset removes all your shortcuts and puts these settings back. Logo style Auto picks the red, white, or black logo that stands out on your background.")
            }
        }
        .navigationTitle("Home")
        .alert("Reset the new tab page?", isPresented: $confirmReset) {
            Button("Reset", role: .destructive) {
                HomeShortcuts.resetToDefaults()
                welcomeModeRaw = HomeWelcomeMode.quotes.rawValue
                logoStyleRaw = LogoStyle.auto.rawValue
                userName = ""
                showSlider = true
                showRecentHistory = true
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes every shortcut and restores the default welcome and widgets.")
        }
    }
}

private struct SettingsView: View {
    @ObservedObject var browser: BrowserStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance = "System"
    @AppStorage("themeID") private var themeID = ZallaThemeID.zallaRed.rawValue
    @AppStorage("useCustomAccent") private var useCustomAccent = false
    @AppStorage("customAccentHex") private var customAccentHex = "E33B4F"
    @AppStorage("customAccentGradient") private var customAccentGradient = true
    @AppStorage("appIconPreference") private var appIconPreference = AppIconPreference.default.rawValue
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @AppStorage(ToolbarStyle.storageKey) private var toolbarStyleRaw = ToolbarStyle.classic.rawValue
    @AppStorage(AddressBarPlacement.storageKey) private var addressBarPlacementRaw = AddressBarPlacement.bottom.rawValue
    @AppStorage(ImmersiveLayout.storageKey) private var immersiveLayout = ImmersiveLayout.defaultEnabled
    @AppStorage(BarLayout.storageKey) private var barLayoutRaw = BarLayout.defaultLayout.rawValue
    @AppStorage(BrowsingPolish.pillSwipeKey) private var pillSwipeOn = BrowsingPolish.pillSwipeDefault
    @AppStorage(BrowsingPolish.snapshotsKey) private var snapshotsOn = BrowsingPolish.snapshotsDefault
    @AppStorage(BrowsingPolish.hapticsKey) private var hapticsOn = BrowsingPolish.hapticsDefault
    @AppStorage(BrowsingPolish.quietAccentKey) private var quietAccentOn = BrowsingPolish.quietAccentDefault
    @AppStorage(BrowsingPolish.titleCrossfadeKey) private var titleCrossfadeOn = BrowsingPolish.titleCrossfadeDefault
    @AppStorage(PageColor.storageKey) private var statusBarMatchesPage = PageColor.defaultEnabled
    @AppStorage(ScrollChrome.underStatusBarKey) private var pageUnderStatusBar = ScrollChrome.underStatusBarDefault
    @AppStorage(ScrollChrome.collapseKey) private var collapseToolbarOnScroll = ScrollChrome.collapseDefault
    @AppStorage(HTTPSOnly.storageKey) private var httpsOnlyMode = true
    @AppStorage(BurnEffectPlan.animationKey) private var burnAnimation = true
    @AppStorage(TabSleep.storageKey) private var sleepUnusedTabs = true
    @AppStorage(SwipeNavigation.storageKey) private var swipeNavigation = true
    @AppStorage(PullToRefresh.storageKey) private var pullToRefresh = true
    @AppStorage(QuickAction.storageKey) private var quickActionsOn = QuickAction.defaultEnabled
    @AppStorage(VideoSaver.storageKey) private var videoSaverOn = VideoSaver.defaultEnabled
    @AppStorage(CookieBannerDismiss.storageKey) private var cookieBanners = true
    @AppStorage(FaviconSettings.storageKey) private var showSiteIcons = FaviconSettings.defaultEnabled
    @AppStorage(BraveSearchNotice.storageKey) private var showBraveSearchNotice = BraveSearchNotice.defaultShow
    @AppStorage(PrivacyCover.storageKey) private var privacyCover = PrivacyCover.defaultEnabled
    @AppStorage(AppBanner.storageKey) private var appBanners = AppBanner.defaultEnabled
    @AppStorage(ForceDarkMode.globalKey) private var forceDarkOn = ForceDarkMode.defaultEnabled
    @AppStorage(WebsiteLocation.modeKey) private var websiteLocationRaw = WebsiteLocationMode.ask.rawValue
    @State private var showThemeReminder = false
    @State private var confirmClear = false
    @State private var confirmReset = false
    @State private var iconMessage: String?
    @State private var showImporter = false
    @State private var exportURL: URL?
    @State private var showExporter = false
    @State private var bookmarkMessage: String?
    @State private var customColor = Color(red: 0.89, green: 0.23, blue: 0.31)
    @State private var hexDraft = "E33B4F"
    @State private var redSlider = 0.89
    @State private var greenSlider = 0.23
    @State private var blueSlider = 0.31
    @State private var suggestIconForTheme: ZallaThemeID?
    @State private var showThemeUpsell = false
    @State private var showDetailUpsell = false
    /// The category page a tapped action came from, or nil for the main screen and search results.
    @State private var actionOrigin: SettingsPage?
    @AppStorage(QuickTheme.storageKey) private var quickThemeFullLook = QuickTheme.defaultEnabled
    @AppStorage(NewTabBackground.storageKey) private var newTabBackgroundRaw = NewTabBackground.standard.storageValue
    @AppStorage(ThemePacks.transitionsKey) private var themeTransitionsOn = true
    @AppStorage(ThemeTransitionSpeed.storageKey) private var themeTransitionSpeedRaw = ThemeTransitionSpeed.normal.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var quickThemeKind: ThemeTransitionKind = .jungle
    @State private var quickThemePulse = 0
    @ObservedObject private var unlock = ZallaUnlock.shared
    @Environment(\.colorScheme) private var colorScheme

    private var quickThemePlan: ThemeTransitionPlan? {
        ThemeTransitionPlan.make(
            kind: quickThemeKind, unlocked: unlock.isUnlocked || quickThemeKind.isSeasonal, enabled: themeTransitionsOn,
            reduceMotion: reduceMotion, speed: ThemeTransitionSpeed(stored: themeTransitionSpeedRaw)
        )
    }

    private var theme: ZallaTheme {
        ZallaTheme.resolved(
            themeID: themeID,
            useCustom: useCustomAccent,
            customHex: customAccentHex,
            gradient: customAccentGradient
        )
    }
    private var versionString: String {
        let marketing = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "52"
        return "\(marketing) (\(build))"
    }

    @State private var settingsQuery = ""

    var body: some View {
        withActions(mainList, from: nil)
            .tint(theme.primary)
            .onAppear { loadCustomControls() }
    }

    private var mainList: some View {
        List {
            if settingsQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                mainScreen
            } else {
                searchScreen
            }
        }
        .listStyle(.insetGrouped)
        .zallaSettingsBackground(theme)
        .searchable(text: $settingsQuery, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search Settings")
        .autocorrectionDisabled()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                SettingsDoneButton(tint: theme.primary) { dismiss() }
            }
        }
    }

    // MARK: Actions that open an alert, sheet, or file picker

    /// Build 52: rows on a category page are pushed on top of the main screen, so an alert or sheet attached to the
    /// main screen can't show from there. Every screen that draws these rows carries the same alerts and sheets, and
    /// each one only shows them for taps that came from that screen.
    private func actionBinding(_ flag: Binding<Bool>, from origin: SettingsPage?) -> Binding<Bool> {
        Binding(
            get: { flag.wrappedValue && actionOrigin == origin },
            set: { flag.wrappedValue = $0 }
        )
    }

    private var bookmarkMessageShown: Binding<Bool> {
        Binding(
            get: { bookmarkMessage != nil },
            set: { if !$0 { bookmarkMessage = nil } }
        )
    }

    private func confirmResetApp() {
        Task {
            await browser.resetApp(keepingBookmarks: true)
            hasCompletedOnboarding = false
            dismiss()
        }
    }

    private func confirmClearData() {
        Task { await browser.clearBrowsingData(); dismiss() }
    }

    /// The alerts, sheets, and file picker behind Clear Browsing Data, Reset the App, Import and Export Bookmarks,
    /// and Zalla Unlock. Attached to the main screen and to every category page.
    private func withActions<Content: View>(_ content: Content, from origin: SettingsPage?) -> some View {
        content
            .alert("Clear browsing data and close all tabs?", isPresented: actionBinding($confirmClear, from: origin)) {
                Button("Clear browsing data", role: .destructive) { confirmClearData() }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Reset the App?", isPresented: actionBinding($confirmReset, from: origin)) {
                Button("Reset the App", role: .destructive) { confirmResetApp() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(SettingsCopy.resetMessage)
            }
            .fileImporter(
                isPresented: actionBinding($showImporter, from: origin),
                allowedContentTypes: BookmarkHTML.importTypes,
                allowsMultipleSelection: false
            ) { result in
                handleImport(result)
            }
            .sheet(isPresented: actionBinding($showExporter, from: origin)) {
                if let exportURL {
                    ActivityShareSheet(items: [exportURL])
                }
            }
            .alert("Bookmarks", isPresented: actionBinding(bookmarkMessageShown, from: origin)) {
                Button("OK") { bookmarkMessage = nil }
            } message: { Text(bookmarkMessage ?? "") }
            .sheet(isPresented: actionBinding($showThemeUpsell, from: origin)) { ZallaUnlockSheet() }
    }

    /// Marks which screen a tap came from, then sets the flag that opens the alert or sheet.
    private func act(from origin: SettingsPage?, _ open: () -> Void) {
        actionOrigin = origin
        open()
    }

    // MARK: Build 46 main screen and search

    @ViewBuilder
    private var mainScreen: some View {
        // Redesign phase 4: a themed header and four quick toggles, then the category pages.
        Section {
            SettingsHeaderCard(theme: theme, version: versionString, unlocked: unlock.isUnlocked) {
                act(from: nil) { showThemeUpsell = true }
            }
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0))
            .listRowBackground(Color.clear)
        }
        Section {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                QuickToggleTile(title: SettingsRowID.httpsOnly.title, symbol: SettingsRowID.httpsOnly.symbol, isOn: $httpsOnlyMode, theme: theme)
                QuickToggleTile(title: SettingsRowID.cookieBanners.title, symbol: SettingsRowID.cookieBanners.symbol, isOn: $cookieBanners, theme: theme)
                QuickToggleTile(title: SettingsRowID.privacyCover.title, symbol: SettingsRowID.privacyCover.symbol, isOn: $privacyCover, theme: theme)
                QuickToggleTile(title: SettingsRowID.collapseToolbar.title, symbol: SettingsRowID.collapseToolbar.symbol, isOn: $collapseToolbarOnScroll, theme: theme)
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        } header: {
            Text("Quick toggles")
        }
        ForEach(Array(SettingsPage.mainScreenGroups.enumerated()), id: \.offset) { _, pages in
            Section {
                ForEach(pages) { page in
                    NavigationLink { pageDetail(page) } label: { pageLabel(page) }
                }
            }
        }
        Section {
            Text("Zalla \(versionString)")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
        }
    }

    /// Redesign phase 4: every page icon uses the theme accent, with a short line saying what is inside.
    private func pageLabel(_ page: SettingsPage) -> some View {
        HStack(spacing: 12) {
            SettingsIconTile(symbol: page.symbol, tint: theme.primary)
            VStack(alignment: .leading, spacing: 2) {
                Text(page.title)
                Text(page.contentsLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var searchScreen: some View {
        let results = SettingsRowID.searchResults(settingsQuery).filter { !searchRows($0.rows).isEmpty }
        if results.isEmpty {
            ContentUnavailableView.search(text: settingsQuery)
                .listRowBackground(Color.clear)
        } else {
            ForEach(results) { result in
                Section(result.page.title) {
                    ForEach(searchRows(result.rows), id: \.self) { row in
                        rowView(row)
                    }
                }
            }
        }
    }

    /// Face ID and Auto-clear draw together, and Add Widgets is the Widgets row, so a search shows each drawn row once.
    /// Hidden rows never show.
    private func searchRows(_ rows: [SettingsRowID]) -> [SettingsRowID] {
        var seen: [SettingsRowID] = []
        for row in rows {
            guard let drawn = row.drawnRow else { continue }
            if !seen.contains(drawn) { seen.append(drawn) }
        }
        return seen
    }

    private func pageDetail(_ page: SettingsPage) -> some View {
        withActions(pageList(page), from: page)
    }

    private func pageList(_ page: SettingsPage) -> some View {
        List {
            Section {
                ForEach(page.shownMainRows.filter { $0.kind != .destructive }, id: \.self) { row in
                    rowView(row, from: page)
                }
                if !page.shownMoreRows.isEmpty {
                    MoreOptionsGroup {
                        ForEach(page.shownMoreRows, id: \.self) { row in
                            rowView(row, from: page)
                        }
                    }
                }
            } footer: {
                if let text = footer(for: page) { Text(text) }
            }
            let destructive = page.shownMainRows.filter { $0.kind == .destructive }
            if !destructive.isEmpty {
                // Redesign phase 4: Clear and Reset sit together in their own red card.
                Section {
                    ForEach(destructive, id: \.self) { row in
                        rowView(row, from: page)
                            .listRowBackground(Color.red.opacity(colorScheme == .dark ? 0.16 : 0.08))
                    }
                } header: {
                    Label("Danger zone", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }
            if page == .about {
                promiseSection
                versionSection
            }
        }
        .listStyle(.insetGrouped)
        .zallaSettingsBackground(theme)
        .navigationTitle(page.title)
        .navigationBarTitleDisplayMode(.inline)
        .tint(theme.primary)
    }

    private func footer(for page: SettingsPage) -> String? {
        switch page {
        case .library:
            return "Import and export bookmarks, keep a settings backup, and open downloads."
        case .toolbarAndTabs:
            let extras = FeatureFlags.defaultBrowserEntitled
                ? DefaultBrowser.settingsFooter + " " + DefaultBrowser.quickActionsFooter
                : DefaultBrowser.quickActionsFooter
            return BarLayout.settingsFooter + " " + (page.footer ?? "") + " " + extras
        case .privacy: return (page.footer ?? "") + " " + BurnCopy.settingsHelp
        case .about: return page.footer
        default: return page.footer
        }
    }

    // MARK: Build 41 rows

    private func label(_ row: SettingsRowID, subtitle: String? = nil, value: String? = nil) -> SettingsRowLabel {
        SettingsRowLabel(
            row: row,
            subtitle: subtitle,
            value: value,
            tint: theme.primary,
            locked: row.needsUnlock && !unlock.isUnlocked
        )
    }

    /// Build 46: one live row, drawn the same on its page and in search results. Split by page to keep type checking quick.
    @ViewBuilder
    private func rowView(_ row: SettingsRowID, from origin: SettingsPage? = nil) -> some View {
        switch row.page {
        case .library: libraryRow(row, from: origin)
        case .appearance: appearanceRow(row)
        case .toolbarAndTabs: toolbarAndTabsRow(row)
        case .homeAndNewTab: homeAndNewTabRow(row)
        case .search: searchRow(row)
        case .privacy: privacyRow(row, from: origin)
        case .websites: websitesRow(row)
        case .tools: toolsRow(row)
        case .about: aboutRow(row, from: origin)
        }
    }

    @ViewBuilder
    private func libraryRow(_ row: SettingsRowID, from origin: SettingsPage?) -> some View {
        switch row {
        case .importBookmarks:
            Button { act(from: origin) { showImporter = true } } label: { label(.importBookmarks).contentShape(Rectangle()) }
                .buttonStyle(.plain)
        case .settingsBackup:
            NavigationLink { SettingsBackupView() } label: { label(.settingsBackup) }
        case .exportBookmarks:
            Button { act(from: origin) { exportBookmarks() } } label: { label(.exportBookmarks).contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .disabled(browser.bookmarks.isEmpty)
        case .downloads:
            NavigationLink { DownloadsView(browser: browser, showsDone: false) } label: { label(.downloads) }
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func appearanceRow(_ row: SettingsRowID) -> some View {
        switch row {
        case .themePacks:
            NavigationLink { ThemePacksView() } label: { label(.themePacks) }
        case .appearance:
            Picker(selection: $appearance) {
                ForEach(["System", "Light", "Dark"], id: \.self) { Text($0).tag($0) }
            } label: { label(.appearance) }
        case .themeAndAccent:
            NavigationLink { themeDetail } label: { label(.themeAndAccent, value: useCustomAccent ? "Custom" : theme.id.displayName) }
        case .appIcon:
            NavigationLink { iconDetail } label: { label(.appIcon) }
        case .browsingHaptics:
            Toggle(isOn: $hapticsOn) { label(.browsingHaptics) }
                .onChange(of: hapticsOn) { _, on in
                    if on { ZallaHaptics.play(.selection, enabled: true) }
                }
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func toolbarAndTabsRow(_ row: SettingsRowID) -> some View {
        switch row {
        case .barLayout:
            // Redesign phase 4: one Layout picker, shared with setup, in place of Address Bar, Bar Layout, and
            // Toolbar Style. It writes the same three settings, so nothing a person chose before is lost.
            VStack(alignment: .leading, spacing: 12) {
                label(.barLayout)
                LayoutPresetPicker(theme: theme, isDark: previewIsDark)
            }
            .padding(.vertical, 6)
        case .addressBar, .toolbarStyle:
            // Drawn inside the Layout picker above.
            EmptyView()
        case .customizeToolbar:
            NavigationLink { ToolbarEditorView(theme: theme) } label: { label(.customizeToolbar) }
        case .customizeActions:
            NavigationLink { MenuTopRowEditorView(theme: theme) } label: { label(.customizeActions) }
        case .immersive:
            Toggle(isOn: $immersiveLayout) { label(.immersive) }
        case .statusBarColor:
            Toggle(isOn: $statusBarMatchesPage) { label(.statusBarColor) }
                .disabled(!immersiveLayout)
        case .pageUnderStatusBar:
            Toggle(isOn: $pageUnderStatusBar) { label(.pageUnderStatusBar) }
                .disabled(!immersiveLayout)
        case .collapseToolbar:
            Toggle(isOn: $collapseToolbarOnScroll) { label(.collapseToolbar) }
        case .sleepTabs:
            Toggle(isOn: $sleepUnusedTabs) { label(.sleepTabs) }
        case .edgeSwipes:
            Toggle(isOn: $swipeNavigation) { label(.edgeSwipes) }
                .onChange(of: swipeNavigation) { _, newValue in
                    browser.tabs.forEach { $0.setSwipeNavigation(newValue) }
                }
        case .pullToRefresh:
            Toggle(isOn: $pullToRefresh) { label(.pullToRefresh) }
                .onChange(of: pullToRefresh) { _, newValue in
                    browser.tabs.forEach { $0.setPullToRefresh(newValue) }
                }
        case .pillSwipeTabs:
            Toggle(isOn: $pillSwipeOn) { label(.pillSwipeTabs) }
        case .pageSnapshots:
            Toggle(isOn: $snapshotsOn) { label(.pageSnapshots) }
                .onChange(of: snapshotsOn) { _, on in
                    if !on { PageSnapshotCache.shared.removeAll() }
                }
        case .browsingHaptics:
            Toggle(isOn: $hapticsOn) { label(.browsingHaptics) }
        case .quietAccent:
            Toggle(isOn: $quietAccentOn) { label(.quietAccent) }
        case .titleCrossfade:
            Toggle(isOn: $titleCrossfadeOn) { label(.titleCrossfade) }
        case .iconQuickActions:
            Toggle(isOn: $quickActionsOn) { label(.iconQuickActions) }
        case .defaultBrowser:
            Button {
                DefaultBrowserPrompt.openSettings()
            } label: {
                label(.defaultBrowser).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the default browser settings")
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func homeAndNewTabRow(_ row: SettingsRowID) -> some View {
        switch row {
        case .addWidgets:
            NavigationLink { WidgetsSettingsView(browser: browser) } label: { label(.addWidgets) }
        case .newTabPage:
            NavigationLink { HomePersonalizationView() } label: { label(.newTabPage) }
        case .widgets:
            NavigationLink { WidgetsSettingsView(browser: browser) } label: { label(.widgets) }
        case .homeWidgets:
            NavigationLink { HomeWidgetsCustomizeView(bookmarks: browser.bookmarks) } label: { label(.homeWidgets) }
        case .weatherWidget:
            NavigationLink { HomeWeatherSettingsView() } label: { label(.weatherWidget) }
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func searchRow(_ row: SettingsRowID) -> some View {
        switch row {
        case .searchEngine:
            SearchEngineSettingsRows()
        case .location:
            NavigationLink { LocationSettingsView() } label: { label(.location) }
        case .searchShortcuts:
            NavigationLink { SearchShortcutsView() } label: { label(.searchShortcuts) }
        case .braveSearchNotice:
            Toggle(isOn: $showBraveSearchNotice) { label(.braveSearchNotice) }
                .onChange(of: showBraveSearchNotice) { _, _ in
                    NotificationCenter.default.post(name: .zallaScriptsChanged, object: nil)
                    browser.selected?.webView.reload()
                }
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func privacyRow(_ row: SettingsRowID, from origin: SettingsPage?) -> some View {
        switch row {
        case .contentBlocking:
            NavigationLink { ContentBlockingView() } label: { label(.contentBlocking) }
        case .privacyShield:
            NavigationLink { PrivacyShieldView() } label: { label(.privacyShield) }
        case .privacyReport:
            if let tab = browser.selected {
                NavigationLink { PrivacyReportView(tab: tab) } label: { label(.privacyReport) }
            }
        case .httpsOnly:
            Toggle(isOn: $httpsOnlyMode) { label(.httpsOnly) }
        case .cookieBanners:
            Toggle(isOn: $cookieBanners) { label(.cookieBanners) }
        case .showSiteIcons:
            Toggle(isOn: $showSiteIcons) { label(.showSiteIcons) }
                .onChange(of: showSiteIcons) { _, on in
                    FaviconSettings.setEnabled(on)
                    if on {
                        FaviconStore.shared.prefetchKnownSites(
                            shortcuts: HomeShortcuts.load(),
                            bookmarks: browser.bookmarks,
                            history: browser.history
                        )
                    }
                }
        case .privateTabLock:
            PremiumPrivacyRows()
        case .autoClear:
            // Drawn by PremiumPrivacyRows together with Face ID for private tabs.
            EmptyView()
        case .privacyCover:
            Toggle(isOn: $privacyCover) { label(.privacyCover) }
        case .burnEffect:
            Toggle(isOn: $burnAnimation) { label(.burnEffect) }
        case .clearData:
            Button(role: .destructive) { act(from: origin) { confirmClear = true } } label: { label(.clearData) }
                .disabled(browser.clearingData)
        case .resetApp:
            Button(role: .destructive) { act(from: origin) { confirmReset = true } } label: { label(.resetApp) }
                .disabled(browser.clearingData)
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func websitesRow(_ row: SettingsRowID) -> some View {
        switch row {
        case .videoSaver:
            if FeatureFlags.videoSaverEnabled {
                Toggle(isOn: $videoSaverOn) {
                    label(.videoSaver, subtitle: VideoSaver.settingsFooter(unlocked: unlock.isUnlocked))
                }
                .onChange(of: videoSaverOn) { _, _ in
                    NotificationCenter.default.post(name: .zallaScriptsChanged, object: nil)
                }
            }
        case .websiteLocation:
            Picker(selection: $websiteLocationRaw) {
                ForEach(WebsiteLocationMode.allCases) { mode in
                    Text(mode.title).tag(mode.rawValue)
                }
            } label: { label(.websiteLocation) }
            .onChange(of: websiteLocationRaw) { _, _ in
                NotificationCenter.default.post(name: .zallaScriptsChanged, object: nil)
            }
        case .appBanners:
            Toggle(isOn: $appBanners) { label(.appBanners) }
        case .pageZoom:
            NavigationLink { PageZoomListView() } label: { label(.pageZoom) }
        case .forceDarkWebsites:
            Toggle(isOn: $forceDarkOn) { label(.forceDarkWebsites) }
                .onChange(of: forceDarkOn) { _, _ in
                    ZallaHaptics.play(.selection)
                    NotificationCenter.default.post(name: .zallaScriptsChanged, object: nil)
                }
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func toolsRow(_ row: SettingsRowID) -> some View {
        switch row {
        case .networkSpeed:
            NavigationLink { NetworkSpeedView() } label: { label(.networkSpeed) }
        case .howTo:
            NavigationLink { HowToListView() } label: { label(.howTo) }
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func aboutRow(_ row: SettingsRowID, from origin: SettingsPage?) -> some View {
        switch row {
        case .zallaUnlock:
            Button {
                act(from: origin) { showThemeUpsell = true }
            } label: {
                label(.zallaUnlock, value: unlock.isUnlocked ? "Unlocked" : "Optional").contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens Zalla Unlock")
        case .supportZalla:
            NavigationLink { SupportZallaView(theme: theme) } label: { SupportZallaRow(theme: theme) }
        case .privacyPolicy:
            Link(destination: URL(string: "https://zalla.gg/privacy/")!) { label(.privacyPolicy) }
                .buttonStyle(.plain)
        case .support:
            Link(destination: URL(string: "https://zalla.gg/support/")!) { label(.support) }
                .buttonStyle(.plain)
        case .acknowledgements:
            NavigationLink { AcknowledgementsView() } label: { label(.acknowledgements) }
        case .about:
            NavigationLink { AboutView() } label: { label(.about) }
        case .shareZalla:
            ShareZallaButton { label(.shareZalla) }
        default:
            EmptyView()
        }
    }

    private var promiseSection: some View {
        Section("Our promise") {
            Label(SettingsCopy.libraryStaysHere, systemImage: "person.crop.circle.badge.checkmark")
            Label("No built-in analytics or advertising SDKs", systemImage: "hand.raised")
            Label("Bookmarks and history saved on this device", systemImage: "iphone")
            Text("Websites and your chosen search engine receive the requests you send them. Zalla does not provide a VPN or anonymity service.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var versionSection: some View {
        Section("Version") {
            Text("Zalla \(versionString)")
            Text("Core browsing, blocking of trackers and common ads, Privacy Shield, HTTPS-Only Mode, Burn It All, the privacy report, and image export are free. Zalla Unlock is an optional one-time purchase for stronger blocking, Face ID for private tabs, tab groups, listening to pages, per-site CSS, scheduled auto-clear, background packs, and the Space, Jungle, Volcano, Deep Ocean, Retro Arcade, Neon City, Arctic, and Cherry Blossom theme packs.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    // MARK: Detail screens

    private var themeDetail: some View {
        detailChrome(
            Form {
                Section {
                    ChromeStylePreview(
                        style: ToolbarStyle(rawValue: toolbarStyleRaw) ?? .classic,
                        placement: AddressBarPlacement(rawValue: addressBarPlacementRaw) ?? .bottom,
                        isDark: previewIsDark,
                        theme: theme
                    )
                    .padding(.vertical, 6)
                    if showThemeReminder {
                        UnlockReminderBanner(surface: .themePicker, onDismiss: { showThemeReminder = false })
                    }
                    themeRow(title: "Quick theme", ids: ZallaThemeID.featured)
                    seasonalRow
                    NavigationLink {
                        ThemePacksView()
                    } label: {
                        Label("Explore theme packs", systemImage: "sparkles")
                    }
                    Toggle("Themes apply the full look", isOn: $quickThemeFullLook)
                    DisclosureGroup("More accents") {
                        themeRow(title: nil, ids: ZallaThemeID.secondary)
                    }
                    Toggle("Custom accent", isOn: $useCustomAccent)
                    if useCustomAccent {
                        ColorPicker("Color", selection: $customColor, supportsOpacity: false)
                            .onChange(of: customColor) { _, newValue in
                                syncFromColor(newValue)
                            }
                        VStack(alignment: .leading, spacing: 8) {
                            labeledSlider("Red", value: $redSlider)
                            labeledSlider("Green", value: $greenSlider)
                            labeledSlider("Blue", value: $blueSlider)
                        }
                        .onChange(of: redSlider) { _, _ in syncFromSliders() }
                        .onChange(of: greenSlider) { _, _ in syncFromSliders() }
                        .onChange(of: blueSlider) { _, _ in syncFromSliders() }
                        HStack {
                            Text("#")
                            TextField("Hex", text: $hexDraft)
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled()
                                .onSubmit(applyHexDraft)
                            Button("Apply", action: applyHexDraft)
                        }
                        Toggle("Gradient accent", isOn: $customAccentGradient)
                        Button("Use closest matching icon") {
                            let suggested = ZallaTheme.closestAppIcon(forCustomHex: customAccentHex)
                            appIconPreference = suggested.rawValue
                            applyIcon(suggested)
                        }
                    }
                } header: {
                    Text("Theme and accent")
                } footer: {
                    Text("Tap a theme to apply it: the accent, and for a theme pack also its app icon, new tab background, and refresh transition. Jungle, Volcano, Deep Ocean, Retro Arcade, Neon City, Arctic, Cherry Blossom, Sahara, Lantern, Monsoon, Northwoods, Lake Superior, Midnight Ember, Aurora, and OLED Void need Zalla Unlock, and so does the full Space look. Seasonal themes are free and show up during their season. Themes are optional, and turning off Themes apply the full look makes a tap set the accent only. Zalla Red remains the default. Custom colors map to the closest matching accent icon.")
                }
            }
            .onAppear {
                showThemeReminder = UnlockReminder.shouldShow(
                    surface: .themePicker, record: UnlockReminder.load(), unlocked: unlock.isUnlocked
                )
            }
            .motion(.bar, value: useCustomAccent)
            .navigationTitle("Theme and Accent")
        )
    }

    private var iconDetail: some View {
        detailChrome(
            Form {
                Section {
                    iconGrid
                    .onChange(of: appIconPreference) { _, newValue in
                        applyIcon(AppIconPreference(rawValue: newValue) ?? .default)
                    }
                    if let iconMessage {
                        Text(iconMessage).font(.footnote).foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("Every accent has a matching icon, plus Dark and Tinted. Seasonal icons show up during their season.")
                }
            }
            .motion(.fade, value: iconMessage)
            .navigationTitle("App Icon")
        )
    }

    /// Theme and icon screens carry their own alert, Unlock sheet, and transition overlay, so they work once pushed.
    private func detailChrome<Content: View>(_ content: Content) -> some View {
        content
            .navigationBarTitleDisplayMode(.inline)
            .alert(
                "Use a matching app icon?",
                isPresented: Binding(
                    get: { suggestIconForTheme != nil },
                    set: { if !$0 { suggestIconForTheme = nil } }
                )
            ) {
                if let id = suggestIconForTheme {
                    let suggested = id.suggestedAppIcon
                    Button("Use \(suggested.displayName) icon") {
                        appIconPreference = suggested.rawValue
                        applyIcon(suggested)
                        suggestIconForTheme = nil
                    }
                    Button("Keep current icon", role: .cancel) { suggestIconForTheme = nil }
                }
            } message: {
                if let id = suggestIconForTheme {
                    Text("\(id.displayName) pairs well with the \(id.suggestedAppIcon.displayName) icon.")
                }
            }
            .sheet(isPresented: $showDetailUpsell) { ZallaUnlockSheet() }
            .overlay {
                ThemeTransitionOverlay(plan: quickThemePlan, pulse: quickThemePulse)
            }
    }

    private var previewIsDark: Bool {
        switch appearance {
        case "Dark": return true
        case "Light": return false
        default: return colorScheme == .dark
        }
    }

    private var iconGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 12)], spacing: 14) {
            // Seasonal icons show only in season, except the one in use, which stays until it is changed.
            ForEach(AppIconPreference.allCases.filter { $0.canPick(on: SeasonDay(Date())) || $0.rawValue == appIconPreference }) { option in
                iconOption(option)
            }
        }
        .padding(.vertical, 6)
    }

    private func iconOption(_ option: AppIconPreference) -> some View {
        let isSelected = appIconPreference == option.rawValue
        return Button {
            if option.requiresUnlock && !unlock.isUnlocked {
                showDetailUpsell = true
                return
            }
            guard option.canPick(on: SeasonDay(Date())) else { return }
            appIconPreference = option.rawValue
        } label: {
            VStack(spacing: 6) {
                Image(option.previewImageName)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
                    }
                    .padding(3)
                    .overlay {
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .strokeBorder(isSelected ? theme.primary : Color.clear, lineWidth: 2.5)
                    }
                    .scaleEffect(isSelected ? 1.06 : 1)
                    .motion(.pop, value: isSelected)
                Text(option.requiresUnlock && !unlock.isUnlocked ? "\(option.displayName) \u{1F512}" : option.displayName)
                    .font(.caption2)
                    .foregroundStyle(isSelected ? theme.primary : .secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(option.displayName) icon")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Free holiday and season themes. Only the ones in season show, plus the chosen one if its season ended.
    @ViewBuilder
    private var seasonalRow: some View {
        let today = SeasonDay(Date())
        let chosen = useCustomAccent ? nil : ZallaThemeID(rawValue: themeID)
        let ids = SeasonalWindows.pickerList(on: today, chosen: chosen)
        if !ids.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Seasonal")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], spacing: 12) {
                    ForEach(ids) { id in
                        let swatch = ZallaTheme.theme(for: id)
                        let isChosen = !useCustomAccent && themeID == id.rawValue
                        let caption = SeasonalWindows.caption(for: id, on: today)
                        Button {
                            selectTheme(id)
                        } label: {
                            VStack(spacing: 4) {
                                Circle()
                                    .fill(swatch.gradient)
                                    .frame(width: 34, height: 34)
                                    .overlay {
                                        if isChosen {
                                            Image(systemName: "checkmark")
                                                .font(.caption.bold())
                                                .foregroundStyle(.white)
                                        }
                                    }
                                    .scaleEffect(isChosen ? 1.1 : 1)
                                    .motion(.pop, value: isChosen)
                                Text(id.displayName)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                Text(caption)
                                    .font(.system(size: 9))
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(id.displayName), \(caption)")
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder
    private func themeRow(title: String?, ids: [ZallaThemeID]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 8)], spacing: 12) {
                ForEach(ids) { id in
                    let swatch = ZallaTheme.theme(for: id)
                    let isChosen = !useCustomAccent && themeID == id.rawValue
                    Button {
                        selectTheme(id)
                    } label: {
                        VStack(spacing: 6) {
                            Circle()
                                .fill(swatch.gradient)
                                .frame(width: 34, height: 34)
                                .overlay {
                                    if isChosen {
                                        Image(systemName: "checkmark")
                                            .font(.caption.bold())
                                            .foregroundStyle(.white)
                                            .transition(.scale.combined(with: .opacity))
                                    }
                                }
                                .scaleEffect(isChosen ? 1.1 : 1)
                                .motion(.pop, value: isChosen)
                            VStack(spacing: 2) {
                                Text(id.displayName)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                    .minimumScaleFactor(0.75)
                                    .multilineTextAlignment(.center)
                                if id.requiresUnlock && !unlock.isUnlocked {
                                    Text("Unlock")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.secondary.opacity(0.16), in: Capsule())
                                        .accessibilityHidden(true)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(id.requiresUnlock && !unlock.isUnlocked ? "\(id.displayName), needs Zalla Unlock" : id.displayName)
                }
            }
        }
        .padding(.vertical, 4)
    }

    /// A swatch tap. Packs apply the whole look, plain accents set the color, locked themes open Zalla Unlock.
    /// Either way the custom accent is switched off, as before.
    private func selectTheme(_ id: ZallaThemeID) {
        // An out of season theme can stay applied but can't be picked again.
        guard SeasonalWindows.canPick(id, on: SeasonDay(Date())) else { return }
        switch QuickTheme.action(for: id, unlocked: unlock.isUnlocked, fullLook: quickThemeFullLook) {
        case .needsUnlock:
            showDetailUpsell = true
        case .accentOnly:
            useCustomAccent = false
            themeID = id.rawValue
            suggestIconForTheme = id
            if let flair = SeasonalFlair.kind(for: id) {
                quickThemeKind = flair
                quickThemePulse += 1
            }
        case .fullPack(let pack):
            useCustomAccent = false
            themeID = pack.themeID.rawValue
            appIconPreference = pack.icon.rawValue
            applyIcon(pack.icon)
            newTabBackgroundRaw = NewTabBackground.preset(pack.backgroundPresetID).storageValue
            quickThemeKind = pack.transition
            quickThemePulse += 1
        }
    }

    private func labeledSlider(_ title: String, value: Binding<Double>) -> some View {
        HStack {
            Text(title).frame(width: 52, alignment: .leading)
            Slider(value: value, in: 0...1)
        }
    }

    private func loadCustomControls() {
        hexDraft = ZallaTheme.normalizeHex(customAccentHex) ?? "E33B4F"
        let rgb = ZallaTheme.rgbComponents(from: hexDraft)
        redSlider = rgb.0
        greenSlider = rgb.1
        blueSlider = rgb.2
        customColor = Color(red: rgb.0, green: rgb.1, blue: rgb.2)
    }

    private func syncFromColor(_ color: Color) {
        #if canImport(UIKit)
        let ui = UIColor(color)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        redSlider = Double(r)
        greenSlider = Double(g)
        blueSlider = Double(b)
        syncFromSliders()
        #endif
    }

    private func syncFromSliders() {
        let hex = ZallaTheme.hexString(r: redSlider, g: greenSlider, b: blueSlider)
        customAccentHex = hex
        hexDraft = hex
        customColor = Color(red: redSlider, green: greenSlider, blue: blueSlider)
        useCustomAccent = true
    }

    private func applyHexDraft() {
        guard let normalized = ZallaTheme.normalizeHex(hexDraft) else { return }
        customAccentHex = normalized
        hexDraft = normalized
        let rgb = ZallaTheme.rgbComponents(from: normalized)
        redSlider = rgb.0
        greenSlider = rgb.1
        blueSlider = rgb.2
        customColor = Color(red: rgb.0, green: rgb.1, blue: rgb.2)
        useCustomAccent = true
    }

    private func applyIcon(_ preference: AppIconPreference) {
        AppIconPreference.apply(preference) { message in
            if let message {
                iconMessage = message
            } else {
                iconMessage = preference == .default
                    ? "Using the default icon."
                    : "Icon updated to \(preference.rawValue)."
            }
        }
    }

    private func exportBookmarks() {
        do {
            exportURL = try BookmarkHTML.writeTemporaryExport(bookmarks: browser.bookmarks)
            showExporter = true
        } catch {
            bookmarkMessage = error.localizedDescription
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            bookmarkMessage = error.localizedDescription
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                guard let text = BookmarkHTML.text(from: data) else {
                    bookmarkMessage = "That file could not be read as text. Export bookmarks as HTML from Safari or Chrome and try again."
                    return
                }
                Task { @MainActor in
                    let pages = await BookmarkHTML.parseInBackground(text)
                    let added = browser.importBookmarks(pages)
                    bookmarkMessage = added == 0
                        ? "No new bookmarks were found in that file. Zalla reads the HTML file that Safari, Chrome, and Firefox export."
                        : "Imported \(added) bookmark\(added == 1 ? "" : "s")."
                }
            } catch {
                bookmarkMessage = error.localizedDescription
            }
        }
    }
}


// MARK: - Build 43 Safari style bar views

/// The loading bar for Classic, Compact, and Quick Action. It watches only the tab's progress, so a progress tick
/// redraws this bar and nothing else.
private struct TabProgressBar: View {
    @ObservedObject var progress: LoadProgress
    let tint: Color

    var body: some View {
        ProgressView(value: progress.value)
            .tint(tint)
            .motion(.progress, value: progress.value)
    }
}

/// The thin loading line inside the Safari style pill. An overlay with a fixed height, so the bar never moves.
private struct SafariProgressLine: View {
    @ObservedObject var progress: LoadProgress
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            Capsule()
                .fill(tint)
                .frame(width: max(geo.size.width * CGFloat(progress.value), 6), height: SafariBarMetrics.progressHeight)
                .animation(.easeOut(duration: 0.25), value: progress.value)
        }
        .frame(height: SafariBarMetrics.progressHeight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// One row: buttons left of the pill, the pill, buttons right of it. Buttons that leave (Back or Forward with
/// nowhere to go) fade and scale out, and the pill takes their space in the same spring. Every button has a fixed
/// size, so only the pill's width changes.
private struct SafariBarRow<Item: View, Pill: View>: View {
    let leading: [SafariBarSegment]
    let trailing: [SafariBarSegment]
    /// Build 45: the same on both sides however many buttons show.
    let sideInset: CGFloat
    let collapsed: Bool
    let editing: Bool
    let reduceMotion: Bool
    @ViewBuilder let item: (SafariBarSegment) -> Item
    @ViewBuilder let pill: () -> Pill

    private var spring: Animation {
        reduceMotion
            ? .easeInOut(duration: 0.2)
            : .spring(response: SafariBarMetrics.springResponse, dampingFraction: SafariBarMetrics.springDamping)
    }

    private var buttonTransition: AnyTransition {
        reduceMotion ? .opacity : .scale(scale: SafariBarMetrics.hiddenButtonScale).combined(with: .opacity)
    }

    var body: some View {
        HStack(spacing: collapsed ? 0 : SafariBarMetrics.spacing) {
            if !editing {
                ForEach(leading) { segment in
                    item(segment)
                        .frame(width: SafariBarMetrics.width(of: segment), height: SafariBarMetrics.buttonSize)
                        .modifier(CollapsingControls(collapsed: collapsed, reduceMotion: reduceMotion, zeroWidth: true))
                        .transition(buttonTransition)
                }
            }
            pill()
            if !editing {
                ForEach(trailing) { segment in
                    item(segment)
                        .frame(width: SafariBarMetrics.width(of: segment), height: SafariBarMetrics.buttonSize)
                        .modifier(CollapsingControls(collapsed: collapsed, reduceMotion: reduceMotion, zeroWidth: true))
                        .transition(buttonTransition)
                }
            }
        }
        .frame(height: collapsed ? SafariBarMetrics.collapsedHeight : SafariBarMetrics.height)
        .padding(.horizontal, sideInset)
        .animation(spring, value: leading)
        .animation(spring, value: trailing)
        .animation(spring, value: editing)
    }
}

/// Bold page title over the lock and domain, reload on the right, or the address field while editing.
private struct SafariPillView<Field: View, TabsButton: View, Subtitle: View, Reload: View>: View {
    let title: String
    let hasPage: Bool
    let isLoading: Bool
    let collapsed: Bool
    let editing: Bool
    let showsTabsInPill: Bool
    let reduceMotion: Bool
    let progress: LoadProgress
    let tint: Color
    let crossfadeTitle: Bool
    var onBeginEditing: () -> Void = {}
    @ViewBuilder let field: () -> Field
    @ViewBuilder let tabsButton: () -> TabsButton
    @ViewBuilder let subtitle: () -> Subtitle
    @ViewBuilder let reload: () -> Reload

    private var hidesPrompt: Bool { false }

    var body: some View {
        if hidesPrompt {
            Color.clear
                .frame(width: 0, height: collapsed ? SafariBarMetrics.collapsedHeight : SafariBarMetrics.height)
                .accessibilityHidden(true)
        } else {
            promptBody
        }
    }

    private var promptBody: some View {
        HStack(spacing: collapsed ? 0 : 8) {
            if editing {
                field()
            } else {
                if showsTabsInPill {
                    tabsButton()
                        .modifier(CollapsingControls(collapsed: collapsed, reduceMotion: reduceMotion, zeroWidth: true))
                }
                VStack(alignment: .center, spacing: 0) {
                    SafariPillTitle(title: title, collapsed: collapsed, crossfade: crossfadeTitle, onBeginEditing: onBeginEditing)
                    if hasPage {
                        subtitle()
                            .modifier(CollapsingControls(collapsed: collapsed, reduceMotion: reduceMotion, zeroWidth: false))
                    }
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .onTapGesture(perform: onBeginEditing)
                if hasPage {
                    reload()
                        .frame(width: 28, height: 28)
                        .modifier(CollapsingControls(collapsed: collapsed, reduceMotion: reduceMotion, zeroWidth: true))
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .frame(height: collapsed ? SafariBarMetrics.collapsedHeight : SafariBarMetrics.height)
        .background(.ultraThinMaterial, in: Capsule(style: .continuous))
        .overlay(alignment: .bottom) {
            if isLoading, !editing {
                SafariProgressLine(progress: progress, tint: tint)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 3)
                    .transition(.opacity)
            }
        }
        .overlay(Capsule().stroke(Color.primary.opacity(0.08), lineWidth: 1))
        .shadow(color: .black.opacity(0.16), radius: 10, y: 3)
        .contentShape(Capsule())
    }
}


// MARK: - Build 44 views

/// The pill title. With crossfade on, a new title fades in over the old one instead of swapping.
private struct SafariPillTitle: View {
    let title: String
    let collapsed: Bool
    let crossfade: Bool
    var onBeginEditing: () -> Void = {}

    var body: some View {
        ZStack {
            Button(action: onBeginEditing) {
                Text(title)
                    .font(collapsed ? .footnote.weight(.semibold) : .subheadline.weight(.bold))
                    .lineLimit(1)
                    .foregroundStyle(.primary)
                    .id(crossfade ? title : "")
                    .transition(.opacity)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("address.provider")
            .accessibilityHint("Double tap to edit address or search")
        }
        .animation(crossfade ? .easeInOut(duration: 0.22) : nil, value: title)
    }
}

/// Quiet Safari style buttons: neutral gray icons, the accent only while pressed.
private struct SafariBarButtonStyle: ButtonStyle {
    static let quietColor = Color.primary.opacity(0.78)
    let accent: Color
    let quiet: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(quiet && !configuration.isPressed ? SafariBarButtonStyle.quietColor : accent)
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

/// The last picture of a page, laid over it while it draws after going back or switching tabs.
private struct TransitionSnapshotView: View {
    let image: UIImage

    var body: some View {
        Image(uiImage: image)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .transition(.opacity)
    }
}

/// The tab beside this one, sliding in from the side the page is moving away from.
private struct TabSwipeNeighbor: View {
    let image: UIImage?
    let offset: CGFloat
    let width: CGFloat

    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .clipped()
            }
        }
        .offset(x: offset < 0 ? offset + width : offset - width)
        .accessibilityHidden(true)
    }
}


/// Build 45: the glass circle around a Back or Forward button, left off inside the shared capsule.
private struct HoldCircleChrome: ViewModifier {
    let on: Bool

    func body(content: Content) -> some View {
        if on {
            content
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().stroke(Color.primary.opacity(0.08), lineWidth: 1))
                .shadow(color: .black.opacity(0.16), radius: 10, y: 3)
        } else {
            content
        }
    }
}
