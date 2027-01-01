import SwiftUI
import UIKit
import XCTest
@testable import Zalla

final class AddressSelectAllTests: XCTestCase {
    func testSelectsOnlyWhenFocusStartsAndTheFieldHasText() {
        XCTAssertTrue(AddressSelectAll.shouldSelectAll(wasFirstResponder: false, text: "https://example.com/search?q=a%20long%20query"))
        XCTAssertFalse(AddressSelectAll.shouldSelectAll(wasFirstResponder: true, text: "https://example.com/search?q=a%20long%20query"))
        XCTAssertFalse(AddressSelectAll.shouldSelectAll(wasFirstResponder: false, text: ""))
    }

    @MainActor
    func testFirstFocusSelectsTheWholeURLAndASecondFocusCallDoesNotReselect() async throws {
        let window = makeWindow()
        let field = SelectAllTextField(frame: CGRect(x: 0, y: 0, width: 320, height: 64))
        let url = "https://search.brave.com/search?q=zalla%20browser&source=web"
        field.text = url
        window.addSubview(field)
        window.makeKeyAndVisible()

        XCTAssertTrue(field.becomeFirstResponder())
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(field.selectedTextRange, field.textRange(from: field.beginningOfDocument, to: field.endOfDocument))

        let caret = field.position(from: field.beginningOfDocument, offset: 8)!
        field.selectedTextRange = field.textRange(from: caret, to: caret)
        XCTAssertTrue(field.becomeFirstResponder())
        XCTAssertEqual(field.offset(from: field.beginningOfDocument, to: field.selectedTextRange!.start), 8)
        XCTAssertEqual(field.offset(from: field.beginningOfDocument, to: field.selectedTextRange!.end), 8)

        field.resignFirstResponder()
        XCTAssertTrue(field.becomeFirstResponder())
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(field.selectedTextRange, field.textRange(from: field.beginningOfDocument, to: field.endOfDocument))
    }

    func testTextEditsDoNotEndFocus() {
        XCTAssertTrue(AddressFieldFocus.focusAfterTextChange(currentlyFocused: true))
        XCTAssertFalse(AddressFieldFocus.focusAfterTextChange(currentlyFocused: false))
        XCTAssertFalse(AddressFieldFocus.shouldResignFirstResponder(wantsFocus: true, isFirstResponder: true))
        XCTAssertTrue(AddressFieldFocus.shouldResignFirstResponder(wantsFocus: false, isFirstResponder: true))
        XCTAssertTrue(AddressFieldFocus.shouldBecomeFirstResponder(wantsFocus: true, isFirstResponder: false))
    }

    @MainActor
    func testCoordinatorTextChangeKeepsTheEditingSession() {
        var text = "https://example.com/very/long"
        var focused = true
        let field = AddressSelectAllField(
            placeholder: "Search",
            text: Binding(get: { text }, set: { text = $0 }),
            wantsFocus: focused,
            onFocusChange: { focused = $0 },
            onSubmit: {},
            accessibilityLabel: "Search"
        )
        let coordinator = AddressSelectAllField.Coordinator(parent: field)
        let editor = UITextField()
        editor.text = ""
        coordinator.editingChanged(editor)
        XCTAssertEqual(text, "")
        XCTAssertTrue(focused, "Clearing the address must not drop focus")
        editor.text = "https://example.com/pasted"
        coordinator.editingChanged(editor)
        XCTAssertEqual(text, "https://example.com/pasted")
        XCTAssertTrue(focused, "Pasting must not drop focus")
    }

    func testKeyboardOverlapUsesTheKeyboardTop() {
        XCTAssertEqual(KeyboardLift.overlap(screenHeight: 852, keyboardMinY: 516), 336)
        XCTAssertEqual(KeyboardLift.overlap(screenHeight: 852, keyboardMinY: 852), 0)
    }

    @MainActor
    private func makeWindow() -> UIWindow {
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 320, height: 64)
            return window
        }
        return UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 64))
    }
}
