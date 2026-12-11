import Foundation

/// One open tab, reduced to the fields search cares about.
struct TabSearchItem: Equatable {
    var title: String
    var url: String
    var isPrivate: Bool
}

/// Filters the tab switcher. A private search never returns a normal tab, and the other way around.
enum TabSearch {
    static func filter(_ items: [TabSearchItem], query: String, isPrivate: Bool) -> [TabSearchItem] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return items.filter { item in
            guard item.isPrivate == isPrivate else { return false }
            guard !needle.isEmpty else { return true }
            if item.title.lowercased().contains(needle) { return true }
            return item.url.lowercased().contains(needle)
        }
    }
}
