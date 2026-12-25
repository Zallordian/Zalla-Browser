import XCTest
@testable import Zalla

final class ToolbarStyleTests: XCTestCase {
    func testDefaultRawValues() {
        XCTAssertEqual(ToolbarStyle.classic.rawValue, "Classic")
        XCTAssertEqual(ToolbarStyle.compact.rawValue, "Compact")
        XCTAssertEqual(ToolbarStyle.quickAction.rawValue, "Quick Action")
        XCTAssertEqual(ToolbarStyle.storageKey, "toolbarStyle")
    }

    func testToolbarStyleCasesKeepClassicFirst() {
        XCTAssertEqual(ToolbarStyle.allCases, [.classic, .compact, .quickAction])
        XCTAssertEqual(ToolbarStyle(rawValue: "Quick Action"), .quickAction)
        for style in ToolbarStyle.allCases {
            XCTAssertFalse(style.summary.isEmpty)
            XCTAssertFalse(style.symbolName.isEmpty)
            XCTAssertFalse(style.summary.contains(String(UnicodeScalar(0x2014)!)))
        }
    }

    func testQuickActionItemsOrderAndCopy() {
        XCTAssertEqual(QuickActionItem.allCases, [.back, .forward, .reload, .tabs, .newTab, .share])
        XCTAssertEqual(QuickActionItem.newTab.title, "New Tab")
        XCTAssertEqual(QuickActionItem.reload.title, "Reload")
        XCTAssertEqual(QuickActionItem.reload.symbolName, "arrow.clockwise")
        for item in QuickActionItem.allCases {
            XCTAssertFalse(item.title.isEmpty)
            XCTAssertFalse(item.symbolName.isEmpty)
        }
    }

    func testQuickActionLayoutAnglesSpreadLeftToRight() {
        let angles = QuickActionLayout.angles(count: QuickActionItem.allCases.count)
        XCTAssertEqual(angles.count, 6)
        XCTAssertEqual(angles.first ?? 0, QuickActionLayout.startAngle, accuracy: 0.001)
        XCTAssertEqual(angles.last ?? 0, QuickActionLayout.endAngle, accuracy: 0.001)
        XCTAssertEqual(QuickActionLayout.angles(count: 1), [90])
        XCTAssertTrue(QuickActionLayout.angles(count: 0).isEmpty)
    }

    func testQuickActionLayoutOpensAwayFromChromeEdge() {
        let count = QuickActionItem.allCases.count
        let bottomFirst = QuickActionLayout.offset(index: 0, count: count, placement: .bottom)
        let bottomLast = QuickActionLayout.offset(index: count - 1, count: count, placement: .bottom)
        XCTAssertLessThan(bottomFirst.width, 0)
        XCTAssertGreaterThan(bottomLast.width, 0)
        XCTAssertLessThan(bottomFirst.height, 0, "Bottom chrome fans upward")

        let topFirst = QuickActionLayout.offset(index: 0, count: count, placement: .top)
        XCTAssertGreaterThan(topFirst.height, 0, "Top chrome fans downward")
        XCTAssertEqual(topFirst.width, bottomFirst.width, accuracy: 0.001)
        XCTAssertEqual(QuickActionLayout.offset(index: 99, count: count, placement: .bottom), .zero)
    }

    func testQuickActionFanSpacingFitsAllItems() {
        let count = QuickActionItem.allCases.count
        let offsets = (0..<count).map { QuickActionLayout.offset(index: $0, count: count, placement: .bottom) }
        for index in 1..<count {
            let dx = offsets[index].width - offsets[index - 1].width
            let dy = offsets[index].height - offsets[index - 1].height
            XCTAssertGreaterThan((dx * dx + dy * dy).squareRoot(), QuickActionLayout.buttonSize, "Fan buttons must not overlap")
        }
        // Outermost buttons stay on a 375pt wide screen when the fan opens from the center.
        let widest = offsets.map { abs($0.width) }.max() ?? 0
        XCTAssertLessThanOrEqual(widest + QuickActionLayout.buttonSize / 2, 187.5)
    }

    func testQuickActionLabelsDoNotTouch() {
        let titles = QuickActionItem.allCases.map(\.title)
        let width: CGFloat = 402
        let originX = width / 2
        for scale in [CGFloat(1), 1.6, 2.4] {
            let buttons = (0..<titles.count).map {
                QuickActionLayout.offset(index: $0, count: titles.count, placement: .bottom)
            }
            let sizes = titles.map { QuickActionLayout.captionBox(title: $0, scale: scale) }
            let centers = QuickActionLayout.labelCenters(
                buttons: buttons, sizes: sizes, outward: -1, originX: originX, width: width
            )
            XCTAssertEqual(centers.count, titles.count)
            for index in centers.indices {
                let size = sizes[index]
                let minX = 8 + size.width / 2 - originX
                let maxX = width - 8 - size.width / 2 - originX
                XCTAssertGreaterThanOrEqual(centers[index].width, minX - 0.5, titles[index])
                XCTAssertLessThanOrEqual(centers[index].width, maxX + 0.5, titles[index])
                for other in (index + 1)..<centers.count {
                    XCTAssertFalse(
                        Self.boxesTouch(centers[index], sizes[index], centers[other], sizes[other], gap: 16),
                        "\(titles[index]) overlaps \(titles[other]) at scale \(scale)"
                    )
                }
                XCTAssertFalse(
                    Self.boxesTouch(
                        centers[index], sizes[index], buttons[index],
                        CGSize(width: QuickActionLayout.buttonSize, height: QuickActionLayout.buttonSize),
                        gap: 16
                    ),
                    "\(titles[index]) overlaps its button at scale \(scale)"
                )
            }
        }
    }

    private static func boxesTouch(_ a: CGSize, _ aSize: CGSize, _ b: CGSize, _ bSize: CGSize, gap: CGFloat) -> Bool {
        let dx = abs(a.width - b.width)
        let dy = abs(a.height - b.height)
        return dx < (aSize.width + bSize.width) / 2 + gap && dy < (aSize.height + bSize.height) / 2 + gap
    }

    func testQuickActionFanClearsTheToolbarRow() {
        let count = QuickActionItem.allCases.count
        for placement in [AddressBarPlacement.bottom, AddressBarPlacement.top] {
            for index in 0..<count {
                let offset = QuickActionLayout.offset(index: index, count: count, placement: placement)
                // Toolbar row controls are 54pt tall around the center, so the lowest fan button
                // must start clear of that band.
                XCTAssertGreaterThan(abs(offset.height) - QuickActionLayout.buttonSize / 2, 27 + 8)
            }
        }
    }

    func testChromePreviewLayoutReflectsEveryCombination() {
        let classicBottom = ChromePreviewLayout.make(style: .classic, placement: .bottom)
        XCTAssertFalse(classicBottom.addressAtTop)
        XCTAssertTrue(classicBottom.showsNavRow)

        let classicTop = ChromePreviewLayout.make(style: .classic, placement: .top)
        XCTAssertTrue(classicTop.addressAtTop)
        XCTAssertTrue(classicTop.navRowAtBottom)

        let compactTop = ChromePreviewLayout.make(style: .compact, placement: .top)
        XCTAssertTrue(compactTop.addressAtTop)
        XCTAssertTrue(compactTop.showsFloatingRow)
        XCTAssertFalse(compactTop.showsNavRow)

        let quickBottom = ChromePreviewLayout.make(style: .quickAction, placement: .bottom)
        XCTAssertTrue(quickBottom.showsQuickActionButton)
        XCTAssertFalse(quickBottom.showsFloatingRow)
        XCTAssertFalse(quickBottom.addressAtTop)

        let quickTop = ChromePreviewLayout.make(style: .quickAction, placement: .top)
        XCTAssertTrue(quickTop.addressAtTop)
        XCTAssertNotEqual(quickTop, quickBottom)
    }

    func testAddressBarPlacement() {
        XCTAssertEqual(AddressBarPlacement.bottom.rawValue, "Bottom")
        XCTAssertEqual(AddressBarPlacement.top.rawValue, "Top")
        XCTAssertEqual(AddressBarPlacement.storageKey, "addressBarPlacement")
    }

    func testCompactPillTitleForNewTab() {
        XCTAssertEqual(
            CompactAddressChrome.pillTitle(hasPage: false, pageTitle: "", isReaderActive: false),
            "Search or enter a website"
        )
    }

    func testCompactPillTitleForLoadedPage() {
        XCTAssertEqual(
            CompactAddressChrome.pillTitle(hasPage: true, pageTitle: "Example", isReaderActive: false),
            "Example"
        )
        XCTAssertEqual(
            CompactAddressChrome.pillTitle(hasPage: true, pageTitle: "Reader", isReaderActive: true),
            "Reader"
        )
    }

    func testCompactHostSubtitle() {
        let url = URL(string: "https://www.example.com/path")
        XCTAssertEqual(CompactAddressChrome.hostSubtitle(url: url, hasPage: true), "example.com")
        XCTAssertNil(CompactAddressChrome.hostSubtitle(url: url, hasPage: false))
        XCTAssertNil(CompactAddressChrome.hostSubtitle(url: nil, hasPage: true))
    }

    func testCompactEditingPrefill() {
        let url = URL(string: "https://example.com/path?q=1")
        XCTAssertEqual(CompactAddressChrome.editingPrefill(url: url), "https://example.com/path?q=1")
        XCTAssertEqual(CompactAddressChrome.editingPrefill(url: nil), "")
    }

    func testAddressDisplayCollapsedLabel() {
        let url = URL(string: "https://www.apple.com/iphone")
        XCTAssertEqual(AddressDisplay.collapsedLabel(url: url, hasPage: true), "apple.com")
        XCTAssertEqual(AddressDisplay.collapsedLabel(url: nil, hasPage: false), "Search or enter a website")
    }

    func testQuickActionPillLabel() {
        let url = URL(string: "https://www.example.com/story")
        XCTAssertEqual(AddressDisplay.quickActionPillLabel(title: "Big News", url: url, hasPage: true), "example.com")
        XCTAssertEqual(AddressDisplay.quickActionPillLabel(title: "Reader", url: nil, hasPage: true), "Reader")
        XCTAssertEqual(AddressDisplay.quickActionPillLabel(title: " ", url: nil, hasPage: true), "Search")
        XCTAssertEqual(AddressDisplay.quickActionPillLabel(title: "Big News", url: url, hasPage: false), "Search or enter a website")
    }

    func testAddressDisplayPageSummary() {
        let url = URL(string: "https://www.example.com/story")
        XCTAssertEqual(AddressDisplay.pageSummary(title: "Big News", url: url, hasPage: true), "Big News, example.com")
        XCTAssertEqual(AddressDisplay.pageSummary(title: "  ", url: url, hasPage: true), "example.com")
        XCTAssertEqual(AddressDisplay.pageSummary(title: "example.com", url: url, hasPage: true), "example.com")
        XCTAssertEqual(AddressDisplay.pageSummary(title: "Reader", url: nil, hasPage: true), "Reader")
        XCTAssertEqual(AddressDisplay.pageSummary(title: "Big News", url: url, hasPage: false), "")
    }

    func testChromeModeTipKeysAndCopy() {
        XCTAssertEqual(ChromeModeTips.compactSeenKey, "hasSeenCompactModeTip")
        XCTAssertEqual(ChromeModeTips.topBarSeenKey, "hasSeenTopBarPlacementTip")
        XCTAssertEqual(ChromeModeTips.holdRevealSeenKey, "hasSeenHoldRevealTip")
        XCTAssertEqual(ChromeModeTips.quickActionSeenKey, "hasSeenQuickActionTip")
        XCTAssertFalse(ChromeModeTips.quickActionMessage.contains(String(UnicodeScalar(0x2014)!)))
        XCTAssertFalse(ChromeModeTips.compactMessage.contains(String(UnicodeScalar(0x2014)!)))
        XCTAssertTrue(ChromeModeTips.quickActionMessage.contains("search bar"))
        XCTAssertFalse(ChromeModeTips.quickActionMessage.contains("Tap the address"))
        XCTAssertFalse(ChromeModeTips.topBarMessage.isEmpty)
        XCTAssertFalse(ChromeModeTips.holdRevealMessage.isEmpty)
    }

    func testConnectionSecurityEvaluate() {
        let https = URL(string: "https://example.com")
        let http = URL(string: "http://example.com")
        XCTAssertEqual(
            ConnectionSecurity.evaluate(url: https, hasPage: true, hasOnlySecureContent: true),
            .secure
        )
        XCTAssertEqual(
            ConnectionSecurity.evaluate(url: https, hasPage: true, hasOnlySecureContent: false),
            .notSecure
        )
        XCTAssertEqual(
            ConnectionSecurity.evaluate(url: http, hasPage: true, hasOnlySecureContent: true),
            .notSecure
        )
        XCTAssertEqual(
            ConnectionSecurity.evaluate(url: https, hasPage: false, hasOnlySecureContent: true),
            .none
        )
        XCTAssertEqual(
            ConnectionSecurity.evaluate(url: nil, hasPage: true, hasOnlySecureContent: true),
            .none
        )
        XCTAssertEqual(ConnectionSecurity.secure.accessibilityLabel, "Secure connection")
        XCTAssertEqual(ConnectionSecurity.notSecure.accessibilityLabel, "Not Secure")
        XCTAssertNil(ConnectionSecurity.none.accessibilityLabel)
    }
}
