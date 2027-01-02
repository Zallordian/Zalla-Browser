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
        // Never become or resign first responder during the SwiftUI update itself. That re-enters
        // the delegate and can spin the main thread until the watchdog kills the app.
        context.coordinator.requestFocus(wantsFocus, on: field)
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: AddressSelectAllField
        /// Last focus request applied to the field. Nil until the first update.
        private(set) var lastRequestedFocus: Bool?
        private var applyingFocus = false
        /// How many times a focus request actually scheduled a responder change. Tests read this.
        private(set) var focusTransitions = 0

        init(parent: AddressSelectAllField) {
            self.parent = parent
        }

        @objc func editingChanged(_ field: UITextField) {
            let next = field.text ?? ""
            guard parent.text != next else { return }
            parent.text = next
        }

        /// Applies focus only when the request changes, and only on the next turn of the run loop.
        func requestFocus(_ wantsFocus: Bool, on field: UITextField) {
            if lastRequestedFocus == wantsFocus { return }
            lastRequestedFocus = wantsFocus
            focusTransitions += 1
            DispatchQueue.main.async { [weak self, weak field] in
                guard let self, let field else { return }
                guard !self.applyingFocus else { return }
                self.applyingFocus = true
                defer { self.applyingFocus = false }
                if wantsFocus {
                    if AddressFieldFocus.shouldBecomeFirstResponder(wantsFocus: true, isFirstResponder: field.isFirstResponder) {
                        field.becomeFirstResponder()
                    }
                    // The page address field is inserted by the pill tap. If that first
                    // becomeFirstResponder misses, one later turn tries again.
                    if !field.isFirstResponder {
                        DispatchQueue.main.async { [weak self, weak field] in
                            guard let self, let field, self.parent.wantsFocus else { return }
                            if AddressFieldFocus.shouldBecomeFirstResponder(wantsFocus: true, isFirstResponder: field.isFirstResponder) {
                                field.becomeFirstResponder()
                            }
                        }
                    }
                } else if AddressFieldFocus.shouldResignFirstResponder(wantsFocus: false, isFirstResponder: field.isFirstResponder) {
                    field.resignFirstResponder()
                }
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
