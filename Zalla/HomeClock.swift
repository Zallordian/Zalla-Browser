import Foundation
import SwiftUI

/// Clock widget choices. Stored only on this iPhone.
enum HomeClock {
    static let enabledKey = "homeClockEnabled"
    static let defaultEnabled = true
    static let styleKey = "homeClockStyle"
    static let hour24Key = "homeClockHour24"
    static let secondsKey = "homeClockShowSeconds"
    static let dateKey = "homeClockShowDate"
    static let worldKey = "homeClockWorldOn"
    static let worldCityKey = "homeClockWorldCity"
    static let worldZoneKey = "homeClockWorldZone"
    static let dateFormatKey = "homeClockDateFormat"

    enum DateFormat: String, CaseIterable, Identifiable {
        case weekdayMonthDay
        case monthDay
        case numeric

        var id: String { rawValue }

        var title: String {
            switch self {
            case .weekdayMonthDay: return "Weekday, month, day"
            case .monthDay: return "Month and day"
            case .numeric: return "Numbers"
            }
        }

        var template: String {
            switch self {
            case .weekdayMonthDay: return "EEEEMMMd"
            case .monthDay: return "MMMMd"
            case .numeric: return "MdYYYY"
            }
        }
    }

    enum Style: String, CaseIterable, Identifiable {
        case digital
        case analog

        var id: String { rawValue }

        var title: String {
            switch self {
            case .digital: return "Digital"
            case .analog: return "Analog"
            }
        }
    }

    struct Settings: Equatable {
        var style: Style
        var hour24: Bool
        var showSeconds: Bool
        var showDate: Bool
        var worldOn: Bool
        var worldCity: String
        var worldZoneID: String
        var dateFormat: DateFormat

        static let defaults = Settings(
            style: .digital,
            hour24: false,
            showSeconds: false,
            showDate: true,
            worldOn: false,
            worldCity: "",
            worldZoneID: "",
            dateFormat: .weekdayMonthDay
        )

        var worldTimeZone: TimeZone? {
            let id = worldZoneID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard worldOn, !id.isEmpty else { return nil }
            return TimeZone(identifier: id)
        }
    }

    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: enabledKey) as? Bool ?? defaultEnabled
    }

    static func setEnabled(_ on: Bool, in defaults: UserDefaults = .standard) {
        defaults.set(on, forKey: enabledKey)
    }

    static func load(from defaults: UserDefaults = .standard) -> Settings {
        var settings = Settings.defaults
        if let raw = defaults.string(forKey: styleKey), let style = Style(rawValue: raw) {
            settings.style = style
        }
        if defaults.object(forKey: hour24Key) != nil {
            settings.hour24 = defaults.bool(forKey: hour24Key)
        }
        if defaults.object(forKey: secondsKey) != nil {
            settings.showSeconds = defaults.bool(forKey: secondsKey)
        }
        if defaults.object(forKey: dateKey) != nil {
            settings.showDate = defaults.bool(forKey: dateKey)
        }
        if defaults.object(forKey: worldKey) != nil {
            settings.worldOn = defaults.bool(forKey: worldKey)
        }
        settings.worldCity = (defaults.string(forKey: worldCityKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        settings.worldZoneID = (defaults.string(forKey: worldZoneKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let raw = defaults.string(forKey: dateFormatKey), let format = DateFormat(rawValue: raw) {
            settings.dateFormat = format
        }
        return settings
    }

    static func save(_ settings: Settings, in defaults: UserDefaults = .standard) {
        defaults.set(settings.style.rawValue, forKey: styleKey)
        defaults.set(settings.hour24, forKey: hour24Key)
        defaults.set(settings.showSeconds, forKey: secondsKey)
        defaults.set(settings.showDate, forKey: dateKey)
        defaults.set(settings.worldOn, forKey: worldKey)
        defaults.set(settings.worldCity.trimmingCharacters(in: .whitespacesAndNewlines), forKey: worldCityKey)
        defaults.set(settings.worldZoneID.trimmingCharacters(in: .whitespacesAndNewlines), forKey: worldZoneKey)
        defaults.set(settings.dateFormat.rawValue, forKey: dateFormatKey)
    }

    static func resetToDefaults(in defaults: UserDefaults = .standard) {
        for key in [enabledKey, styleKey, hour24Key, secondsKey, dateKey, worldKey, worldCityKey, worldZoneKey, dateFormatKey] {
            defaults.removeObject(forKey: key)
        }
    }
}

/// Pure clock text and hand angles so tests do not need a screen.
enum HomeClockFormat {
    static func digital(
        date: Date,
        hour24: Bool,
        seconds: Bool,
        timeZone: TimeZone = .current,
        locale: Locale = .current
    ) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        if hour24 {
            formatter.dateFormat = seconds ? "HH:mm:ss" : "HH:mm"
        } else {
            formatter.dateFormat = seconds ? "h:mm:ss a" : "h:mm a"
        }
        return formatter.string(from: date)
    }

    static func dateLine(
        date: Date,
        timeZone: TimeZone = .current,
        locale: Locale = .current,
        format: HomeClock.DateFormat = .weekdayMonthDay
    ) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate(format.template)
        return formatter.string(from: date)
    }

    static func hourAngle(date: Date, timeZone: TimeZone = .current) -> Double {
        let parts = components(date, timeZone: timeZone)
        let hour = Double(parts.hour % 12)
        let minute = Double(parts.minute)
        let second = Double(parts.second)
        return (hour + minute / 60 + second / 3600) * 30
    }

    static func minuteAngle(date: Date, timeZone: TimeZone = .current) -> Double {
        let parts = components(date, timeZone: timeZone)
        return (Double(parts.minute) + Double(parts.second) / 60) * 6
    }

    static func secondAngle(date: Date, timeZone: TimeZone = .current) -> Double {
        Double(components(date, timeZone: timeZone).second) * 6
    }

    /// How often the clock should tick. Seconds need one beat a second. Otherwise a slower beat is enough.
    static func tickInterval(showSeconds: Bool, style: HomeClock.Style) -> TimeInterval {
        if showSeconds { return 1 }
        return style == .analog ? 15 : 30
    }

    private static func components(_ date: Date, timeZone: TimeZone) -> (hour: Int, minute: Int, second: Int) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
        return (parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0)
    }
}

/// Live clock on the new tab. TimelineView keeps it current without a busy timer.
struct HomeClockWidget: View {
    let tint: Color
    var isActive: Bool = true
    @State private var settings = HomeClock.load()
    @State private var showCustomize = false

    var body: some View {
        HomeWidgetCard(tint: tint) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Clock", systemImage: "clock")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button {
                        showCustomize = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Customize clock")
                }
                TimelineView(.periodic(from: .now, by: isActive ? HomeClockFormat.tickInterval(showSeconds: settings.showSeconds, style: settings.style) : 60)) { context in
                    clockBody(now: context.date)
                }
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Clock")
        .accessibilityIdentifier("home.widget.clock")
        .onAppear { settings = HomeClock.load() }
        .sheet(isPresented: $showCustomize) {
            NavigationStack {
                HomeClockCustomizeView(settings: $settings)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showCustomize = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .onDisappear { settings = HomeClock.load() }
        }
    }

    @ViewBuilder
    private func clockBody(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if settings.style == .analog {
                HStack(spacing: 16) {
                    HomeAnalogClockFace(
                        date: now,
                        tint: .white,
                        showSeconds: settings.showSeconds
                    )
                    .frame(width: 108, height: 108)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(HomeClockFormat.digital(date: now, hour24: settings.hour24, seconds: settings.showSeconds))
                            .font(.system(size: 28, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                        if settings.showDate {
                            Text(HomeClockFormat.dateLine(date: now, format: settings.dateFormat))
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.78))
                        }
                    }
                    Spacer(minLength: 0)
                }
            } else {
                Text(HomeClockFormat.digital(date: now, hour24: settings.hour24, seconds: settings.showSeconds))
                    .font(.system(size: 42, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                if settings.showDate {
                    Text(HomeClockFormat.dateLine(date: now, format: settings.dateFormat))
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.78))
                }
            }
            if let zone = settings.worldTimeZone {
                let city = settings.worldCity.isEmpty ? zone.identifier : settings.worldCity
                HStack(alignment: .firstTextBaseline) {
                    Text(city)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                    Spacer()
                    Text(HomeClockFormat.digital(date: now, hour24: settings.hour24, seconds: false, timeZone: zone))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                }
                .padding(.top, 2)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(city), \(HomeClockFormat.digital(date: now, hour24: settings.hour24, seconds: false, timeZone: zone))")
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityTime(now))
    }

    private func accessibilityTime(_ now: Date) -> String {
        var parts = [HomeClockFormat.digital(date: now, hour24: settings.hour24, seconds: settings.showSeconds)]
        if settings.showDate {
            parts.append(HomeClockFormat.dateLine(date: now, format: settings.dateFormat))
        }
        return parts.joined(separator: ", ")
    }
}

/// Analog face drawn with simple hands. Accent color follows the current theme.
struct HomeAnalogClockFace: View {
    let date: Date
    let tint: Color
    let showSeconds: Bool

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = side / 2 - 2
            let face = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            context.fill(face, with: .color(tint.opacity(0.08)))
            context.stroke(face, with: .color(tint.opacity(0.35)), lineWidth: 1.5)

            for tick in 0..<12 {
                let angle = Double(tick) * .pi / 6 - .pi / 2
                let outer = point(center: center, radius: radius - 4, angle: angle)
                let inner = point(center: center, radius: radius - (tick % 3 == 0 ? 12 : 8), angle: angle)
                var path = Path()
                path.move(to: inner)
                path.addLine(to: outer)
                context.stroke(path, with: .color(tint.opacity(tick % 3 == 0 ? 0.7 : 0.35)), lineWidth: tick % 3 == 0 ? 2 : 1)
            }

            drawHand(context: context, center: center, length: radius * 0.5, width: 3.2, angle: HomeClockFormat.hourAngle(date: date), color: tint)
            drawHand(context: context, center: center, length: radius * 0.72, width: 2.2, angle: HomeClockFormat.minuteAngle(date: date), color: tint.opacity(0.9))
            if showSeconds {
                drawHand(context: context, center: center, length: radius * 0.78, width: 1.1, angle: HomeClockFormat.secondAngle(date: date), color: tint.opacity(0.7))
            }
            let cap = Path(ellipseIn: CGRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6))
            context.fill(cap, with: .color(tint))
        }
        .accessibilityHidden(true)
    }

    private func point(center: CGPoint, radius: CGFloat, angle: Double) -> CGPoint {
        CGPoint(x: center.x + CGFloat(cos(angle)) * radius, y: center.y + CGFloat(sin(angle)) * radius)
    }

    private func drawHand(context: GraphicsContext, center: CGPoint, length: CGFloat, width: CGFloat, angle: Double, color: Color) {
        let radians = angle * .pi / 180 - .pi / 2
        var path = Path()
        path.move(to: center)
        path.addLine(to: point(center: center, radius: length, angle: radians))
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }
}

/// Clock style, seconds, date, and an optional second city.
struct HomeClockCustomizeView: View {
    @Binding var settings: HomeClock.Settings
    @State private var cityQuery = ""
    @State private var hits: [HomePlaceHit] = []
    @State private var searching = false
    @State private var searchMessage: String?

    var body: some View {
        Form {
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
                    if !settings.worldCity.isEmpty {
                        LabeledContent("City", value: settings.worldCity)
                    }
                    TextField("Search for a city", text: $cityQuery)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .onSubmit { Task { await search() } }
                    Button("Search") { Task { await search() } }
                        .disabled(searching || cityQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if searching { ProgressView() }
                    if let searchMessage {
                        Text(searchMessage).font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(hits) { hit in
                        Button {
                            settings.worldCity = hit.name
                            settings.worldZoneID = hit.timeZoneID ?? TimeZone.current.identifier
                            hits = []
                            cityQuery = hit.name
                            searchMessage = nil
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
                Text("World clock")
            } footer: {
                Text("City search uses Apple Maps on this iPhone. Nothing is sent to Zalla.")
            }
        }
        .navigationTitle("Clock")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings) { _, newValue in
            HomeClock.save(newValue)
        }
        .onAppear {
            cityQuery = settings.worldCity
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
