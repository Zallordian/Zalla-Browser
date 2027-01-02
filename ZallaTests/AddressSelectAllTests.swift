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
        XCTAssertFalse(KeyboardLift.shouldUpdate(current: 336, next: 336))
        XCTAssertTrue(KeyboardLift.shouldUpdate(current: 0, next: 336))
    }

    @MainActor
    func testFocusRequestHappensOnceAndTextChangesDoNotReenter() async throws {
        var text = "https://example.com"
        var focused = false
        var focusWrites = 0
        let representable = AddressSelectAllField(
            placeholder: "Search",
            text: Binding(get: { text }, set: { text = $0 }),
            wantsFocus: false,
            onFocusChange: { next in
                focusWrites += 1
                focused = next
            },
            onSubmit: {},
            accessibilityLabel: "Search"
        )
        let coordinator = AddressSelectAllField.Coordinator(parent: representable)
        let editor = SelectAllTextField()

        coordinator.requestFocus(false, on: editor)
        coordinator.requestFocus(false, on: editor)
        XCTAssertEqual(coordinator.focusTransitions, 1)

        coordinator.requestFocus(true, on: editor)
        coordinator.requestFocus(true, on: editor)
        XCTAssertEqual(coordinator.focusTransitions, 2, "A repeated focus request must not start another responder change")

        coordinator.parent = AddressSelectAllField(
            placeholder: "Search",
            text: Binding(get: { text }, set: { text = $0 }),
            wantsFocus: true,
            onFocusChange: { next in
                focusWrites += 1
                focused = next
            },
            onSubmit: {},
            accessibilityLabel: "Search"
        )
        editor.text = ""
        coordinator.editingChanged(editor)
        editor.text = "https://example.com/pasted"
        coordinator.editingChanged(editor)
        XCTAssertEqual(text, "https://example.com/pasted")
        XCTAssertEqual(focusWrites, 0, "Text edits must not write focus")
        XCTAssertFalse(focused)

        coordinator.textFieldDidBeginEditing(editor)
        coordinator.textFieldDidBeginEditing(editor)
        XCTAssertEqual(focusWrites, 0, "Begin editing must not rewrite focus that is already requested")

        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(coordinator.focusTransitions, 2)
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
