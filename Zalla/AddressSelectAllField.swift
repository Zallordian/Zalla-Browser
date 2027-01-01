import SwiftUI
import UIKit

/// When the address bar should select its whole URL. A later tap inside the focused field leaves the caret alone.
enum AddressSelectAll {
    static func shouldSelectAll(wasFirstResponder: Bool, text: String) -> Bool {
        !wasFirstResponder && !text.isEmpty
    }
}

/// UIKit field so the first focus selects the whole URL, including a long encoded address.
/// SwiftUI's TextField puts the caret at the end, and a delayed selectAll loses the race with that.
@MainActor
final class SelectAllTextField: UITextField {
    /// Select-all runs once for each time the field becomes first responder.
    private var selectedForThisFocus = false

    override func becomeFirstResponder() -> Bool {
        let already = isFirstResponder
        let accepted = super.becomeFirstResponder()
        if accepted, !already, !selectedForThisFocus,
           AddressSelectAll.shouldSelectAll(wasFirstResponder: false, text: text ?? "") {
            selectedForThisFocus = true
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isFirstResponder else { return }
                self.selectAll(nil)
            }
        }
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned { selectedForThisFocus = false }
        return resigned
    }
}

/// How the address field follows the editing session. Text changes never end focus.
enum AddressFieldFocus {
    static func shouldBecomeFirstResponder(wantsFocus: Bool, isFirstResponder: Bool) -> Bool {
        wantsFocus && !isFirstResponder
    }

    static func shouldResignFirstResponder(wantsFocus: Bool, isFirstResponder: Bool) -> Bool {
        !wantsFocus && isFirstResponder
    }

    /// A text edit is not a reason to leave the field.
    static func focusAfterTextChange(currentlyFocused: Bool) -> Bool {
        currentlyFocused
    }
}

/// Keyboard lift for the bottom bar. The overlap is the part of the screen the keyboard covers.
enum KeyboardLift {
    static func overlap(screenHeight: CGFloat, keyboardMinY: CGFloat) -> CGFloat {
        max(0, screenHeight - keyboardMinY)
    }
}

/// Address and search field used by the toolbars and by Home / New Tab.
struct AddressSelectAllField: UIViewRepresentable {
    var placeholder: String
    @Binding var text: String
    var wantsFocus: Bool
    var onFocusChange: (Bool) -> Void
    var onSubmit: () -> Void
    var accessibilityLabel: String

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> SelectAllTextField {
        let field = SelectAllTextField()
        field.delegate = context.coordinator
        field.placeholder = placeholder
        field.borderStyle = .none
        field.backgroundColor = .clear
        field.font = .preferredFont(forTextStyle: .body)
        field.adjustsFontForContentSizeCategory = true
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.keyboardType = .webSearch
        field.returnKeyType = .go
        field.textContentType = .URL
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setContentHuggingPriority(.required, for: .vertical)
        field.accessibilityLabel = accessibilityLabel
        field.addTarget(context.coordinator, action: #selector(Coordinator.editingChanged), for: .editingChanged)
        return field
    }

    func updateUIView(_ field: SelectAllTextField, context: Context) {
        context.coordinator.parent = self
        // While the person is editing, the field owns the text. Writing it back resets the selection
        // and can drop first responder, which closes the keyboard after backspace or paste.
        if !field.isFirstResponder, field.text != text {
            field.text = text
        }
        field.placeholder = placeholder
        field.accessibilityLabel = accessibilityLabel
        if AddressFieldFocus.shouldBecomeFirstResponder(wantsFocus: wantsFocus, isFirstResponder: field.isFirstResponder) {
            field.becomeFirstResponder()
        } else if AddressFieldFocus.shouldResignFirstResponder(wantsFocus: wantsFocus, isFirstResponder: field.isFirstResponder) {
            field.resignFirstResponder()
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: AddressSelectAllField

        init(parent: AddressSelectAllField) {
            self.parent = parent
        }

        @objc func editingChanged(_ field: UITextField) {
            parent.text = field.text ?? ""
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            if !parent.wantsFocus {
                parent.onFocusChange(true)
            }
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            // Only a real end of editing clears focus. The parent sets wantsFocus false for submit, cancel, or a tap outside.
            if parent.wantsFocus {
                parent.onFocusChange(false)
            }
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            parent.onSubmit()
            return true
        }
    }
}
