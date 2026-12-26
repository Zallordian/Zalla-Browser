import SwiftUI

/// Tools on the new tab. Burn It All still asks first and never quits the app.
struct HomeToolsWidget: View {
    let tint: Color
    let hasPage: Bool
    let onBurn: () -> Void
    let onPrivateTab: () -> Void
    let onPrivacyReport: () -> Void
    let onReader: () -> Void
    let onFind: () -> Void
    let onDesktop: () -> Void

    var body: some View {
        HomeWidgetCard(tint: tint) {
            VStack(alignment: .leading, spacing: 10) {
                Label("Tools", systemImage: "wrench.and.screwdriver")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                    .accessibilityAddTraits(.isHeader)
                toolButton("Burn It All", symbol: "flame", enabled: true, action: onBurn)
                toolButton("New Private Tab", symbol: "eye.slash", enabled: true, action: onPrivateTab)
                toolButton("Privacy Report", symbol: "checklist", enabled: true, action: onPrivacyReport)
                HStack(spacing: 8) {
                    compactTool("Reader", symbol: "doc.plaintext", enabled: hasPage, action: onReader)
                    compactTool("Find", symbol: "text.magnifyingglass", enabled: hasPage, action: onFind)
                    compactTool("Desktop", symbol: "desktopcomputer", enabled: hasPage, action: onDesktop)
                }
                if !hasPage {
                    Text("Reader, Find, and Desktop Site need a page open.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tools")
        .accessibilityIdentifier("home.widget.tools")
    }

    private func toolButton(_ title: String, symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 6)
        }
        .buttonStyle(.bordered)
        .tint(tint)
        .disabled(!enabled)
    }

    private func compactTool(_ title: String, symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.bordered)
        .tint(tint)
        .disabled(!enabled)
        .accessibilityLabel(title == "Find" ? "Find on Page" : title == "Desktop" ? "Request Desktop Site" : "Reader")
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
        HomeWidgetCard(tint: tint) {
            ZStack(alignment: .topLeading) {
                if model.status == .ready, let snap = model.snapshot {
                    HomeWeatherEffectCanvas(
                        layers: HomeWeatherEffects.layers(condition: snap.conditionKey, isDaylight: snap.isDaylight),
                        tint: tint,
                        isActive: isActive && scenePhase == .active,
                        reduceMotion: reduceMotion
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 8) {
                    Label("Weather", systemImage: "cloud.sun")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(tint)
                        .accessibilityAddTraits(.isHeader)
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
                                Text(snap.place)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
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

/// Pick which new tab widgets show, and drag to reorder them.
struct HomeWidgetsCustomizeView: View {
    @AppStorage(HomeShortcuts.showSliderKey) private var showSlider = true
    @AppStorage(HomeShortcuts.showRecentHistoryKey) private var showRecentHistory = true
    @AppStorage(HomeWidgets.toolsEnabledKey) private var showTools = true
    @AppStorage(HomeClock.enabledKey) private var showClock = HomeClock.defaultEnabled
    @AppStorage(HomeWeather.enabledKey) private var showWeather = false
    @State private var order: [HomeWidgets.Page] = HomeWidgets.storedOrder()
    @State private var hidden: Set<HomeWidgets.Page> = HomeWidgets.hiddenPages()

    var body: some View {
        Form {
            Section {
                Toggle("Home slider", isOn: $showSlider)
            } footer: {
                Text("Turn the slider off to keep only the welcome page.")
            }
            Section {
                ForEach(order) { page in
                    Toggle(isOn: visibleBinding(page)) {
                        Text(page.title)
                    }
                    .disabled(!showSlider || page == .welcome)
                }
                .onMove(perform: move)
            } header: {
                Text("Widgets")
            } footer: {
                Text("Drag to reorder. Clock is on unless you hide it. Weather stays off until you turn it on. It uses Apple Weather and approximate location, and nothing is sent to Zalla.")
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Home widgets")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: showRecentHistory) { _, _ in }
        .onAppear {
            order = HomeWidgets.storedOrder()
            hidden = HomeWidgets.hiddenPages()
            showTools = HomeWidgets.toolsEnabled()
            showClock = HomeClock.isEnabled()
            showWeather = HomeWeather.isEnabled()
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
