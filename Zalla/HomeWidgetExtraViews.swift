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

    var body: some View {
        let settings = HomeWeatherSettings.load()
        let clock = HomeClock.load()
        let place = HomeWeatherPlace.displayName(settings: settings, resolved: model.snapshot?.place ?? HomeWeatherPlace.loadResolved())
        HomeWidgetCard(tint: tint) {
            ZStack(alignment: .topLeading) {
                if settings.showEffects, model.status == .ready, let snap = model.snapshot {
                    HomeWeatherEffectCanvas(
                        layers: HomeWeatherEffects.layers(condition: snap.conditionKey, isDaylight: snap.isDaylight),
                        tint: tint,
                        isActive: isActive && scenePhase == .active,
                        reduceMotion: reduceMotion
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 8) {
                    if settings.showClock {
                        weatherClock(clock)
                    }
                    Label("Weather", systemImage: "cloud.sun")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(tint)
                        .accessibilityAddTraits(.isHeader)
                    Text(place)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .accessibilityIdentifier("home.widget.weather.place")
                    if model.status == .ready, let snap = model.snapshot {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Image(systemName: snap.symbolName)
                                .font(.largeTitle)
                                .foregroundStyle(tint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(snap.temperature)
                                    .font(.system(size: 34, weight: .bold, design: .rounded))
                                Text(snap.condition)
                                    .font(.subheadline)
                                Text(snap.place.isEmpty ? place : snap.place)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                if settings.showFeelsLike, let feels = snap.feelsLike {
                                    Text("Feels like \(feels)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                if settings.showHighLow, let high = snap.high, let low = snap.low {
                                    Text("H \(high)  L \(low)")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(weatherLabel(snap, settings: settings))
                        if settings.showHourly, !snap.hours.isEmpty {
                            hourlyStrip(snap.hours)
                        }
                    } else {
                        Text(model.message)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if model.status == .needsPermission {
                            Button("Allow Location") { model.requestPermission() }
                                .buttonStyle(.bordered)
                                .tint(tint)
                        }
                    }
                    Spacer(minLength: 0)
                    attribution
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Weather")
        .accessibilityIdentifier("home.widget.weather")
        .onAppear { model.refresh() }
        .onChange(of: isActive) { _, active in
            if active { model.refresh() }
        }
    }

    private func weatherClock(_ clock: HomeClock.Settings) -> some View {
        TimelineView(.periodic(from: .now, by: isActive ? HomeClockFormat.tickInterval(showSeconds: clock.showSeconds, style: clock.style) : 60)) { context in
            HStack(alignment: .firstTextBaseline) {
                if clock.style == .analog {
                    HomeAnalogClockFace(date: context.date, tint: tint, showSeconds: clock.showSeconds)
                        .frame(width: 36, height: 36)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(HomeClockFormat.digital(date: context.date, hour24: clock.hour24, seconds: clock.showSeconds))
                        .font(.headline.monospacedDigit())
                    if clock.showDate {
                        Text(HomeClockFormat.dateLine(date: context.date, format: clock.dateFormat))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func weatherLabel(_ snap: HomeWeatherSnapshot, settings: HomeWeatherSettings.Snapshot) -> String {
        var parts = [snap.temperature, snap.condition, snap.place]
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
                        .foregroundStyle(.secondary)
                    Image(systemName: hour.symbolName)
                        .font(.caption)
                        .foregroundStyle(tint)
                    Text(hour.temperature)
                        .font(.caption2.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Hourly forecast")
    }

    @ViewBuilder
    private var attribution: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let url = model.attributionMarkURL {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    Text("Apple Weather")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(height: 14)
                .accessibilityLabel("Apple Weather")
            } else {
                Text("Apple Weather")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            if let legal = model.attributionLegalURL {
                Link("Legal", destination: legal)
                    .font(.caption2)
            }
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
