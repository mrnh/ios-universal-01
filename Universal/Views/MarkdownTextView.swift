import SwiftUI
import UIKit

/// Runs formatting commands on a `MarkdownTextView`, for example from a toolbar, and
/// tells it what formatting the cursor is in.
@MainActor
@Observable
final class MarkdownEditorController {
    @ObservationIgnored fileprivate weak var textView: UITextView?
    @ObservationIgnored fileprivate weak var coordinator: MarkdownTextView.Coordinator?
    @ObservationIgnored fileprivate var onTextChange: ((String) -> Void)?
    /// Character offset to put the cursor at the next time the text view starts editing.
    @ObservationIgnored var pendingCursor: Int?
    /// Called with the text and the selection when the user asks to add a link.
    @ObservationIgnored var onRequestLink: ((String, Range<Int>) -> Void)?
    /// Called with the character offset of a link's text when the user chooses Edit URL.
    @ObservationIgnored var onEditLink: ((Int) -> Void)?

    /// The formatting at the cursor, for the formatting bar.
    private(set) var state = FormatState()

    fileprivate func update(_ state: FormatState) {
        if self.state != state { self.state = state }
    }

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

    /// Bold or italic from the formatting bar.
    func toggle(bold: Bool) {
        guard let textView else { return }
        coordinator?.selectionGeneration += 1
        let text = textView.text ?? ""
        apply(LiveMarkdownTyping.toggle(bold: bold, in: text, selection: textView.selectedRange, document: LiveMarkdown.parse(text)))
    }

    fileprivate func applyPendingCursor() {
        guard let textView, let cursor = pendingCursor else { return }
        pendingCursor = nil
        let text = textView.text ?? ""
        coordinator?.setSelection(NSRange(location: TextOffsets.utf16Offset(ofCharacter: cursor, in: text), length: 0))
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
        coordinator?.isApplying = true
        TextOffsets.replace(in: textView, with: edit)
        coordinator?.isApplying = false
        onTextChange?(textView.text ?? "")
    }

    fileprivate func apply(_ edit: LiveEdit) {
        guard let textView else { return }
        coordinator?.isApplying = true
        if edit.range.length > 0 || !edit.replacement.isEmpty,
           let from = textView.position(from: textView.beginningOfDocument, offset: edit.range.location),
           let to = textView.position(from: from, offset: edit.range.length),
           let range = textView.textRange(from: from, to: to) {
            textView.replace(range, withText: edit.replacement)
        }
        coordinator?.isApplying = false
        onTextChange?(textView.text ?? "")
        coordinator?.setSelection(edit.selection)
    }
}

/// A growing, non-scrolling text view that formats markdown while the user types: the
/// symbols are hidden and the text shows as it will look, but the text stays markdown.
/// Wraps `UITextView` because typing rules (list continuation, closing symbols) have to
/// intercept keys before the text changes, which SwiftUI's `TextField` does not allow.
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
        // TextKit 1 with a layout manager that hides the markdown symbols.
        let storage = NSTextStorage()
        let layoutManager = MarkdownLayoutManager()
        storage.addLayoutManager(layoutManager)
        let container = NSTextContainer(size: CGSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layoutManager.addTextContainer(container)
        let textView = UITextView(frame: .zero, textContainer: container)

        textView.delegate = context.coordinator
        textView.font = LiveMarkdownStyler.bodyFont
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
        context.coordinator.attachCheckboxTap(to: textView)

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
        controller.coordinator = context.coordinator
        controller.onTextChange = { [weak coordinator = context.coordinator] newText in
            coordinator?.textDidChange(newText)
        }
        context.coordinator.textView = textView
        context.coordinator.restyle()
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        context.coordinator.parent = self
        if textView.text != text {
            textView.text = text
            context.coordinator.placeholderLabel.isHidden = !text.isEmpty
            context.coordinator.restyle()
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
    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: MarkdownTextView
        var accessoryHost: UIHostingController<AnyView>?
        let placeholderLabel = UILabel()
        weak var textView: UITextView?

        /// The markdown found in the current text.
        private(set) var document = LiveMarkdown.Document()
        /// The start of the formatted part whose symbols are shown, after deleting at its start.
        private var revealed: Int?
        /// The cursor before the latest move, to tell which way it went.
        private var lastCursor = 0
        /// Set while the text or selection changes from code, not from the user.
        var isApplying = false
        /// Set between a keystroke being accepted and the text changing: selection changes
        /// then come before the markdown is found again, so they are not checked.
        private var isTyping = false
        /// Counts keys and commands, so a deferred selection fix never undoes a newer move.
        var selectionGeneration = 0

        init(parent: MarkdownTextView) {
            self.parent = parent
        }

        func attachPlaceholder(to textView: UITextView) {
            placeholderLabel.font = LiveMarkdownStyler.bodyFont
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

        // MARK: Formatting

        /// Finds the markdown again and formats the text to match.
        func restyle() {
            guard let textView, textView.markedTextRange == nil else { return }
            let text = textView.text ?? ""
            document = LiveMarkdown.parse(text)
            if let revealed, document.element(startingAt: revealed) == nil { self.revealed = nil }
            LiveMarkdownStyler.apply(document, to: textView.textStorage, revealed: revealed)
            let layoutManager = textView.layoutManager
            let all = NSRange(location: 0, length: textView.textStorage.length)
            layoutManager.invalidateGlyphs(forCharacterRange: all, changeInLength: 0, actualCharacterRange: nil)
            layoutManager.invalidateLayout(forCharacterRange: all, actualCharacterRange: nil)
            updateTypingAttributes()
            parent.controller.update(LiveMarkdownTyping.formatState(at: textView.selectedRange, in: document))
        }

        private func updateTypingAttributes() {
            guard let textView else { return }
            textView.typingAttributes = LiveMarkdownStyler.typingAttributes(at: textView.selectedRange.location, in: textView.textStorage)
        }

        func setSelection(_ selection: NSRange) {
            guard let textView else { return }
            let length = (textView.text ?? "").utf16.count
            let location = min(max(selection.location, 0), length)
            isApplying = true
            textView.selectedRange = NSRange(location: location, length: min(selection.length, length - location))
            isApplying = false
            lastCursor = location
            selectionChanged()
        }

        func textDidChange(_ text: String) {
            placeholderLabel.isHidden = !text.isEmpty
            restyle()
            if parent.text != text {
                parent.text = text
            }
        }

        // MARK: Typing

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText: String) -> Bool {
            guard !isApplying, textView.markedTextRange == nil, let old = textView.text else { return true }
            selectionGeneration += 1

            // Typing over a selection never replaces hidden symbols at its edges.
            if range.length > 0, !replacementText.isEmpty {
                let kept = LiveMarkdownTyping.rangeSparingHiddenSymbols(range, replacement: replacementText, in: old, document: document, revealed: revealed)
                if kept != range {
                    parent.controller.apply(LiveEdit(
                        range: kept, replacement: replacementText,
                        selection: NSRange(location: kept.location + replacementText.utf16.count, length: 0)
                    ))
                    return false
                }
            }

            if replacementText == "\n" {
                guard let swiftRange = Range(range, in: old) else { return true }
                let new = old.replacingCharacters(in: swiftRange, with: "\n")
                let cursor = old.distance(from: old.startIndex, to: swiftRange.lowerBound)
                guard let edit = MarkdownEditing.continueList(old: old, new: new, cursor: cursor) else { return true }
                parent.controller.apply(edit)
                return false
            }

            let selection = textView.selectedRange
            let isDeleteKey = replacementText.isEmpty && range.length == 1 && selection.length == 0 && selection.location == range.upperBound
            guard isDeleteKey || (range.length == 0 && replacementText.utf16.count == 1) else {
                markTyping()
                return true
            }

            switch LiveMarkdownTyping.change(in: old, range: range, replacement: replacementText, document: document, revealed: revealed) {
            case .none:
                markTyping()
                return true
            case .move(let cursor):
                setSelection(NSRange(location: cursor, length: 0))
                keepSelection(NSRange(location: cursor, length: 0))
                return false
            case .reveal(let start):
                revealed = start
                restyle()
                return false
            case .edit(let edit):
                parent.controller.apply(edit)
                keepSelection(edit.selection)
                return false
            }
        }

        /// After a key the text view handled in its own way, it may put the selection back
        /// where it had it once the key is done; set ours again then.
        private func keepSelection(_ selection: NSRange) {
            let text = textView?.text
            let generation = selectionGeneration
            DispatchQueue.main.async { [weak self] in
                guard let self, let textView, generation == selectionGeneration,
                      textView.text == text, textView.selectedRange != selection
                else { return }
                setSelection(selection)
            }
        }

        private func markTyping() {
            isTyping = true
            // Should the text not change after all, don't stay in this state.
            DispatchQueue.main.async { [weak self] in self?.isTyping = false }
        }

        func textViewDidChange(_ textView: UITextView) {
            isTyping = false
            textDidChange(textView.text ?? "")
            lastCursor = textView.selectedRange.location
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            guard !isApplying, !isTyping else { return }
            let selection = textView.selectedRange
            if selection.length == 0, textView.markedTextRange == nil {
                let snapped = LiveMarkdownTyping.snappedCursor(selection.location, previous: lastCursor, document: document, revealed: revealed)
                if snapped != selection.location {
                    setSelection(NSRange(location: snapped, length: 0))
                    return
                }
            }
            lastCursor = selection.location
            selectionChanged()
        }

        /// Hides shown symbols once the cursor leaves their formatted part, and updates the bar.
        private func selectionChanged() {
            guard let textView else { return }
            let selection = textView.selectedRange
            if let revealed {
                let element = document.element(startingAt: revealed)
                if element.map({ selection.location < $0.location || selection.upperBound > $0.upperBound }) ?? true {
                    self.revealed = nil
                    restyle()
                    return
                }
            }
            updateTypingAttributes()
            parent.controller.update(LiveMarkdownTyping.formatState(at: selection, in: document))
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            if !parent.isFocused { parent.isFocused = true }
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            if revealed != nil {
                revealed = nil
                restyle()
            }
            if parent.isFocused { parent.isFocused = false }
        }

        // MARK: Links

        func textView(_ textView: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
            guard let link = document.inlines.first(where: {
                ($0.kind == .link || $0.kind == .bareLink)
                    && $0.range.location <= range.location && range.upperBound <= $0.range.upperBound
            }), let address = link.url else { return nil }

            let text = textView.text ?? ""
            let controller = parent.controller
            var actions: [UIMenuElement] = []
            if let url = URL(string: MarkdownLinks.normalizedURL(address)) {
                actions.append(UIAction(title: String(localized: "Open Link"), image: UIImage(systemName: "safari")) { _ in
                    UIApplication.shared.open(url)
                })
            }
            let offset = TextOffsets.characterRange(NSRange(location: link.content.location, length: 0), in: text).lowerBound
            actions.append(UIAction(title: String(localized: "Edit URL"), image: UIImage(systemName: "link")) { _ in
                controller.onEditLink?(offset)
            })
            return UIMenu(children: [UIMenu(options: .displayInline, children: actions)] + suggestedActions)
        }

        // MARK: Checkboxes

        func attachCheckboxTap(to textView: UITextView) {
            let tap = UITapGestureRecognizer(target: self, action: #selector(checkboxTapped(_:)))
            tap.delegate = self
            textView.addGestureRecognizer(tap)
        }

        /// The task line whose checkbox is under a point in the text view.
        private func task(at point: CGPoint) -> LiveMarkdown.Block? {
            guard let textView, let layoutManager = textView.layoutManager as? MarkdownLayoutManager else { return nil }
            let inContainer = CGPoint(x: point.x - textView.textContainerInset.left, y: point.y - textView.textContainerInset.top)
            for block in document.blocks {
                guard case .task = block.kind, block.marker.location != revealed,
                      let rect = layoutManager.symbolRect(at: block.marker.location),
                      rect.insetBy(dx: -8, dy: -4).contains(inContainer)
                else { continue }
                return block
            }
            return nil
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let textView else { return false }
            return task(at: touch.location(in: textView)) != nil
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            // The text view's own taps (which move the cursor) wait for a checkbox tap to fail.
            otherGestureRecognizer.view === textView
        }

        @objc private func checkboxTapped(_ tap: UITapGestureRecognizer) {
            guard let textView, let block = task(at: tap.location(in: textView)) else { return }
            let box = NSRange(location: block.marker.location + 3, length: 1)
            let isDone = if case .task(done: true) = block.kind { true } else { false }
            let selection = textView.selectedRange
            parent.controller.apply(LiveEdit(range: box, replacement: isDone ? " " : "x", selection: selection))
            UISelectionFeedbackGenerator().selectionChanged()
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
