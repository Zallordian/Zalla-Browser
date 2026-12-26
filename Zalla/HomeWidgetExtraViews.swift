import SwiftUI

/// Tools on the new tab. Burn It All still asks first and never quits the app.
struct HomeToolsWidget: View {
    let tint: Color
    let hasPage: Bool
    let unlocked: Bool
    var tools: [HomeToolID] = HomeToolsSettings.load()
    let onTool: (HomeToolID) -> Void
    var onLocked: () -> Void = {}

    var body: some View {
        HomeWidgetCard(tint: tint) {
            VStack(alignment: .leading, spacing: 10) {
                Label("Tools", systemImage: "wrench.and.screwdriver")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                if tools.isEmpty {
                    Text("Add tools from Home widgets.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                ForEach(tools) { tool in
                    toolButton(tool)
                }
                if tools.contains(where: \.needsPage), !hasPage {
                    Text("Some tools need a page open.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tools")
        .accessibilityIdentifier("home.widget.tools")
    }

    private func toolButton(_ tool: HomeToolID) -> some View {
        let locked = tool.needsUnlock && !unlocked
        let enabled = locked || !tool.needsPage || hasPage
        return Button {
            if locked {
                onLocked()
            } else {
                onTool(tool)
            }
        } label: {
            HStack {
                Label(tool.title, systemImage: tool.symbol)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if locked {
                    Image(systemName: "lock.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6)
        }
        .buttonStyle(.bordered)
        .tint(tint)
        .disabled(!enabled)
        .accessibilityLabel(locked ? "\(tool.title), locked" : tool.title)
    }
}

/// Opt-in WeatherKit card. Shows Apple's attribution when weather loads.
struct HomeWeatherWidget: View {
    let tint: Color
    @ObservedObject var model: HomeWeatherModel
    var isActive: Bool = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var temperatureSize: CGFloat = 56

    var body: some View {
        let settings = HomeWeatherSettings.load()
        let clock = HomeClock.load()
        let place = HomeWeatherPlace.displayName(settings: settings, resolved: model.snapshot?.place ?? HomeWeatherPlace.loadResolved())
        let snap = model.snapshot
        let style = HomeWeatherStyles.style(
            condition: snap?.conditionKey ?? "clear",
            isDaylight: snap?.isDaylight ?? defaultDaylight
        )
        let motionOn = isActive && scenePhase == .active && !reduceMotion
        TimelineView(.periodic(from: .now, by: settings.showClock && isActive ? HomeClockFormat.tickInterval(showSeconds: clock.showSeconds, style: clock.style) : 60)) { context in
            weatherCard(
                settings: settings,
                clock: clock,
                place: place,
                snap: snap,
                style: style,
                now: context.date,
                motionOn: motionOn
            )
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Weather")
        .accessibilityIdentifier("home.widget.weather")
        .onAppear { model.refresh() }
        .onChange(of: isActive) { _, active in
            if active { model.refresh() }
        }
    }

    private var defaultDaylight: Bool {
        let hour = Calendar.current.component(.hour, from: Date())
        return hour >= 7 && hour < 19
    }

    private func weatherCard(
        settings: HomeWeatherSettings.Snapshot,
        clock: HomeClock.Settings,
        place: String,
        snap: HomeWeatherSnapshot?,
        style: HomeWeatherStyle,
        now: Date,
        motionOn: Bool
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: [Color(style.look.gradientStart), Color(style.look.gradientEnd)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            if settings.showEffects, model.status == .ready, let snap {
                HomeWeatherEffectCanvas(
                    layers: HomeWeatherEffects.layers(condition: snap.conditionKey, isDaylight: snap.isDaylight),
                    tint: .white,
                    isActive: motionOn,
                    reduceMotion: reduceMotion
                )
            }
            HomeWeatherIllustrationView(
                kind: style.illustration,
                reduceMotion: reduceMotion,
                isActive: motionOn
            )
            .frame(width: 150, height: 150)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .offset(x: 28, y: 8)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    if model.status == .ready, let snap {
                        readyHeader(snap: snap, settings: settings, clock: clock, place: place, style: style, now: now)
                        extras(snap: snap, settings: settings)
                    } else {
                        fallbackHeader(place: place, settings: settings, clock: clock, now: now)
                    }
                    Spacer(minLength: 8)
                    attribution
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
            shape.strokeBorder(tint.opacity(0.08), lineWidth: 1)
        }
        .shadow(color: Color(style.look.glow).opacity(0.38), radius: 16, y: 8)
    }

    private func readyHeader(
        snap: HomeWeatherSnapshot,
        settings: HomeWeatherSettings.Snapshot,
        clock: HomeClock.Settings,
        place: String,
        style: HomeWeatherStyle,
        now: Date
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(style.title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            HStack(alignment: .center, spacing: 12) {
                temperatureBlock(snap.temperature)
                Rectangle()
                    .fill(Color.white.opacity(0.45))
                    .frame(width: 1, height: dynamicTypeSize.isAccessibilitySize ? 52 : 44)
                VStack(alignment: .leading, spacing: 4) {
                    if settings.showClock {
                        Text(HomeClockFormat.digital(date: now, hour24: clock.hour24, seconds: clock.showSeconds))
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    Text(HomeWeatherStyles.cardDate(now))
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.95))
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                    HStack(spacing: 4) {
                        Image(systemName: "mappin")
                            .font(.caption.weight(.semibold))
                        Text(snap.place.isEmpty ? place : snap.place)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .foregroundStyle(.white.opacity(0.92))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("home.widget.weather.place")
                    .accessibilityLabel(snap.place.isEmpty ? place : snap.place)
                }
                Spacer(minLength: 72)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(weatherLabel(snap, settings: settings, title: style.title, now: now, clock: clock, showClock: settings.showClock))
    }

    private func fallbackHeader(
        place: String,
        settings: HomeWeatherSettings.Snapshot,
        clock: HomeClock.Settings,
        now: Date
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Weather")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white.opacity(0.92))
                .accessibilityAddTraits(.isHeader)
            if settings.showClock {
                Text(HomeClockFormat.digital(date: now, hour24: clock.hour24, seconds: clock.showSeconds))
                    .font(.system(size: min(temperatureSize, 44), weight: .thin, design: .rounded))
                    .foregroundStyle(.white)
            }
            Text(HomeWeatherStyles.cardDate(now))
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.95))
            HStack(spacing: 4) {
                Image(systemName: "mappin")
                    .font(.caption.weight(.semibold))
                Text(place)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(.white.opacity(0.92))
            .accessibilityIdentifier("home.widget.weather.place")
            Text(model.message)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)
            if model.status == .needsPermission {
                Button("Allow Location") { model.requestPermission() }
                    .buttonStyle(.bordered)
                    .tint(.white)
            }
        }
        .padding(.trailing, 72)
    }

    private func temperatureBlock(_ temperature: String) -> some View {
        HStack(alignment: .top, spacing: 2) {
            Text(temperature)
                .font(.system(size: temperatureSize, weight: .thin, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Circle()
                .strokeBorder(Color.white, lineWidth: 1.6)
                .frame(width: 9, height: 9)
                .padding(.top, 10)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func extras(snap: HomeWeatherSnapshot, settings: HomeWeatherSettings.Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if settings.showFeelsLike, let feels = snap.feelsLike {
                Text("Feels like \(feels)")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.9))
            }
            if settings.showHighLow, let high = snap.high, let low = snap.low {
                Text("H \(high)  L \(low)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.92))
            }
            if settings.showHourly, !snap.hours.isEmpty {
                hourlyStrip(snap.hours)
            }
        }
        .padding(.trailing, 8)
    }

    private func weatherLabel(
        _ snap: HomeWeatherSnapshot,
        settings: HomeWeatherSettings.Snapshot,
        title: String,
        now: Date,
        clock: HomeClock.Settings,
        showClock: Bool
    ) -> String {
        var parts = [snap.temperature, title, HomeWeatherStyles.cardDate(now), snap.place]
        if showClock {
            parts.insert(HomeClockFormat.digital(date: now, hour24: clock.hour24, seconds: clock.showSeconds), at: 0)
        }
        if settings.showFeelsLike, let feels = snap.feelsLike {
            parts.append("Feels like \(feels)")
        }
        if settings.showHighLow, let high = snap.high, let low = snap.low {
            parts.append("High \(high), low \(low)")
        }
        return parts.joined(separator: ", ")
    }

    private func hourlyStrip(_ hours: [HomeWeatherHour]) -> some View {
        HStack(spacing: 8) {
            ForEach(hours.prefix(5)) { hour in
                VStack(spacing: 2) {
                    Text(hour.label)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.82))
                    Image(systemName: hour.symbolName)
                        .font(.caption)
                        .foregroundStyle(.white)
                    Text(hour.temperature)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Hourly forecast")
    }

    @ViewBuilder
    private var attribution: some View {
        HStack(alignment: .center, spacing: 8) {
            if let url = model.attributionMarkURL {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    Text("Apple Weather")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.88))
                }
                .frame(height: 14)
                .accessibilityLabel("Apple Weather")
            } else {
                Text("Apple Weather")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.88))
            }
            if let legal = model.attributionLegalURL {
                Link("Legal", destination: legal)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white)
            }
            Spacer(minLength: 0)
        }
    }
}

/// Pick which new tab widgets show, drag to reorder them, and tap one to edit it.
struct HomeWidgetsCustomizeView: View {
    var bookmarks: [SavedPage] = []
    @AppStorage(HomeShortcuts.showSliderKey) private var showSlider = true
    @AppStorage(HomeShortcuts.showRecentHistoryKey) private var showRecentHistory = true
    @AppStorage(HomeWidgets.toolsEnabledKey) private var showTools = true
    @AppStorage(HomeClock.enabledKey) private var showClock = HomeClock.defaultEnabled
    @AppStorage(HomeBookmarksSettings.enabledKey) private var showBookmarks = HomeBookmarksSettings.defaultEnabled
    @AppStorage(HomeWeather.enabledKey) private var showWeather = false
    @State private var order: [HomeWidgets.Page] = HomeWidgets.storedOrder()
    @State private var hidden: Set<HomeWidgets.Page> = HomeWidgets.hiddenPages()
    @State private var editing: HomeWidgets.Page?

    var body: some View {
        Form {
            Section {
                Toggle("Home slider", isOn: $showSlider)
            } footer: {
                Text("Turn the slider off to keep only the welcome page.")
            }
            Section {
                ForEach(order) { page in
                    widgetRow(page)
                }
                .onMove(perform: move)
            } header: {
                Text("Widgets")
            } footer: {
                Text("Tap a widget to edit it. Use Edit to reorder. Clock is on unless you hide it. Weather stays off until you turn it on. It uses Apple Weather and approximate location, and nothing is sent to Zalla.")
            }
        }
        .navigationTitle("Home widgets")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
        .accessibilityIdentifier("home.widgets.customize")
        .navigationDestination(item: $editing) { page in
            editor(for: page)
        }
        .onChange(of: showRecentHistory) { _, _ in }
        .onAppear {
            order = HomeWidgets.storedOrder()
            hidden = HomeWidgets.hiddenPages()
            showTools = HomeWidgets.toolsEnabled()
            showClock = HomeClock.isEnabled()
            showBookmarks = HomeBookmarksSettings.isEnabled()
            showWeather = HomeWeather.isEnabled()
        }
    }

    private func widgetRow(_ page: HomeWidgets.Page) -> some View {
        HStack(spacing: 12) {
            Button {
                editing = page
            } label: {
                HStack(spacing: 8) {
                    Text(page.title)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .allowsTightening(true)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Edit \(page.title)")
            .accessibilityIdentifier("home.widgets.edit.\(page.rawValue)")
            Toggle(page.title, isOn: visibleBinding(page))
                .labelsHidden()
                .disabled(!showSlider || page == .welcome)
                .accessibilityLabel(page.title)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func editor(for page: HomeWidgets.Page) -> some View {
        switch page {
        case .welcome: HomeWelcomeEditorView()
        case .clock: HomeClockEditorView()
        case .tabs: HomeTabsEditorView()
        case .recent: HomeRecentEditorView()
        case .bookmarks: HomeBookmarksEditorView(bookmarks: bookmarks)
        case .tools: HomeToolsEditorView()
        case .weather: HomeWeatherEditorView()
        }
    }

    private func visibleBinding(_ page: HomeWidgets.Page) -> Binding<Bool> {
        Binding(
            get: {
                switch page {
                case .welcome: return true
                case .tabs: return !hidden.contains(.tabs)
                case .recent: return showRecentHistory && !hidden.contains(.recent)
                case .tools: return showTools && !hidden.contains(.tools)
                case .clock: return showClock && !hidden.contains(.clock)
                case .bookmarks: return showBookmarks && !hidden.contains(.bookmarks)
                case .weather: return showWeather
                }
            },
            set: { on in
                switch page {
                case .welcome:
                    break
                case .tabs:
                    setHidden(.tabs, hidden: !on)
                case .recent:
                    showRecentHistory = on
                    setHidden(.recent, hidden: !on)
                case .tools:
                    showTools = on
                    setHidden(.tools, hidden: !on)
                case .clock:
                    showClock = on
                    HomeClock.setEnabled(on)
                    setHidden(.clock, hidden: !on)
                case .bookmarks:
                    showBookmarks = on
                    HomeBookmarksSettings.setEnabled(on)
                    setHidden(.bookmarks, hidden: !on)
                case .weather:
                    showWeather = on
                    HomeWeather.setEnabled(on)
                    setHidden(.weather, hidden: !on)
                }
            }
        )
    }

    private func setHidden(_ page: HomeWidgets.Page, hidden hide: Bool) {
        if hide { hidden.insert(page) } else { hidden.remove(page) }
        HomeWidgets.saveHidden(hidden)
    }

    private func move(from source: IndexSet, to destination: Int) {
        order.move(fromOffsets: source, toOffset: destination)
        HomeWidgets.saveOrder(order)
    }
}
