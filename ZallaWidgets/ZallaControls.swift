import AppIntents
import SwiftUI
import WidgetKit

/// Control Center and Lock Screen controls. iOS 18 and later. Burn It All only opens the confirmation.
@available(iOS 18.0, *)
struct OpenPrivateTabControlIntent: AppIntent {
    static var title: LocalizedStringResource = "New Private Tab"
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult & OpensIntent {
        .result(opensIntent: OpenURLIntent(URL(string: "zalla://private-tab")!))
    }
}

@available(iOS 18.0, *)
struct BurnItAllControlIntent: AppIntent {
    static var title: LocalizedStringResource = "Burn It All"
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult & OpensIntent {
        .result(opensIntent: OpenURLIntent(URL(string: "zalla://burn")!))
    }
}

@available(iOS 18.0, *)
struct NewPrivateTabControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.zalla.browser.control.privateTab") {
            ControlWidgetButton(action: OpenPrivateTabControlIntent()) {
                Label("New Private Tab", systemImage: "eye.slash")
            }
        }
        .displayName("New Private Tab")
        .description("Opens a private tab in Zalla.")
    }
}

@available(iOS 18.0, *)
struct BurnItAllControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.zalla.browser.control.burn") {
            ControlWidgetButton(action: BurnItAllControlIntent()) {
                Label("Burn It All", systemImage: "flame")
            }
        }
        .displayName("Burn It All")
        .description("Opens Zalla and asks before burning.")
    }
}
