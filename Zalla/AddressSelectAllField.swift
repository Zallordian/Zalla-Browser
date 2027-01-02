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

    /// Focus state is written only when the value actually changes.
    static func changed(from current: Bool, to next: Bool) -> Bool {
        current != next
    }

    /// First responder changes only when the focus request itself changes.
    /// Repeating the same request on every SwiftUI update is what re-entered the 1.0.5 loop.
    static func shouldApply(previous: Bool?, wantsFocus: Bool) -> Bool {
        previous != wantsFocus
    }
}

/// Keyboard lift for the bottom bar. The overlap is the part of the screen the keyboard covers.
enum KeyboardLift {
    static func overlap(screenHeight: CGFloat, keyboardMinY: CGFloat) -> CGFloat {
        max(0, screenHeight - keyboardMinY)
    }

    /// Layout updates only when the covered height actually changes.
    static func shouldUpdate(current: CGFloat, next: CGFloat) -> Bool {
        abs(current - next) > 0.5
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
    var accessibilityIdentifier: String? = nil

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
        field.accessibilityIdentifier = accessibilityIdentifier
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
        field.accessibilityIdentifier = accessibilityIdentifier
        // 1.0.4 asked for first responder during this update, on the same turn as the tap.
        // Do that only when the focus request changes, so the delegate cannot spin the main thread.
        context.coordinator.applyFocus(wantsFocus, on: field)
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: AddressSelectAllField
        /// Last focus request applied to the field. Nil until the first update.
        private(set) var lastAppliedFocus: Bool?
        private var applyingFocus = false
        /// How many times a focus request actually changed first responder. Tests read this.
        private(set) var focusTransitions = 0

        init(parent: AddressSelectAllField) {
            self.parent = parent
        }

        @objc func editingChanged(_ field: UITextField) {
            let next = field.text ?? ""
            guard parent.text != next else { return }
            parent.text = next
        }

        /// Becomes or resigns first responder on this turn, and only when the request changes.
        func applyFocus(_ wantsFocus: Bool, on field: UITextField) {
            guard AddressFieldFocus.shouldApply(previous: lastAppliedFocus, wantsFocus: wantsFocus) else { return }
            lastAppliedFocus = wantsFocus
            focusTransitions += 1
            guard !applyingFocus else { return }
            applyingFocus = true
            defer { applyingFocus = false }
            if wantsFocus {
                if AddressFieldFocus.shouldBecomeFirstResponder(wantsFocus: true, isFirstResponder: field.isFirstResponder) {
                    field.becomeFirstResponder()
                }
            } else if AddressFieldFocus.shouldResignFirstResponder(wantsFocus: false, isFirstResponder: field.isFirstResponder) {
                field.resignFirstResponder()
            }
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            guard AddressFieldFocus.changed(from: parent.wantsFocus, to: true) else { return }
            parent.onFocusChange(true)
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            // A tap outside ends editing while the parent still thinks the field is focused.
            guard AddressFieldFocus.changed(from: parent.wantsFocus, to: false) else { return }
            parent.onFocusChange(false)
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            parent.onSubmit()
            return true
        }
    }
}
