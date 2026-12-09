import Foundation

/// A change to the text in UTF-16 offsets: replace `range` with `replacement`, then select `selection`.
struct LiveEdit: Equatable, Sendable {
    var range: NSRange
    var replacement: String
    var selection: NSRange
}

/// The formatting at the cursor, shown by the formatting bar.
struct FormatState: Equatable, Sendable {
    var isBold = false
    var isItalic = false
    var isStrikethrough = false
    /// 1–3 for Title, Heading, Subheading; 0 for body text.
    var headingLevel = 0
    var list: MarkdownEditing.ListKind?
}

/// How typing behaves while markdown symbols are hidden: closing symbols added for the
/// user, deleting at the start of formatted text showing its symbols, and the cursor kept
/// out of hidden symbols.
///
/// Pure functions on text and its `LiveMarkdown.Document`, in UTF-16 offsets.
enum LiveMarkdownTyping {
    enum Action: Equatable, Sendable {
        /// Let the text view make the change.
        case none
        case edit(LiveEdit)
        /// Move the cursor instead of typing (over a closing symbol).
        case move(Int)
        /// Show the symbols of the formatted part starting here, and delete nothing.
        case reveal(Int)
    }

    private static let star: UInt16 = 42
    private static let underscore: UInt16 = 95
    private static let tilde: UInt16 = 126
    private static let backtick: UInt16 = 96

    /// What to do when the user types `replacement` over `range` (a single character, or
    /// an empty replacement for the delete key at a cursor at `range.upperBound`).
    /// `revealed` is the start of the formatted part whose symbols are shown.
    static func change(
        in text: String,
        range: NSRange,
        replacement: String,
        document: LiveMarkdown.Document,
        revealed: Int?
    ) -> Action {
        let units = Array(text.utf16)
        if replacement.isEmpty, range.length == 1 {
            return deleteBackward(at: range.location, units: units, document: document, revealed: revealed)
        }
        guard range.length == 0, replacement.utf16.count == 1, let typed = replacement.utf16.first else { return .none }
        let cursor = range.location
        guard let block = document.block(at: cursor), block.hasInlineFormatting else { return .none }

        let markers: Set<UInt16> = [star, underscore, tilde, backtick]
        let isMarkerSymbol = { (position: Int) in
            document.inlines.contains {
                NSLocationInRange(position, $0.open) || NSLocationInRange(position, $0.close)
            }
        }
        let atWordEnd = cursor == units.count || LiveMarkdown.isWhitespace(units[cursor])
            || ")]}.,;:!?".utf16.contains(units[cursor])

        // Typing a closing symbol that is already there moves over it.
        if markers.contains(typed), cursor < units.count, units[cursor] == typed,
           document.inlines.contains(where: { $0.close.length > 0 && $0.close.location <= cursor && cursor < $0.close.upperBound }) {
            return .move(cursor + 1)
        }

        // "**" and "~~": add the closing pair after the cursor.
        if typed == star || typed == tilde || typed == underscore,
           cursor >= 1, units[cursor - 1] == typed,
           cursor < 2 || units[cursor - 2] != typed,
           !isMarkerSymbol(cursor - 1),
           atWordEnd,
           typed != underscore || cursor < 2 || !LiveMarkdown.isAlphanumeric(units[cursor - 2]) {
            let pair = String(repeating: replacement, count: 2)
            return .edit(LiveEdit(
                range: NSRange(location: cursor, length: 0),
                replacement: replacement + pair,
                selection: NSRange(location: cursor + 1, length: 0)
            ))
        }

        // A lone "*", "_" or "`" followed by a letter opens italic or code: close it.
        if !markers.contains(typed), !LiveMarkdown.isWhitespace(typed), cursor >= 1 {
            let symbol = units[cursor - 1]
            let before: UInt16? = cursor >= 2 ? units[cursor - 2] : nil
            let isLone = before != symbol && !isMarkerSymbol(cursor - 1)
            let opens = switch symbol {
            case star, underscore: before.map { LiveMarkdown.isWhitespace($0) || "([{\"'".utf16.contains($0) } ?? true
            case backtick: true
            default: false
            }
            // A "*" at the start of a list line is the list marker, not emphasis.
            let isListMarker = symbol == star && cursor - 1 == block.marker.location && block.marker.length > 0
            if isLone, opens, atWordEnd, !isListMarker {
                let closing = String(utf16CodeUnits: [symbol], count: 1)
                return .edit(LiveEdit(
                    range: NSRange(location: cursor, length: 0),
                    replacement: replacement + closing,
                    selection: NSRange(location: cursor + 1, length: 0)
                ))
            }
        }
        return .none
    }

    private static func deleteBackward(
        at index: Int,
        units: [UInt16],
        document: LiveMarkdown.Document,
        revealed: Int?
    ) -> Action {
        let cursor = index + 1
        for inline in document.inlines where inline.open.length > 0 && inline.range.location != revealed {
            // An empty pair goes away as a whole.
            if inline.content.length == 0, inline.content.location == cursor {
                return .edit(LiveEdit(range: inline.range, replacement: "", selection: NSRange(location: inline.range.location, length: 0)))
            }
            // At the start of formatted text: show its symbols, delete nothing yet.
            if NSLocationInRange(index, inline.open), inline.content.location == cursor {
                return .reveal(inline.range.location)
            }
            // Right after formatted text: delete its last character, not the hidden symbol.
            if inline.close.length > 0, NSLocationInRange(index, inline.close), cursor == inline.close.upperBound {
                let last = NSRange(location: inline.close.location - 1, length: 1)
                return .edit(LiveEdit(range: last, replacement: "", selection: NSRange(location: last.location, length: 0)))
            }
        }
        for block in document.blocks where block.hidesMarker && block.marker.location != revealed {
            if NSLocationInRange(index, block.marker), block.content.location == cursor {
                return .reveal(block.marker.location)
            }
        }
        return .none
    }

    /// Keeps the cursor out of hidden symbols: moving into one jumps over it in the
    /// direction of travel, and the start of a line goes after a hidden line marker.
    static func snappedCursor(_ position: Int, previous: Int, document: LiveMarkdown.Document, revealed: Int?) -> Int {
        if let block = document.block(at: position), block.hidesMarker, block.marker.location != revealed,
           block.marker.location <= position, position < block.marker.upperBound {
            return block.marker.upperBound
        }
        for inline in document.inlines where inline.open.length > 0 && inline.range.location != revealed {
            for symbols in [inline.open, inline.close] where symbols.location < position && position < symbols.upperBound {
                return position >= previous ? symbols.upperBound : symbols.location
            }
        }
        return position
    }

    /// A word replacement's range without the hidden symbols at its edges, unless the
    /// replacement itself starts or ends with them.
    static func rangeSparingHiddenSymbols(
        _ range: NSRange, replacement: String, in text: String, document: LiveMarkdown.Document, revealed: Int?
    ) -> NSRange {
        guard range.length > 0 else { return range }
        var hidden = IndexSet()
        for inline in document.inlines where inline.open.length > 0 && inline.range.location != revealed {
            hidden.insert(integersIn: inline.open.location..<inline.open.upperBound)
            hidden.insert(integersIn: inline.close.location..<inline.close.upperBound)
        }
        for block in document.blocks where block.hidesMarker && block.marker.location != revealed {
            hidden.insert(integersIn: block.marker.location..<block.marker.upperBound)
        }
        let units = Array(text.utf16)
        let new = Array(replacement.utf16)
        var lower = range.location, upper = range.upperBound
        var trailing = 0
        while upper > lower, hidden.contains(upper - 1),
              !(new.count > trailing && new[new.count - 1 - trailing] == units[upper - 1]) {
            upper -= 1
            trailing += 1
        }
        var leading = 0
        while lower < upper, hidden.contains(lower),
              !(new.count > leading && new[leading] == units[lower]) {
            lower += 1
            leading += 1
        }
        return NSRange(location: lower, length: upper - lower)
    }

    /// The formatting at the cursor or selection.
    static func formatState(at selection: NSRange, in document: LiveMarkdown.Document) -> FormatState {
        var state = FormatState()
        for inline in document.inlines(containing: selection) {
            state.isBold = state.isBold || inline.kind.isBold
            state.isItalic = state.isItalic || inline.kind.isItalic
            state.isStrikethrough = state.isStrikethrough || inline.kind == .strikethrough
        }
        if let block = document.block(at: selection.location) {
            switch block.kind {
            case .heading(let level): state.headingLevel = level
            case .bullet: state.list = .bullet
            case .task: state.list = .task
            case .numbered: state.list = .numbered
            default: break
            }
        }
        return state
    }

    /// Bold or italic from the formatting bar. In formatted text it removes the format,
    /// except at the end of the text while typing, where it steps out so typing goes on
    /// unformatted. Elsewhere it formats the selection, or starts formatting at the cursor.
    static func toggle(bold: Bool, in text: String, selection: NSRange, document: LiveMarkdown.Document) -> LiveEdit {
        let ns = text as NSString
        let symbol = bold ? "**" : "*"
        let matches = document.inlines(containing: selection).first {
            bold ? $0.kind.isBold : $0.kind.isItalic
        }
        guard let inline = matches else {
            let selected = ns.substring(with: selection)
            return LiveEdit(
                range: selection,
                replacement: symbol + selected + symbol,
                selection: NSRange(location: selection.location + symbol.utf16.count, length: selection.length)
            )
        }
        if inline.content.length == 0 {
            return LiveEdit(range: inline.range, replacement: "", selection: NSRange(location: inline.range.location, length: 0))
        }
        if selection.length == 0, selection.location == inline.content.upperBound {
            return LiveEdit(
                range: NSRange(location: selection.location, length: 0),
                replacement: "",
                selection: NSRange(location: inline.range.upperBound, length: 0)
            )
        }
        // Remove this format's symbols; with bold and italic together the other stays.
        let removed = inline.kind == .boldItalic ? symbol.utf16.count : inline.open.length
        let keptSymbol = String(repeating: "*", count: inline.open.length - removed)
        let content = ns.substring(with: inline.content)
        return LiveEdit(
            range: inline.range,
            replacement: keptSymbol + content + keptSymbol,
            selection: NSRange(location: selection.location - removed, length: selection.length)
        )
    }
}
