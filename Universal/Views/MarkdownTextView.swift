import SwiftUI
import UIKit

/// Runs formatting commands on a `MarkdownTextView`, for example from a toolbar.
@MainActor
final class MarkdownEditorController {
    fileprivate weak var textView: UITextView?
    fileprivate var onTextChange: ((String) -> Void)?
    /// Character offset to put the cursor at the next time the text view starts editing.
    var pendingCursor: Int?
    /// Called with the text and the selection when the user asks to add a link.
    var onRequestLink: ((String, Range<Int>) -> Void)?

    /// Replaces the whole text while the text view is not editing, for changes made
    /// elsewhere (such as in a dialog), and places the cursor for the next edit.
    func setText(_ text: String, cursor: Int) {
        pendingCursor = cursor
        guard let textView, textView.text != text else { return }
        textView.text = text
        onTextChange?(text)
    }

    /// Asks the owner to show the link dialog for the current selection.
    func requestLink() {
        guard let textView else { return }
        let text = textView.text ?? ""
        onRequestLink?(text, TextOffsets.characterRange(textView.selectedRange, in: text))
    }

    fileprivate func applyPendingCursor() {
        guard let textView, let cursor = pendingCursor else { return }
        pendingCursor = nil
        let text = textView.text ?? ""
        textView.selectedRange = NSRange(location: TextOffsets.utf16Offset(ofCharacter: cursor, in: text), length: 0)
        // The text view does not scroll itself; once the keyboard is up, scroll the
        // surrounding scroll view so the cursor is visible.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak textView] in
            guard let textView, let position = textView.selectedTextRange?.start else { return }
            var scrollView = textView.superview
            while let view = scrollView, !(view is UIScrollView) { scrollView = view.superview }
            guard let scrollView = scrollView as? UIScrollView else { return }
            let caret = textView.caretRect(for: position).insetBy(dx: 0, dy: -24)
            scrollView.scrollRectToVisible(textView.convert(caret, to: scrollView), animated: true)
        }
    }

    /// Applies a command to the current text and selection.
    func perform(_ command: (String, Range<Int>) -> TextEdit) {
        guard let textView else { return }
        let text = textView.text ?? ""
        let selection = TextOffsets.characterRange(textView.selectedRange, in: text)
        apply(command(text, selection))
    }

    fileprivate func apply(_ edit: TextEdit) {
        guard let textView else { return }
        TextOffsets.replace(in: textView, with: edit)
        onTextChange?(textView.text ?? "")
    }
}

/// A growing, non-scrolling text view for markdown. Wraps `UITextView` because list
/// continuation has to intercept the Return key before the line break is inserted,
/// which SwiftUI's `TextField` does not allow reliably.
struct MarkdownTextView: UIViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    let placeholder: String
    let controller: MarkdownEditorController
    /// Shown above the keyboard while the text view is being edited.
    let accessory: AnyView?
    var minHeight: CGFloat = 200

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.delegate = context.coordinator
        textView.font = .preferredFont(forTextStyle: .body)
        textView.adjustsFontForContentSizeCategory = true
        textView.textColor = .label
        textView.backgroundColor = .clear
        textView.isScrollEnabled = false
        // Markdown syntax must stay as typed: no em dashes for "---", no curly quotes.
        textView.smartDashesType = .no
        textView.smartQuotesType = .no
        textView.textContainerInset = .zero
        textView.textContainer.lineFragmentPadding = 0
        textView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textView.accessibilityIdentifier = "note.body"
        textView.text = text

        context.coordinator.placeholderLabel.text = placeholder
        context.coordinator.placeholderLabel.isHidden = !text.isEmpty
        context.coordinator.attachPlaceholder(to: textView)

        if let accessory {
            let host = UIHostingController(rootView: accessory)
            host.safeAreaRegions = []
            host.view.backgroundColor = .clear
            host.view.frame = CGRect(x: 0, y: 0, width: 0, height: 56)
            host.view.autoresizingMask = .flexibleWidth
            context.coordinator.accessoryHost = host
            textView.inputAccessoryView = host.view
        }

        controller.textView = textView
        controller.onTextChange = { [weak coordinator = context.coordinator] newText in
            coordinator?.textDidChange(newText)
        }
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        context.coordinator.parent = self
        if textView.text != text {
            textView.text = text
            context.coordinator.placeholderLabel.isHidden = !text.isEmpty
        }
        if let accessory {
            context.coordinator.accessoryHost?.rootView = accessory
        }
        if isFocused, !textView.isFirstResponder {
            // Becoming first responder during a view update is not allowed.
            DispatchQueue.main.async {
                textView.becomeFirstResponder()
                controller.applyPendingCursor()
            }
        } else if !isFocused, textView.isFirstResponder {
            DispatchQueue.main.async { textView.resignFirstResponder() }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        let width = proposal.width ?? uiView.bounds.width
        let fitting = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: max(fitting.height, minHeight))
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: MarkdownTextView
        var accessoryHost: UIHostingController<AnyView>?
        let placeholderLabel = UILabel()

        init(parent: MarkdownTextView) {
            self.parent = parent
        }

        func attachPlaceholder(to textView: UITextView) {
            placeholderLabel.font = .preferredFont(forTextStyle: .body)
            placeholderLabel.adjustsFontForContentSizeCategory = true
            placeholderLabel.textColor = .placeholderText
            placeholderLabel.numberOfLines = 0
            placeholderLabel.isAccessibilityElement = false
            placeholderLabel.translatesAutoresizingMaskIntoConstraints = false
            textView.addSubview(placeholderLabel)
            NSLayoutConstraint.activate([
                placeholderLabel.topAnchor.constraint(equalTo: textView.topAnchor),
                placeholderLabel.leadingAnchor.constraint(equalTo: textView.leadingAnchor),
                placeholderLabel.widthAnchor.constraint(equalTo: textView.widthAnchor),
            ])
            textView.accessibilityHint = parent.placeholder
        }

        func textDidChange(_ text: String) {
            placeholderLabel.isHidden = !text.isEmpty
            placeholderLabel.isHidden = !text.isEmpty
            if parent.text != text {
                parent.text = text
            }
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText: String) -> Bool {
            guard replacementText == "\n", let old = textView.text,
                  let swiftRange = Range(range, in: old)
            else { return true }

            let new = old.replacingCharacters(in: swiftRange, with: "\n")
            let cursor = old.distance(from: old.startIndex, to: swiftRange.lowerBound)
            guard let edit = MarkdownEditing.continueList(old: old, new: new, cursor: cursor) else { return true }

            parent.controller.apply(edit)
            return false
        }

        func textViewDidChange(_ textView: UITextView) {
            textDidChange(textView.text ?? "")
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            if !parent.isFocused { parent.isFocused = true }
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            if parent.isFocused { parent.isFocused = false }
        }
    }
}

/// Conversions between character offsets (used by `MarkdownEditing`) and the
/// UTF-16 offsets that `UITextView` works with.
enum TextOffsets {
    static func utf16Offset(ofCharacter offset: Int, in text: String) -> Int {
        let index = text.index(text.startIndex, offsetBy: min(max(offset, 0), text.count))
        return text.utf16.distance(from: text.utf16.startIndex, to: index)
    }

    static func characterRange(_ range: NSRange, in text: String) -> Range<Int> {
        guard let swiftRange = Range(range, in: text) else { return text.count..<text.count }
        let lower = text.distance(from: text.startIndex, to: swiftRange.lowerBound)
        return lower..<(lower + text[swiftRange].count)
    }

    /// Replaces only the part of the text that changed, so the edit is undoable as one step,
    /// then moves the selection.
    @MainActor
    static func replace(in textView: UITextView, with edit: TextEdit) {
        let old = Array(textView.text ?? "")
        let new = Array(edit.text)
        var prefix = 0
        while prefix < old.count, prefix < new.count, old[prefix] == new[prefix] { prefix += 1 }
        var suffix = 0
        while suffix < old.count - prefix, suffix < new.count - prefix,
              old[old.count - 1 - suffix] == new[new.count - 1 - suffix] {
            suffix += 1
        }

        let oldText = String(old)
        let start = utf16Offset(ofCharacter: prefix, in: oldText)
        let end = utf16Offset(ofCharacter: old.count - suffix, in: oldText)
        let replacement = String(new[prefix..<(new.count - suffix)])
        if let from = textView.position(from: textView.beginningOfDocument, offset: start),
           let to = textView.position(from: textView.beginningOfDocument, offset: end),
           let range = textView.textRange(from: from, to: to) {
            textView.replace(range, withText: replacement)
        } else {
            textView.text = edit.text
        }

        let text = textView.text ?? ""
        let lower = utf16Offset(ofCharacter: edit.selection.lowerBound, in: text)
        let upper = utf16Offset(ofCharacter: edit.selection.upperBound, in: text)
        textView.selectedRange = NSRange(location: lower, length: upper - lower)
    }
}
