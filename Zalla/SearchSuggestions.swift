import SwiftUI
import UIKit

/// Search suggestions while the address field is being typed. The words are sent to the
/// selected engine. Zalla does not store them.
enum SearchSuggestions {
    static let storageKey = "searchSuggestions"
    static let defaultEnabled = true

    static func isEnabled(_ stored: Bool?) -> Bool { stored ?? defaultEnabled }

    /// Address the engine publishes for suggestions, or nil when that engine has no public one.
    static func endpoint(engine: SearchEngine, query: String) -> URL? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2,
              let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
        let raw: String?
        switch engine {
        case .google:
            raw = "https://suggestqueries.google.com/complete/search?client=firefox&q=\(encoded)"
        case .bing:
            raw = "https://www.bing.com/osjson.aspx?query=\(encoded)"
        case .duckDuckGo:
            raw = "https://duckduckgo.com/ac/?q=\(encoded)"
        case .brave:
            raw = "https://search.brave.com/api/suggest?q=\(encoded)"
        case .ecosia:
            raw = "https://ac.ecosia.org/autocomplete?q=\(encoded)&type=list"
        case .startpage, .kagi, .custom:
            raw = nil
        }
        guard let raw else { return nil }
        return URL(string: raw)
    }

    /// Reads the shapes these engines actually return. Empty or junk input yields no suggestions.
    static func parse(_ data: Data) -> [String] {
        guard let json = try? JSONSerialization.jsonObject(with: data) else { return [] }
        let raw: [String]
        if let list = json as? [String] {
            raw = list
        } else if let pair = json as? [Any], pair.count >= 2, let list = pair[1] as? [String] {
            raw = list
        } else if let objects = json as? [[String: Any]] {
            raw = objects.compactMap { $0["phrase"] as? String }
        } else if let dictionary = json as? [String: Any], let list = dictionary["suggestions"] as? [String] {
            raw = list
        } else {
            raw = []
        }
        var seen = Set<String>()
        var result: [String] = []
        for item in raw {
            let cleaned = item.trimmingCharacters(in: .whitespacesAndNewlines)
            guard cleaned.count >= 2, seen.insert(cleaned.lowercased()).inserted else { continue }
            result.append(cleaned)
            if result.count == 6 { break }
        }
        return result
    }

    static func fetch(engine: SearchEngine, query: String) async -> [String] {
        guard isEnabled(UserDefaults.standard.object(forKey: storageKey) as? Bool),
              let url = endpoint(engine: engine, query: query) else { return [] }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue(
            "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1",
            forHTTPHeaderField: "User-Agent"
        )
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return [] }
        return parse(data)
    }
}

/// The short list under a search field.
struct SearchSuggestionBox: View {
    let query: String
    let engine: SearchEngine
    let onPick: (String) -> Void
    @AppStorage(SearchSuggestions.storageKey) private var enabled = SearchSuggestions.defaultEnabled
    @State private var items: [String] = []
    @State private var copied = false

    var body: some View {
        let answer = InstantAnswer.parse(query)
        Group {
            if answer != nil || (enabled && !items.isEmpty) {
                VStack(alignment: .leading, spacing: 0) {
                    if let answer {
                        Button {
                            UIPasteboard.general.string = answer.text
                            copied = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(copied ? "Copied" : answer.text)
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(copied ? "On the clipboard" : "Tap to copy")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 8)
                                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(copied ? "Copied" : "Answer, \(answer.text). Tap to copy")
                        if enabled && !items.isEmpty { Divider() }
                    }
                    if enabled {
                        ForEach(items, id: \.self) { item in
                            Button {
                                onPick(item)
                            } label: {
                                Text(item)
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 10)
                            }
                            .buttonStyle(.plain)
                            if item != items.last {
                                Divider()
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .task(id: query) {
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard enabled, trimmed.count >= 2 else {
                items = []
                return
            }
            try? await Task.sleep(nanoseconds: 180_000_000)
            if Task.isCancelled { return }
            let next = await SearchSuggestions.fetch(engine: engine, query: trimmed)
            if !Task.isCancelled { items = next }
        }
    }
}
