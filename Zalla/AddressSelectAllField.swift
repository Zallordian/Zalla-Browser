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
    override func becomeFirstResponder() -> Bool {
        let already = isFirstResponder
        let accepted = super.becomeFirstResponder()
        if accepted, AddressSelectAll.shouldSelectAll(wasFirstResponder: already, text: text ?? "") {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isFirstResponder else { return }
                guard AddressSelectAll.shouldSelectAll(wasFirstResponder: false, text: self.text ?? "") else { return }
                self.selectAll(nil)
            }
        }
        return accepted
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
        if field.text != text {
            field.text = text
        }
        field.placeholder = placeholder
        field.accessibilityLabel = accessibilityLabel
        if wantsFocus {
            if !field.isFirstResponder {
                field.becomeFirstResponder()
            }
        } else if field.isFirstResponder {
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
