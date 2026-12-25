import SwiftUI

/// Bundled marks for the search box. Official artwork is not in the repo, so each engine uses a
/// small accurate recreation. Custom search uses a globe template.
enum SearchEngineLogo {
    static func assetName(for engine: SearchEngine) -> String {
        switch engine {
        case .brave: return "EngineBrave"
        case .google: return "EngineGoogle"
        case .bing: return "EngineBing"
        case .duckDuckGo: return "EngineDuckDuckGo"
        case .startpage: return "EngineStartpage"
        case .ecosia: return "EngineEcosia"
        case .kagi: return "EngineKagi"
        case .custom: return "EngineCustom"
        }
    }

    /// Color marks keep their brand colors. The custom globe is a template so it follows the text color.
    static func usesTemplate(for engine: SearchEngine) -> Bool {
        engine == .custom
    }

    /// Recreated marks, named so the PR and tests can list them.
    static let recreatedEngines: [SearchEngine] = [
        .brave, .google, .bing, .duckDuckGo, .startpage, .ecosia, .kagi
    ]
}

/// Logo on the right of the new tab search box. VoiceOver still hears the engine name.
struct SearchEngineLogoView: View {
    let engine: SearchEngine
    var size: CGFloat = 22

    var body: some View {
        Image(SearchEngineLogo.assetName(for: engine))
            .renderingMode(SearchEngineLogo.usesTemplate(for: engine) ? .template : .original)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
