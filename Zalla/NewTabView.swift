import SwiftUI

struct NewTabView: View {
    @ObservedObject var browser: BrowserStore
    @ObservedObject var tab: BrowserTab
    var onOpenLibrary: () -> Void
    var onOpenTabs: () -> Void = {}
    var onBurn: () -> Void = {}
    var onPrivateTab: () -> Void = {}
    var onPrivacyReport: () -> Void = {}
    var onReader: () -> Void = {}
    var onFind: () -> Void = {}
    var onDesktop: () -> Void = {}
    var onDownloads: () -> Void = {}
    var onHistory: () -> Void = {}
    var onSettings: () -> Void = {}
    var onShare: () -> Void = {}
    var onSelectTab: (BrowserTab) -> Void = { _ in }
    /// Height of the floating bar the home page must stay above.
    var bottomChromeInset: CGFloat = 0

    @AppStorage(SearchEngine.storageKey) private var searchEngine = SearchEngine.defaultEngine.rawValue
    @AppStorage(SearchEngine.customTemplateKey) private var customSearchTemplate = ""
    @AppStorage("themeID") private var themeID = ZallaThemeID.zallaRed.rawValue
    @AppStorage("useCustomAccent") private var useCustomAccent = false
    @AppStorage("customAccentHex") private var customAccentHex = "E33B4F"
    @AppStorage(HomeShortcuts.washIntensityKey) private var washIntensity = 0.35
    @AppStorage(HomeShortcuts.showLogoKey) private var showLogo = true
    @AppStorage(LogoStyle.storageKey) private var logoStyleRaw = LogoStyle.auto.rawValue
    @AppStorage(HomeWelcomeMode.storageKey) private var welcomeModeRaw = HomeWelcomeMode.quotes.rawValue
    @AppStorage(HomeWelcomeMode.userNameKey) private var userName = ""
    @AppStorage(HomeShortcuts.showSliderKey) private var showSlider = true
    @AppStorage(HomeShortcuts.showRecentHistoryKey) private var showRecentHistory = true
    @AppStorage(HomeWidgets.toolsEnabledKey) private var showTools = true
    @AppStorage(HomeClock.enabledKey) private var showClock = HomeClock.defaultEnabled
    @AppStorage(HomeBookmarksSettings.enabledKey) private var showBookmarks = HomeBookmarksSettings.defaultEnabled
    @AppStorage(HomeWeather.enabledKey) private var showWeather = false
    @AppStorage(FaviconSettings.storageKey) private var showSiteIcons = FaviconSettings.defaultEnabled
    @State private var showUnlock = false
    @AppStorage(HomeShortcuts.hideAddHintKey) private var hideAddHint = false
    @AppStorage(HomeShortcuts.storageKey) private var storedShortcuts = Data()
    @AppStorage(NewTabBackground.storageKey) private var backgroundRaw = NewTabBackground.standard.storageValue
    @AppStorage(NewTabPhotoStore.revisionKey) private var photoRevision = 0
    @ObservedObject private var unlock = ZallaUnlock.shared
    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var showBackgroundPicker = false
    @State private var homePage = 0
    @State private var shortcuts: [HomeShortcut] = HomeShortcuts.load()
    @State private var address = ""
    @State private var isEditing = false
    @State private var editingShortcut: HomeShortcut?
    @State private var showAddShortcut = false
    @State private var showLaterReminder = false
    @State private var showWidgetCustomize = false
    @State private var showNewTabEdit = false
    @State private var widgetTick = 0
    @State private var blockedTotal = PrivacyReport.lifetimeBlocked()
    @StateObject private var weatherModel = HomeWeatherModel()
    /// Plain state, not FocusState. The search field is a UIKit view, and FocusState drops when the text changes.
    @State private var searchFocused = false

    private var theme: ZallaTheme {
        ZallaTheme.resolved(themeID: themeID, useCustom: useCustomAccent, customHex: customAccentHex)
    }

    private var welcomeMode: HomeWelcomeMode {
        HomeWelcomeMode(rawValue: welcomeModeRaw) ?? .quotes
    }

    /// The background actually drawn: packs fall back to the standard look without Zalla Unlock.
    private var background: NewTabBackground {
        _ = photoRevision
        return NewTabBackground(storageValue: backgroundRaw)
            .effective(unlocked: unlock.isUnlocked, hasPhoto: NewTabPhotoStore.exists)
    }

    /// Text on a dark or light background keeps its contrast; the standard look follows the system.
    private var contentColorScheme: ColorScheme {
        guard let dark = background.prefersDarkContent else { return systemColorScheme }
        return dark ? .dark : .light
    }

    /// The color behind the logo and the saying, as best Zalla can tell, for the contrast rules.
    private var backdropColor: LogoRGB {
        switch background {
        case .standard:
            let accent = LogoRGB(hex: useCustomAccent ? customAccentHex : theme.id.primaryHex)
            return LogoContrast.standardBackground(
                darkMode: systemColorScheme == .dark, accent: accent, washIntensity: washIntensity
            )
        case .preset(let id):
            guard let preset = NewTabCatalog.preset(id: id) else { return LogoContrast.zallaRed }
            return LogoContrast.gradientColor(hexes: preset.colors, fraction: LogoContrast.contentFraction)
        case .photo:
            _ = photoRevision
            return NewTabPhotoStore.averageColor()
        }
    }

    /// Text and icons drawn straight over a wallpaper. Nil on the plain look, which keeps the system colors.
    private var wallpaperInk: Color? {
        guard let light = wallpaperUsesLightInk else { return nil }
        return light ? Color.white : Color(red: 0.07, green: 0.07, blue: 0.09)
    }

    private var wallpaperUsesLightInk: Bool? {
        if case .standard = background { return nil }
        return LogoContrast.isLightInkBetter(on: backdropColor)
    }

    private var logoImageName: String {
        LogoContrast.variant(style: LogoStyle(rawValue: logoStyleRaw) ?? .auto, background: backdropColor).assetName
    }

    var body: some View {
        Group {
            if isEditing {
                editModeBody
            } else {
                browseModeBody
            }
        }
        .environment(\.colorScheme, contentColorScheme)
        .background {
            NewTabBackgroundView(
                background: background,
                theme: theme,
                washIntensity: washIntensity,
                photo: background == .photo ? NewTabPhotoStore.image() : nil
            )
        }
        .overlay {
            if theme.id == .winterHolidays, case .standard = background {
                HolidayBackdrop()
            }
        }
        .onAppear {
            shortcuts = HomeShortcuts.load()
            showLaterReminder = UnlockReminder.shouldShow(
                surface: .later, record: UnlockReminder.load(), unlocked: unlock.isUnlocked
            )
            applyHomePreviewPage()
            if !tab.isPrivate {
                FaviconStore.shared.prefetchKnownSites(
                    shortcuts: shortcuts,
                    bookmarks: browser.bookmarks,
                    history: browser.history
                )
            }
            blockedTotal = PrivacyReport.lifetimeBlocked()
        }
        .onReceive(NotificationCenter.default.publisher(for: HomeWeatherSettings.didChange)) { _ in
            weatherModel.refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: .zallaPrivacyReportChanged)) { _ in
            blockedTotal = PrivacyReport.lifetimeBlocked()
        }
        // Settings can reset the list while this page is still showing underneath.
        .onChange(of: storedShortcuts) { _, _ in
            shortcuts = HomeShortcuts.load()
            if !tab.isPrivate {
                FaviconStore.shared.prefetchKnownSites(
                    shortcuts: shortcuts,
                    bookmarks: browser.bookmarks,
                    history: browser.history
                )
            }
        }
        .sheet(isPresented: $showBackgroundPicker) {
            NewTabBackgroundSheet()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showAddShortcut) {
            AddShortcutSheet(browser: browser, shortcuts: $shortcuts)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .confirmationDialog("Edit new tab", isPresented: $showNewTabEdit, titleVisibility: .visible) {
            Button("Background") { showBackgroundPicker = true }
            Button("Shortcuts") {
                withMotion(.bar, reduceMotion: reduceMotion) { isEditing = true }
            }
            Button("Home widgets") { showWidgetCustomize = true }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $showWidgetCustomize) {
            NavigationStack {
                HomeWidgetsCustomizeView(bookmarks: browser.bookmarks)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showWidgetCustomize = false }
                        }
                    }
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .onDisappear { widgetTick += 1 }
        }
        .sheet(isPresented: $showUnlock) {
            ZallaUnlockSheet()
        }
        .sheet(item: $editingShortcut) { shortcut in
            NavigationStack {
                ShortcutEditor(shortcut: shortcut) { updated in
                    if let index = shortcuts.firstIndex(where: { $0.id == updated.id }) {
                        shortcuts[index] = updated
                    } else {
                        shortcuts.append(updated)
                    }
                    persist()
                    editingShortcut = nil
                } onCancel: {
                    editingShortcut = nil
                }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var browseModeBody: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: HomeLayout.stackSpacing) {
                    header
                    if showLaterReminder {
                        UnlockReminderBanner(surface: .later, onDismiss: { showLaterReminder = false })
                    }
                    homeHero(canvas: geo.size)
                    searchField
                    if shortcuts.isEmpty {
                        emptyShortcutTile
                    } else {
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: HomeLayout.shortcutColumnMinimum), spacing: HomeLayout.stackSpacing)],
                            spacing: HomeLayout.shortcutRowSpacing
                        ) {
                            ForEach(shortcuts) { shortcut in
                                Button {
                                    if let url = shortcut.url { tab.load(url) }
                                } label: {
                                    VStack(spacing: 10) {
                                        shortcutIcon(shortcut)
                                        Text(shortcut.title)
                                            .font(.caption.weight(.semibold))
                                            .lineLimit(1)
                                            .foregroundStyle(wallpaperInk ?? Color.primary)
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.plain)
                            }
                            addMoreTile
                        }
                    }
                    Button("View library") { onOpenLibrary() }
                        .font(.subheadline.weight(.semibold))
                        .tint(wallpaperInk ?? theme.primary)
                        .accessibilityIdentifier("home.library")
                }
                .padding(HomeLayout.outerPadding)
                .padding(.bottom, HomeLayout.bottomGap)
                .contentShape(Rectangle())
                .simultaneousGesture(TapGesture().onEnded { searchFocused = false })
            }
            .scrollDismissesKeyboard(.interactively)
            // The clear inset alone still lets this first screen draw under the floating buttons.
            // A little padding shortens the scroll view so the shortcut stops above Tabs and Menu.
            // More than this, stacked on the toolbar inset, cut the search words off.
            .padding(.bottom, isLargestAccessibilityText ? 12 : 0)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Color.clear
                    .frame(height: bottomReserve)
                    .accessibilityHidden(true)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    /// Room under the home page so the shortcut, View library, and the search field stay above the toolbar.
    private var bottomReserve: CGFloat {
        HomeLayout.bottomReserve(chromeInset: bottomChromeInset, typeScale: typeScale)
    }

    private var typeScale: HomeLayout.TypeScale {
        switch dynamicTypeSize {
        case .accessibility5:
            return .accessibilityMax
        case .accessibility3, .accessibility4:
            return .accessibilityLarge
        case .accessibility1, .accessibility2:
            return .accessibility
        case .xxLarge, .xxxLarge:
            return .large
        default:
            return .regular
        }
    }

    /// The largest accessibility size. The placeholder and the engine chip need their own arrangement there.
    private var isLargestAccessibilityText: Bool {
        dynamicTypeSize == .accessibility5
    }

    // MARK: - Home slider

    private var sliderPages: [HomeWidgets.Page] {
        _ = widgetTick
        return HomeWidgets.pages(
            sliderEnabled: showSlider,
            showRecentHistory: showRecentHistory,
            isPrivate: tab.isPrivate,
            hasHistory: !browser.history.isEmpty,
            showTools: showTools,
            showClock: showClock,
            showBookmarks: showBookmarks,
            showWeather: showWeather || HomeWeather.isEnabled(),
            order: HomeWidgets.storedOrder(),
            hidden: HomeWidgets.hiddenPages()
        )
    }

    @ViewBuilder
    private func homeHero(canvas: CGSize) -> some View {
        let pages = sliderPages
        if pages.count <= 1 {
            welcomePage
        } else {
            VStack(spacing: HomeLayout.heroInnerSpacing) {
                TabView(selection: $homePage) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { index, page in
                        sliderPage(page, isActive: homePage == index)
                            .padding(.horizontal, 4)
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(height: heroHeight(canvas: canvas))
                .clipped()
                .accessibilityIdentifier("home.hero")
                HomePageDots(count: pages.count, selection: homePage, tint: theme.primary)
                    .padding(.top, 2)
                    .accessibilityIdentifier("home.hero.dots")
            }
            .onChange(of: pages.count) { _, newCount in
                if homePage >= newCount { homePage = 0 }
            }
        }
    }

    @ViewBuilder
    private func sliderPage(_ page: HomeWidgets.Page, isActive: Bool = true) -> some View {
        switch page {
        case .welcome:
            welcomePage
        case .clock:
            HomeClockWidget(tint: theme.primary, isActive: isActive)
        case .tabs:
            HomeTabsWidget(
                tabs: browser.tabs,
                tint: theme.primary,
                onOpenTabs: onOpenTabs,
                onNewTab: { browser.addTab() },
                onOpenTab: onSelectTab
            )
        case .recent:
            HomeRecentWidget(
                pages: visibleRecentPages,
                tint: theme.primary,
                onOpen: { url in tab.load(url) },
                onOpenLibrary: onOpenLibrary
            )
        case .bookmarks:
            HomeBookmarksWidget(
                pages: HomeBookmarksSettings.load().visible(from: browser.bookmarks),
                tint: theme.primary,
                onOpen: { url in tab.load(url) },
                onOpenLibrary: onOpenLibrary
            )
        case .tools:
            HomeToolsWidget(
                tint: theme.primary,
                hasPage: tab.hasPage,
                unlocked: unlock.isUnlocked,
                onTool: runTool,
                onLocked: { showUnlock = true }
            )
        case .weather:
            HomeWeatherWidget(tint: theme.primary, model: weatherModel, isActive: isActive)
        }
    }

    private var welcomePage: some View {
        VStack(spacing: HomeLayout.welcomeSpacing) {
            if showLogo {
                Image(logoImageName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 72, height: 72)
                    .accessibilityLabel("Zalla")
            }
            welcomeBlock
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var welcomeBlock: some View {
        switch welcomeMode {
        case .none:
            EmptyView()
        case .name:
            let trimmed = userName.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                Text("Welcome back")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(wallpaperInk ?? Color.primary)
            } else {
                Text("Welcome, \(trimmed)")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(wallpaperInk ?? Color.primary)
            }
        case .quotes:
            Text(tab.newTabSaying)
                .font(.title3.weight(.semibold))
                .foregroundStyle(wallpaperInk ?? Color.primary)
                .multilineTextAlignment(.center)
                .lineLimit(4)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 8)
        }
    }

    /// Fresh installs have no shortcuts: one empty, semi-transparent tile with a plus. The hint can be dismissed,
    /// which leaves just the small tile.
    private var emptyShortcutTile: some View {
        Button {
            showAddShortcut = true
        } label: {
            VStack(spacing: hideAddHint ? 0 : 8) {
                Image(systemName: "plus")
                    .font(hideAddHint ? .title3.weight(.semibold) : .title2.weight(.semibold))
                    .foregroundStyle(theme.primary)
                if !hideAddHint {
                    Text("Add a shortcut")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .minimumScaleFactor(0.7)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, hideAddHint ? 0 : 10)
            .padding(.vertical, hideAddHint ? 0 : 8)
            .frame(minWidth: hideAddHint ? 52 : 120, minHeight: hideAddHint ? 52 : 92)
            .background(
                Color(uiColor: .secondarySystemGroupedBackground).opacity(0.94),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(theme.primary.opacity(0.25), lineWidth: 1)
            }
            .overlay(alignment: .topTrailing) {
                if !hideAddHint {
                    Button {
                        withMotion(.bar, reduceMotion: reduceMotion) { hideAddHint = true }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 32, minHeight: 32)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Hide the add shortcut hint")
                }
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityLabel("Add a shortcut")
    }

    private var visibleRecentPages: [SavedPage] {
        let settings = HomeRecentSettings.load()
        let filtered = browser.history.filter { page in
            if let cleared = settings.clearedAt, page.visitedAt <= cleared { return false }
            return !HomeHostList.contains(settings.excludedHosts, url: page.url)
        }
        return HomeWidgets.recentPages(filtered, limit: settings.itemCount)
    }

    private func runTool(_ tool: HomeToolID) {
        switch tool {
        case .burn: onBurn()
        case .privateTab: onPrivateTab()
        case .privacyReport: onPrivacyReport()
        case .reader: onReader()
        case .find: onFind()
        case .desktop: onDesktop()
        case .listen:
            if unlock.isUnlocked {
                tab.listen(using: browser.speaker)
            } else {
                showUnlock = true
            }
        case .downloads: onDownloads()
        case .bookmarks, .history: 
            if tool == .history { onHistory() } else { onOpenLibrary() }
        case .settings, .howTo, .networkSpeed: onSettings()
        case .newTab: browser.addTab()
        case .share: onShare()
        case .tabGroups:
            if unlock.isUnlocked { onOpenTabs() } else { showUnlock = true }
        }
    }

    private func applyHomePreviewPage() {
        #if DEBUG
        guard let wanted = DebugLaunch.homePagePreview else { return }
        if let index = sliderPages.firstIndex(where: { $0.rawValue == wanted }) {
            homePage = index
        }
        #endif
    }

    /// The welcome card grows with the text size so the saying stays fully on screen, and shrinks
    /// on a short phone so View library stays above the floating bar.
    private func heroHeight(canvas: CGSize) -> CGFloat {
        HomeLayout.heroHeight(
            availableHeight: canvas.height,
            availableWidth: canvas.width,
            bottomReserve: bottomReserve,
            shortcutCount: shortcuts.count,
            showsSlider: sliderPages.count > 1,
            showsReminder: showLaterReminder,
            typeScale: typeScale
        )
    }

    @ViewBuilder
    private func shortcutIcon(_ shortcut: HomeShortcut) -> some View {
        if showSiteIcons, let host = shortcut.url?.host {
            FaviconView(host: host, size: 52, accent: theme.primary)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        } else {
            Image(systemName: shortcut.symbolName)
                .font(.title2)
                .foregroundStyle(theme.primary)
                .frame(width: 52, height: 52)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    /// A quiet plus at the end of the grid, so adding another shortcut never needs the menu.
    private var addMoreTile: some View {
        Button {
            showAddShortcut = true
        } label: {
            VStack(spacing: 10) {
                Image(systemName: "plus")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(theme.primary)
                    .frame(width: 52, height: 52)
                    .background(
                        Color(uiColor: .secondarySystemGroupedBackground).opacity(0.45),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(theme.primary.opacity(0.25), lineWidth: 1)
                    }
                Text("Add")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add a shortcut")
    }

    private var editModeBody: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Edit shortcuts")
                    .font(.headline)
                Spacer()
                Button("Done") {
                    withMotion(.bar, reduceMotion: reduceMotion) { isEditing = false }
                }
                .font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 8)

            List {
                ForEach(shortcuts) { shortcut in
                    HStack(spacing: 12) {
                        Image(systemName: shortcut.symbolName)
                            .foregroundStyle(theme.primary)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(shortcut.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Text(shortcut.url?.host ?? shortcut.urlString)
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Button {
                            editingShortcut = shortcut
                        } label: {
                            Image(systemName: "pencil.circle")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Edit \(shortcut.title)")
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { editingShortcut = shortcut }
                }
                .onMove(perform: moveShortcuts)
                .onDelete(perform: deleteShortcuts)

                Button {
                    showAddShortcut = true
                } label: {
                    Label("Add shortcut", systemImage: "plus")
                }
            }
            .listStyle(.insetGrouped)
            .environment(\.editMode, .constant(.active))

            Text("Drag the handles to rearrange. Swipe or tap Delete to remove.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding()
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            blockedCountPill
            if tab.isPrivate {
                Label("Private", systemImage: "eye.slash")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
            }
            Spacer(minLength: 8)
            editMenu
        }
        .padding(.top, HomeLayout.headerTopPadding)
    }

    /// Lifetime ads and trackers blocked. Sits on the same row as the pencil so the home layout stays tight.
    private var blockedCountPill: some View {
        Button(action: onPrivacyReport) {
            HStack(spacing: 6) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(theme.primary)
                Text(HomeBlockedCount.label(blockedTotal))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(wallpaperInk ?? Color.primary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: Capsule())
            .background(Capsule().fill(pencilBacking))
            .overlay(Capsule().strokeBorder(pencilRing, lineWidth: 0.75))
            .environment(\.colorScheme, pencilUsesLightInk ? .dark : .light)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(HomeBlockedCount.accessibilityLabel(blockedTotal))
        .accessibilityHint("Opens the privacy report")
        .accessibilityIdentifier("home.blockedCount")
    }

    /// The one control in the corner. It sits on a material circle with a soft shadow so it reads on
    /// light, dark, and photo wallpapers alike. A tap opens Background, Shortcuts, and Home widgets.
    private var editMenu: some View {
        Button {
            showNewTabEdit = true
        } label: {
            Image(systemName: "pencil")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.primary)
                .frame(width: 40, height: 40)
                .background(.regularMaterial, in: Circle())
                .background(Circle().fill(pencilBacking))
                .overlay(Circle().strokeBorder(pencilRing, lineWidth: 0.75))
                .shadow(color: .black.opacity(0.28), radius: 6, y: 2)
                .environment(\.colorScheme, pencilUsesLightInk ? .dark : .light)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Edit new tab")
        .accessibilityIdentifier("home.edit")
        .accessibilityHint("Change the background, shortcuts, or home widgets")
    }

    /// The pencil keeps a white glyph on a dark disc, and flips to a dark glyph on a light disc over bright wallpapers.
    private var pencilUsesLightInk: Bool {
        wallpaperUsesLightInk ?? true
    }
    private var pencilBacking: Color {
        pencilUsesLightInk ? Color.black.opacity(0.28) : Color.white.opacity(0.45)
    }
    private var pencilRing: Color {
        pencilUsesLightInk ? Color.white.opacity(0.35) : Color.black.opacity(0.2)
    }

    private var searchIcon: some View {
        Image(systemName: tab.isPrivate ? "eye.slash" : "magnifyingglass")
            .foregroundStyle(.primary)
            .accessibilityHidden(true)
    }

    private var searchPrompt: some View {
        ZStack(alignment: .leading) {
            // Keep this view in the tree. Removing it on the first letter rebuilt the field and dropped the keyboard.
            Text("Search or enter a website")
                .foregroundStyle(.primary)
                // Three lines at the largest size made a tall oval whose chip sat on Tabs and Menu.
                .lineLimit(isLargestAccessibilityText ? 2 : 3)
                .minimumScaleFactor(isLargestAccessibilityText ? 0.65 : 0.5)
                .opacity(address.isEmpty ? 1 : 0)
                .allowsHitTesting(false)
            AddressSelectAllField(
                placeholder: "",
                text: $address,
                wantsFocus: searchFocused,
                onFocusChange: { next in
                    guard searchFocused != next else { return }
                    searchFocused = next
                },
                onSubmit: { submitAddress() },
                accessibilityLabel: "Search or enter a website",
                accessibilityIdentifier: "home.search"
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var searchRow: some View {
        HStack(spacing: 8) {
            searchIcon
            searchPrompt
            SearchEngineChip(theme: theme)
        }
    }

    /// Normal sizes keep the engine chip on the same row as the placeholder.
    /// At accessibility XXXL the chip moves to the leading edge, above the words, so it does not cover Tabs or Menu.
    @ViewBuilder
    private var searchControls: some View {
        if isLargestAccessibilityText {
            VStack(alignment: .leading, spacing: 10) {
                SearchEngineChip(theme: theme)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                HStack(alignment: .center, spacing: 8) {
                    searchIcon
                    searchPrompt
                }
            }
        } else {
            ViewThatFits(in: .horizontal) {
                searchRow
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        searchIcon
                        searchPrompt
                    }
                    SearchEngineChip(theme: theme)
                }
            }
        }
    }

    /// A tall capsule at the largest text size bulges into the toolbar. A rounded rectangle stays clear of it.
    @ViewBuilder
    private var searchFieldFill: some View {
        if isLargestAccessibilityText {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color(uiColor: .tertiarySystemBackground))
        } else {
            Capsule(style: .continuous)
                .fill(Color(uiColor: .tertiarySystemBackground))
        }
    }

    @ViewBuilder
    private var searchFieldStroke: some View {
        if isLargestAccessibilityText {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.16), lineWidth: 1)
        } else {
            Capsule(style: .continuous)
                .strokeBorder(Color.primary.opacity(0.16), lineWidth: 1)
        }
    }

    private var searchField: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Above the field, so the list stays visible while the keyboard is up.
            if searchFocused {
                SearchSuggestionBox(query: address, engine: currentEngine) { pick in
                    address = pick
                    submitAddress()
                }
            }
            searchControls
            .font(.body)
            .padding(.horizontal, 16)
            .padding(.vertical, isLargestAccessibilityText ? 14 : 12)
            .frame(minHeight: 52)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                searchFieldFill
            }
            .overlay {
                searchFieldStroke
            }
            .contentShape(Capsule())
            .onTapGesture { searchFocused = true }
            .onSubmit(submitAddress)
        }
        .padding(.horizontal, 8)
    }

    private func moveShortcuts(from source: IndexSet, to destination: Int) {
        shortcuts.move(fromOffsets: source, toOffset: destination)
        persist()
    }

    private func deleteShortcuts(at offsets: IndexSet) {
        shortcuts.remove(atOffsets: offsets)
        persist()
    }

    private var currentEngine: SearchEngine {
        SearchEngine(rawValue: searchEngine) ?? SearchEngine.defaultEngine
    }

    private func submitAddress() {
        let shortcuts = SearchShortcuts.active(unlocked: ZallaUnlockCache.load())
        if let url = AddressResolver.resolve(address, engine: currentEngine, customTemplate: customSearchTemplate, shortcuts: shortcuts) {
            tab.load(url)
            searchFocused = false
        }
    }

    private func persist() {
        HomeShortcuts.save(shortcuts)
        FaviconStore.shared.prefetchKnownSites(
            shortcuts: shortcuts,
            bookmarks: browser.bookmarks,
            history: browser.history
        )
    }
}

/// Compact lifetime total for the Home and New Tab header.
enum HomeBlockedCount {
    static func label(_ count: Int) -> String {
        "\(count.formatted()) blocked"
    }

    static func accessibilityLabel(_ count: Int) -> String {
        if count == 1 { return "1 ad or tracker blocked" }
        return "\(count.formatted()) ads and trackers blocked"
    }
}

private struct ShortcutEditor: View {
    @State var shortcut: HomeShortcut
    let onSave: (HomeShortcut) -> Void
    let onCancel: () -> Void

    private var symbols: [String] {
        var list = HomeShortcuts.curatedSymbols
        for extra in ["apple.logo", "chevron.left.forwardslash.chevron.right"] where !list.contains(extra) {
            list.append(extra)
        }
        return list
    }

    var body: some View {
        Form {
            Section("Shortcut") {
                TextField("Title", text: $shortcut.title)
                TextField("URL", text: $shortcut.urlString)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
            }
            Section("Icon") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 10)], spacing: 10) {
                    ForEach(symbols, id: \.self) { name in
                        Button {
                            shortcut.symbolName = name
                        } label: {
                            Image(systemName: name)
                                .frame(width: 40, height: 40)
                                .background(
                                    shortcut.symbolName == name
                                        ? Color.accentColor.opacity(0.18)
                                        : Color(uiColor: .tertiarySystemFill),
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(HomeShortcuts.symbolLabel(name))
                    }
                }
            }
        }
        .navigationTitle(shortcut.title.isEmpty ? "Add shortcut" : "Edit shortcut")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", action: onCancel)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    let title = shortcut.title.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !title.isEmpty, let urlString = HomeShortcuts.normalizedURLString(shortcut.urlString) else { return }
                    shortcut.title = title
                    shortcut.urlString = urlString
                    onSave(shortcut)
                }
                .disabled(
                    shortcut.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        || HomeShortcuts.normalizedURLString(shortcut.urlString) == nil
                )
            }
        }
    }
}
