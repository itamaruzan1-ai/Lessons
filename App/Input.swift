import SwiftUI
import UIKit

/// One line of text on a plain UIKit field. SwiftUI's own field hid the digits while typing in the right to left forms.
struct Input: UIViewRepresentable {
    @Binding var text: String
    var hint = ""
    var keys: UIKeyboardType = .default
    var ltr = false
    /// The value is drawn by the parent, this field only takes the typing
    var ghost = false
    var focus: Binding<Bool>?
    var done: () -> Void = {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context c: Context) -> UITextField {
        let f = UITextField()
        f.delegate = c.coordinator
        f.addTarget(c.coordinator, action: #selector(Coordinator.changed), for: .editingChanged)
        f.keyboardType = keys
        f.textAlignment = ltr ? .left : .right
        f.semanticContentAttribute = ltr ? .forceLeftToRight : .forceRightToLeft
        f.autocorrectionType = ltr ? .no : .default
        f.autocapitalizationType = .none
        f.returnKeyType = .done
        f.setContentHuggingPriority(.defaultLow, for: .horizontal)
        f.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        // Number keyboards have no return key
        if keys == .decimalPad || keys == .phonePad {
            let bar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 48))
            bar.items = [UIBarButtonItem(systemItem: .flexibleSpace), UIBarButtonItem(title: "סיום", style: .done, target: f, action: #selector(UIResponder.resignFirstResponder))]
            f.inputAccessoryView = bar
        }
        return f
    }
    func updateUIView(_ f: UITextField, context c: Context) {
        c.coordinator.me = self
        if f.text != text { f.text = text }
        f.font = UIFont(name: Face.name(.regular), size: 17 * Face.scale) ?? .systemFont(ofSize: 17)
        f.textColor = ghost ? .clear : UIColor(Ink.text)
        f.tintColor = ghost ? .clear : UIColor(Ink.accent)
        f.attributedPlaceholder = NSAttributedString(string: hint, attributes: [.foregroundColor: UIColor(Ink.mute)])
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var me: Input
        init(_ i: Input) { me = i }
        @objc func changed(_ f: UITextField) { me.text = f.text ?? "" }
        func textFieldDidBeginEditing(_ f: UITextField) { me.focus?.wrappedValue = true; end(f) }
        func textFieldDidEndEditing(_ f: UITextField) { me.focus?.wrappedValue = false }
        func textFieldDidChangeSelection(_ f: UITextField) { end(f) }
        /// The drawn cursor is always after the last digit, so the real one stays there too
        private func end(_ f: UITextField) {
            guard me.ghost, let r = f.textRange(from: f.endOfDocument, to: f.endOfDocument), f.selectedTextRange != r else { return }
            f.selectedTextRange = r
        }
        func textFieldShouldReturn(_ f: UITextField) -> Bool { f.resignFirstResponder(); me.done(); return true }
    }
}

/// A sum in shekels. The digits are drawn here, so they are always seen as they are typed.
struct PriceInput: View {
    @Binding var text: String
    @State private var on = false
    @State private var blink = false
    var body: some View {
        HStack(spacing: 2) {
            Text(verbatim: "₪").foregroundStyle(Ink.mute)
            Text(verbatim: text).foregroundStyle(Ink.text)
            if on {
                RoundedRectangle(cornerRadius: 1).fill(Ink.accent).frame(width: 2, height: 24).opacity(blink ? 0.15 : 1)
                    .onAppear { blink = false; withAnimation(.easeInOut(duration: 0.55).repeatForever()) { blink = true } }
            }
            Spacer(minLength: 0)
        }
        .font(.he(20, .bold)).lineLimit(1).minimumScaleFactor(0.5)
        .environment(\.layoutDirection, .leftToRight).allowsHitTesting(false)
        .overlay { Input(text: $text, keys: .decimalPad, ltr: true, ghost: true, focus: $on) }
        .padding(.horizontal, 14).frame(minHeight: 50)
        .background(Ink.card2, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(on ? Ink.accent : .clear, lineWidth: 2))
    }
}
