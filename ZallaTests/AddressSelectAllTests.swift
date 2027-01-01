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
    func testFirstFocusSelectsTheWholeURLAndASecondFocusCallDoesNotReselect() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 64))
        let field = SelectAllTextField(frame: window.bounds)
        let url = "https://search.brave.com/search?q=zalla%20browser&source=web"
        field.text = url
        window.addSubview(field)
        window.makeKeyAndVisible()

        XCTAssertTrue(field.becomeFirstResponder())
        let selected = expectation(description: "whole URL selected")
        DispatchQueue.main.async {
            XCTAssertEqual(field.selectedTextRange, field.textRange(from: field.beginningOfDocument, to: field.endOfDocument))
            selected.fulfill()
        }
        wait(for: [selected], timeout: 1)

        let caret = field.position(from: field.beginningOfDocument, offset: 8)!
        field.selectedTextRange = field.textRange(from: caret, to: caret)
        XCTAssertTrue(field.becomeFirstResponder())
        XCTAssertEqual(field.offset(from: field.beginningOfDocument, to: field.selectedTextRange!.start), 8)
        XCTAssertEqual(field.offset(from: field.beginningOfDocument, to: field.selectedTextRange!.end), 8)

        field.resignFirstResponder()
        XCTAssertTrue(field.becomeFirstResponder())
        let again = expectation(description: "selected again on the next focus")
        DispatchQueue.main.async {
            XCTAssertEqual(field.selectedTextRange, field.textRange(from: field.beginningOfDocument, to: field.endOfDocument))
            again.fulfill()
        }
        wait(for: [again], timeout: 1)
    }
}
