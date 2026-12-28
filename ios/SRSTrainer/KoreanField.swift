import SwiftUI
import UIKit

/// A text field that opens with the Korean keyboard, if the phone has one.
struct KoreanField: UIViewRepresentable {
    @Binding var text: String
    var placeholder = "한국어"
    var size: CGFloat = 28
    var alignment = NSTextAlignment.natural
    var focusesAtOnce = false
    var returnKey = UIReturnKeyType.done
    var onSubmit: () -> Void = {}

    func makeUIView(context: Context) -> Field {
        let field = Field()
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed), for: .editingChanged)
        field.font = UIFontMetrics(forTextStyle: .title1).scaledFont(for: .systemFont(ofSize: size, weight: .bold))
        field.adjustsFontForContentSizeCategory = true
        field.adjustsFontSizeToFitWidth = true
        field.minimumFontSize = 15
        field.textColor = .black
        field.tintColor = UIColor(Style.accent)
        field.textAlignment = alignment
        field.attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [.foregroundColor: UIColor(white: 200 / 255, alpha: 1)])
        field.accessibilityLabel = "Korean"
        field.returnKeyType = returnKey
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.spellCheckingType = .no
        field.inlinePredictionType = .no
        field.focusesAtOnce = focusesAtOnce
        field.setContentHuggingPriority(.required, for: .vertical)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateUIView(_ field: Field, context: Context) {
        context.coordinator.parent = self
        if field.text != text {
            // Finish the syllable first, or the keyboard puts it back with the next key
            if field.markedTextRange != nil { field.unmarkText() }
            field.text = text
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Field: UITextField {
        var focusesAtOnce = false
        override var textInputContextIdentifier: String? { "korean" }
        override var textInputMode: UITextInputMode? {
            UITextInputMode.activeInputModes.first { $0.primaryLanguage?.hasPrefix("ko") == true } ?? super.textInputMode
        }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, focusesAtOnce else { return }
            // Waits for the sheet to finish opening before asking for the keyboard
            Task { try? await Task.sleep(for: .seconds(0.4)); becomeFirstResponder() }
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: KoreanField
        init(_ parent: KoreanField) { self.parent = parent }

        @objc func changed(_ field: UITextField) { parent.text = field.text ?? "" }
        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            parent.text = field.text ?? ""
            parent.onSubmit()
            return false
        }
    }
}
