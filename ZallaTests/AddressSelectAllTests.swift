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
