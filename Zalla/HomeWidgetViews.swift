import SwiftUI

/// Page indicator for the new tab home slider, tinted with the current accent.
struct HomePageDots: View {
    let count: Int
    let selection: Int
    let tint: Color

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(index == selection ? tint : Color.secondary.opacity(0.35))
                    .frame(width: index == selection ? 18 : 6, height: 6)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: selection)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Home page \(selection + 1) of \(count)")
    }
}

/// Shared card chrome for home widgets. System materials, soft accent edge.
/// Content that is taller than the card scrolls inside it, so the header and the page dots stay clear.
struct HomeWidgetCard<Content: View>: View {
    let tint: Color
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            content
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            Color(uiColor: .secondarySystemGroupedBackground).opacity(0.85),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(tint.opacity(0.14), lineWidth: 1)
        }
    }
}

/// Local-only widget: open tabs, with optional list or grid.
struct HomeTabsWidget: View {
    let tabs: [BrowserTab]
    let tint: Color
    let onOpenTabs: () -> Void
    let onNewTab: () -> Void
    let onOpenTab: (BrowserTab) -> Void

    private var settings: HomeTabsSettings { HomeTabsSettings.load() }

    private var visibleTabs: [BrowserTab] {
        tabs.filter { tab in
            if tab.isPrivate { return false }
            return !HomeHostList.contains(settings.excludedHosts, url: tab.url)
        }
        .prefix(settings.itemCount)
        .map { $0 }
    }

    var body: some View {
        let totalCount = tabs.count
        let privateCount = tabs.filter(\.isPrivate).count
        HomeWidgetCard(tint: tint) {
            VStack(alignment: .leading, spacing: 12) {
                Label("Your tabs", systemImage: "square.on.square")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(totalCount)")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .contentTransition(.numericText())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(totalCount == 1 ? "tab open" : "tabs open")
                            .font(.subheadline.weight(.semibold))
                        if let privateLabel = HomeWidgets.privateTabLabel(privateCount) {
                            Text(privateLabel)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(HomeWidgets.tabCountLabel(totalCount))
                if settings.layout == .grid {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 8)], spacing: 8) {
                        ForEach(visibleTabs) { tab in
                            tabChip(tab)
                        }
                    }
                } else {
                    ForEach(visibleTabs) { tab in
                        tabRow(tab)
                    }
                }
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                    Button(action: onOpenTabs) {
                        Text("Show all tabs")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.bordered)
                    .tint(tint)
                    Button(action: onNewTab) {
                        Image(systemName: "plus")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 20)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.bordered)
                    .tint(tint)
                    .accessibilityLabel("New tab")
                }
            }
        }
        .accessibilityIdentifier("home.widget.tabs")
    }

    private func tabRow(_ tab: BrowserTab) -> some View {
        Button {
            onOpenTab(tab)
        } label: {
            HStack(spacing: 8) {
                if settings.showFavicons {
                    FaviconView(host: tab.url?.host, size: 18, isPrivate: tab.isPrivate)
                }
                Text(tab.title.isEmpty ? "New tab" : tab.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(.plain)
    }

    private func tabChip(_ tab: BrowserTab) -> some View {
        Button {
            onOpenTab(tab)
        } label: {
            VStack(spacing: 4) {
                if settings.showFavicons {
                    FaviconView(host: tab.url?.host, size: 22, isPrivate: tab.isPrivate)
                }
                Text(tab.title.isEmpty ? "New tab" : tab.title)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

/// Local-only widget: the last few pages from on-device history.
struct HomeRecentWidget: View {
    let pages: [SavedPage]
    let tint: Color
    let onOpen: (URL) -> Void
    let onOpenLibrary: () -> Void

    private var settings: HomeRecentSettings { HomeRecentSettings.load() }

    var body: some View {
        HomeWidgetCard(tint: tint) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Recently visited", systemImage: "clock.arrow.circlepath")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(tint)
                    Spacer()
                    Button("History", action: onOpenLibrary)
                        .font(.caption.weight(.semibold))
                }
                if settings.layout == .grid {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 8)], spacing: 8) {
                        ForEach(pages) { page in
                            recentChip(page)
                        }
                    }
                } else {
                    ForEach(pages) { page in
                        recentRow(page)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .accessibilityIdentifier("home.widget.recent")
    }

    private func recentRow(_ page: SavedPage) -> some View {
        Button {
            onOpen(page.url)
        } label: {
            HStack(spacing: 10) {
                if settings.showFavicons {
                    FaviconView(host: page.url.host, size: 18)
                } else {
                    Image(systemName: "globe")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 18)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(HomeWidgets.displayTitle(for: page))
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if let host = AddressDisplay.friendlyHost(from: page.url) {
                        Text(host)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func recentChip(_ page: SavedPage) -> some View {
        Button {
            onOpen(page.url)
        } label: {
            VStack(spacing: 4) {
                if settings.showFavicons {
                    FaviconView(host: page.url.host, size: 22)
                }
                Text(HomeWidgets.displayTitle(for: page))
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

/// Local-only bookmarks on the new tab.
struct HomeBookmarksWidget: View {
    let pages: [SavedPage]
    let tint: Color
    let onOpen: (URL) -> Void
    let onOpenLibrary: () -> Void

    private var settings: HomeBookmarksSettings { HomeBookmarksSettings.load() }

    var body: some View {
        HomeWidgetCard(tint: tint) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Bookmarks", systemImage: "book")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(tint)
                    Spacer()
                    Button("Library", action: onOpenLibrary)
                        .font(.caption.weight(.semibold))
                }
                if pages.isEmpty {
                    Text("No bookmarks yet.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else if settings.layout == .grid {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 8)], spacing: 8) {
                        ForEach(pages) { page in
                            bookmarkChip(page)
                        }
                    }
                } else {
                    ForEach(pages) { page in
                        bookmarkRow(page)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .accessibilityIdentifier("home.widget.bookmarks")
    }

    private func bookmarkRow(_ page: SavedPage) -> some View {
        Button {
            onOpen(page.url)
        } label: {
            HStack(spacing: 10) {
                FaviconView(host: page.url.host, size: settings.iconSize.points)
                Text(HomeWidgets.displayTitle(for: page))
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(.plain)
    }

    private func bookmarkChip(_ page: SavedPage) -> some View {
        Button {
            onOpen(page.url)
        } label: {
            VStack(spacing: 4) {
                FaviconView(host: page.url.host, size: settings.iconSize.points)
                Text(HomeWidgets.displayTitle(for: page))
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}
