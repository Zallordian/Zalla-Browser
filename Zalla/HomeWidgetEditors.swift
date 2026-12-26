import SwiftUI

/// Shared editor chrome: live preview on top, controls below.
struct HomeWidgetEditorChrome<Preview: View, Controls: View>: View {
    let title: String
    @ViewBuilder var preview: Preview
    @ViewBuilder var controls: Controls

    var body: some View {
        Form {
            Section {
                preview
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 168)
                    .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
                    .listRowBackground(Color.clear)
            } header: {
                Text("Preview")
            }
            controls
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("home.widget.editor.\(title.lowercased())")
    }
}

struct HomeClockEditorView: View {
    @State private var settings = HomeClock.load()

    var body: some View {
        HomeWidgetEditorChrome(title: "Clock") {
            HomeClockWidget(tint: .accentColor, isActive: true)
                .frame(height: 180)
        } controls: {
            Section {
                Picker("Style", selection: $settings.style) {
                    ForEach(HomeClock.Style.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                Toggle("24 hour time", isOn: $settings.hour24)
                Toggle("Show seconds", isOn: $settings.showSeconds)
                Toggle("Show the date", isOn: $settings.showDate)
                if settings.showDate {
                    Picker("Date format", selection: $settings.dateFormat) {
                        ForEach(HomeClock.DateFormat.allCases) { format in
                            Text(format.title).tag(format)
                        }
                    }
                }
            } header: {
                Text("Clock")
            }
            Section {
                Toggle("Second time zone", isOn: $settings.worldOn)
                if settings.worldOn {
                    NavigationLink("Pick a city") {
                        HomeClockCustomizeView(settings: $settings)
                    }
                    if !settings.worldCity.isEmpty {
                        LabeledContent("City", value: settings.worldCity)
                    }
                }
            } header: {
                Text("World clock")
            }
        }
        .onChange(of: settings) { _, newValue in
            HomeClock.save(newValue)
        }
        .onAppear { settings = HomeClock.load() }
    }
}

struct HomeWeatherEditorView: View {
    @State private var settings = HomeWeatherSettings.load()
    @State private var clock = HomeClock.load()
    @State private var cityQuery = ""
    @State private var hits: [HomePlaceHit] = []
    @State private var searching = false
    @State private var searchMessage: String?
    @StateObject private var previewModel = HomeWeatherModel()

    var body: some View {
        HomeWidgetEditorChrome(title: "Weather") {
            HomeWeatherWidget(tint: .accentColor, model: previewModel, isActive: true)
                .frame(height: 280)
        } controls: {
            Section {
                Picker("Location", selection: $settings.locationMode) {
                    ForEach(HomeWeatherSettings.LocationMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                if settings.locationMode == .city {
                    if !settings.city.isEmpty {
                        LabeledContent("City", value: settings.city)
                    }
                    TextField("Search for a city", text: $cityQuery)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                    Button("Search") { Task { await search() } }
                        .disabled(searching || cityQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if searching { ProgressView() }
                    if let searchMessage {
                        Text(searchMessage).font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(hits) { hit in
                        Button {
                            settings.city = hit.name
                            settings.latitude = hit.latitude
                            settings.longitude = hit.longitude
                            settings.locationMode = .city
                            cityQuery = hit.name
                            hits = []
                            HomeWeatherSettings.save(settings)
                            previewModel.refresh()
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(hit.name).foregroundStyle(.primary)
                                if !hit.subtitle.isEmpty {
                                    Text(hit.subtitle).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            } header: {
                Text("Location")
            }
            Section {
                Picker("Units", selection: $settings.units) {
                    ForEach(HomeWeatherSettings.Units.allCases) { units in
                        Text(units.title).tag(units)
                    }
                }
                Toggle("Hourly forecast", isOn: $settings.showHourly)
                Toggle("High and low", isOn: $settings.showHighLow)
                Toggle("Feels like", isOn: $settings.showFeelsLike)
                Toggle("Animated effects", isOn: $settings.showEffects)
            } header: {
                Text("Details")
            }
            Section {
                Toggle("Clock and date", isOn: $settings.showClock)
                if settings.showClock {
                    Picker("Clock style", selection: $clock.style) {
                        ForEach(HomeClock.Style.allCases) { style in
                            Text(style.title).tag(style)
                        }
                    }
                    Toggle("24 hour time", isOn: $clock.hour24)
                    Toggle("Show seconds", isOn: $clock.showSeconds)
                    Toggle("Show the date", isOn: $clock.showDate)
                }
            } header: {
                Text("Clock")
            } footer: {
                Text("The clock uses the same style as the Clock widget. Weather stays on this iPhone.")
            }
        }
        .onAppear {
            settings = HomeWeatherSettings.load()
            clock = HomeClock.load()
            cityQuery = settings.city
            previewModel.refresh()
        }
        .onChange(of: settings) { _, newValue in
            HomeWeatherSettings.save(newValue)
            previewModel.refresh()
        }
        .onChange(of: clock) { _, newValue in
            HomeClock.save(newValue)
        }
    }

    private func search() async {
        let query = cityQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        searching = true
        defer { searching = false }
        hits = await HomePlaceSearch.cities(matching: query)
        searchMessage = hits.isEmpty ? "No cities found. Try another name." : nil
    }
}

struct HomeToolsEditorView: View {
    @State private var tools = HomeToolsSettings.load()
    @ObservedObject private var unlock = ZallaUnlock.shared

    var body: some View {
        HomeWidgetEditorChrome(title: "Tools") {
            HomeToolsWidget(
                tint: .accentColor,
                hasPage: true,
                unlocked: unlock.isUnlocked,
                tools: tools,
                onTool: { _ in }
            )
            .frame(height: 200)
        } controls: {
            Section {
                ForEach(tools) { tool in
                    HStack {
                        Label(tool.title, systemImage: tool.symbol)
                        if tool.needsUnlock && !unlock.isUnlocked {
                            Image(systemName: "lock.fill").foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Remove", role: .destructive) {
                            _ = HomeToolsSettings.remove(tool, from: &tools)
                            HomeToolsSettings.save(tools)
                        }
                        .font(.caption)
                    }
                }
                .onMove { source, destination in
                    ZallaHaptics.play(.selection)
                    HomeToolsSettings.move(&tools, from: source, to: destination)
                    HomeToolsSettings.save(tools)
                }
            } header: {
                Text("On this widget")
            } footer: {
                Text("Drag to reorder. Burn It All stays free and still asks first.")
            }
            Section {
                ForEach(HomeToolsSettings.available(excluding: tools)) { tool in
                    Button {
                        _ = HomeToolsSettings.add(tool, to: &tools)
                        HomeToolsSettings.save(tools)
                    } label: {
                        HStack {
                            Label(tool.title, systemImage: tool.symbol)
                            Spacer()
                            if tool.needsUnlock && !unlock.isUnlocked {
                                Image(systemName: "lock.fill").foregroundStyle(.secondary)
                            }
                            Image(systemName: "plus.circle")
                        }
                    }
                }
            } header: {
                Text("Add a tool")
            }
        }
        .environment(\.editMode, .constant(.active))
        .onAppear { tools = HomeToolsSettings.load() }
    }
}

struct HomeTabsEditorView: View {
    @State private var settings = HomeTabsSettings.load()
    @State private var hostDraft = ""

    var body: some View {
        HomeWidgetEditorChrome(title: "Your tabs") {
            VStack(alignment: .leading, spacing: 8) {
                Text("Your tabs")
                    .font(.headline)
                Text("\(settings.itemCount) shown, \(settings.layout.title.lowercased())")
                    .foregroundStyle(.secondary)
                Text(settings.showFavicons ? "Favicons on" : "Favicons off")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        } controls: {
            Section {
                Stepper("Show \(settings.itemCount)", value: $settings.itemCount, in: 1...8)
                Picker("Layout", selection: $settings.layout) {
                    ForEach(HomeWidgetLayout.allCases) { layout in
                        Text(layout.title).tag(layout)
                    }
                }
                Toggle("Show favicons", isOn: $settings.showFavicons)
            }
            Section {
                Text("Private tabs stay out of this list.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                TextField("Hide a site, like example.com", text: $hostDraft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Hide site") {
                    let host = hostDraft.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    guard !host.isEmpty else { return }
                    settings.excludedHosts.append(host)
                    hostDraft = ""
                }
                ForEach(settings.excludedHosts, id: \.self) { host in
                    HStack {
                        Text(host)
                        Spacer()
                        Button("Show") {
                            settings.excludedHosts.removeAll { $0 == host }
                        }
                    }
                }
            } header: {
                Text("Hidden sites")
            }
        }
        .onChange(of: settings) { _, newValue in
            HomeTabsSettings.save(newValue)
        }
    }
}

struct HomeRecentEditorView: View {
    @State private var settings = HomeRecentSettings.load()
    @State private var hostDraft = ""

    var body: some View {
        HomeWidgetEditorChrome(title: "Recently visited") {
            VStack(alignment: .leading, spacing: 8) {
                Text("Recently visited")
                    .font(.headline)
                Text("\(settings.itemCount) shown, \(settings.layout.title.lowercased())")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        } controls: {
            Section {
                Stepper("Show \(settings.itemCount)", value: $settings.itemCount, in: 1...8)
                Picker("Layout", selection: $settings.layout) {
                    ForEach(HomeWidgetLayout.allCases) { layout in
                        Text(layout.title).tag(layout)
                    }
                }
                Toggle("Show favicons", isOn: $settings.showFavicons)
                Button("Clear the recents list", role: .destructive) {
                    settings.clearedAt = Date()
                }
            } footer: {
                Text("Clear hides these pages on the widget. History in the library stays until you clear it there.")
            }
            Section {
                Text("Private tabs never appear here.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                TextField("Hide a site, like example.com", text: $hostDraft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Hide site") {
                    let host = hostDraft.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    guard !host.isEmpty else { return }
                    settings.excludedHosts.append(host)
                    hostDraft = ""
                }
                ForEach(settings.excludedHosts, id: \.self) { host in
                    HStack {
                        Text(host)
                        Spacer()
                        Button("Show") {
                            settings.excludedHosts.removeAll { $0 == host }
                        }
                    }
                }
            } header: {
                Text("Hidden sites")
            }
        }
        .onChange(of: settings) { _, newValue in
            HomeRecentSettings.save(newValue)
        }
    }
}

struct HomeBookmarksEditorView: View {
    let bookmarks: [SavedPage]
    @State private var settings = HomeBookmarksSettings.load()

    var body: some View {
        HomeWidgetEditorChrome(title: "Bookmarks") {
            HomeBookmarksWidget(
                pages: settings.visible(from: bookmarks),
                tint: .accentColor,
                onOpen: { _ in },
                onOpenLibrary: {}
            )
            .frame(height: 180)
        } controls: {
            Section {
                Picker("Layout", selection: $settings.layout) {
                    ForEach(HomeWidgetLayout.allCases) { layout in
                        Text(layout.title).tag(layout)
                    }
                }
                Picker("Icon size", selection: $settings.iconSize) {
                    ForEach(HomeIconSize.allCases) { size in
                        Text(size.title).tag(size)
                    }
                }
                Stepper("Show \(settings.itemCount)", value: $settings.itemCount, in: 1...12)
            }
            Section {
                ForEach(settings.pinnedURLs, id: \.self) { raw in
                    Text(pinTitle(raw))
                }
                .onMove { source, destination in
                    ZallaHaptics.play(.selection)
                    movePins(from: source, to: destination)
                }
                .onDelete { offsets in
                    settings.pinnedURLs.remove(atOffsets: offsets)
                }
            } header: {
                Text("Pinned order")
            }
            Section {
                ForEach(bookmarks) { page in
                    let pinned = settings.pinnedURLs.contains(page.url.absoluteString)
                    Button {
                        togglePin(page)
                    } label: {
                        HStack {
                            Text(HomeWidgets.displayTitle(for: page))
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: pinned ? "pin.fill" : "pin")
                                .foregroundStyle(pinned ? Color.accentColor : .secondary)
                        }
                    }
                }
            } header: {
                Text("Pin favorites")
            } footer: {
                Text("Pinned bookmarks stay at the top, in this order.")
            }
        }
        .environment(\.editMode, .constant(.active))
        .onChange(of: settings) { _, newValue in
            HomeBookmarksSettings.save(newValue)
        }
    }

    private func togglePin(_ page: SavedPage) {
        let key = page.url.absoluteString
        if let index = settings.pinnedURLs.firstIndex(of: key) {
            settings.pinnedURLs.remove(at: index)
        } else {
            settings.pinnedURLs.append(key)
        }
    }

    private func movePins(from source: IndexSet, to destination: Int) {
        settings.pinnedURLs.move(fromOffsets: source, toOffset: destination)
    }

    private func pinTitle(_ raw: String) -> String {
        if let page = bookmarks.first(where: { $0.url.absoluteString == raw }) {
            return HomeWidgets.displayTitle(for: page)
        }
        return raw
    }
}

struct HomeWelcomeEditorView: View {
    var body: some View {
        HomeWidgetEditorChrome(title: "Welcome") {
            Text("Welcome stays on the first page.")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        } controls: {
            Section {
                Text("Change the welcome words, logo, and background from the new tab page settings.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
