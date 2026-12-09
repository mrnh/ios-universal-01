import Foundation

/// Finds the markdown syntax in a note so the editor can format it while the user types:
/// which lines are headings, lists or quotes, and where bold, italic, code and links are,
/// with the symbols that make them.
///
/// Positions are UTF-16 offsets (`NSRange`), the units `UITextView` works with.
/// Pure and fast enough to run on every keystroke.
enum LiveMarkdown {
    enum BlockKind: Equatable, Sendable {
        case paragraph
        case blank
        case heading(Int)
        case bullet
        case task(done: Bool)
        case numbered
        case quote
        case codeFence
        case code
        case table
    }

    struct Block: Equatable, Sendable {
        var kind: BlockKind
        /// The whole line, without its line break.
        var line: NSRange
        /// The syntax at the start of the line, after any indentation: `"# "`, `"- "`,
        /// `"- [ ] "`, `"1. "` or `"> "`. Empty when the line has none.
        var marker: NSRange
        /// The text after the marker.
        var content: NSRange

        /// Whether the editor hides the marker (or draws a symbol in its place).
        var hidesMarker: Bool {
            switch kind {
            case .heading, .bullet, .task, .quote: marker.length > 0
            default: false
            }
        }

        /// Whether the line holds formatted text (and not code or a table).
        var hasInlineFormatting: Bool {
            switch kind {
            case .paragraph, .heading, .bullet, .task, .numbered, .quote: true
            default: false
            }
        }
    }

    enum InlineKind: Equatable, Sendable {
        case bold
        case italic
        case boldItalic
        case strikethrough
        case code
        case link
        /// An address written out, such as `https://apple.com`. Has no symbols.
        case bareLink

        var isBold: Bool { self == .bold || self == .boldItalic }
        var isItalic: Bool { self == .italic || self == .boldItalic }
    }

    struct Inline: Equatable, Sendable {
        var kind: InlineKind
        /// The opening symbols, such as `**` or `[`.
        var open: NSRange
        /// The closing symbols, such as `**` or `](https://apple.com)`.
        var close: NSRange
        /// The address of a link.
        var url: String?

        var range: NSRange { NSRange(location: open.location, length: close.upperBound - open.location) }
        var content: NSRange { NSRange(location: open.upperBound, length: close.location - open.upperBound) }
    }

    struct Document: Equatable, Sendable {
        var blocks: [Block] = []
        var inlines: [Inline] = []

        /// The line a position is on (a position at the end of a line belongs to it).
        func block(at location: Int) -> Block? {
            blocks.first { $0.line.location <= location && location <= $0.line.upperBound }
        }

        /// Formatted text whose content holds the whole range, innermost first.
        func inlines(containing range: NSRange) -> [Inline] {
            inlines
                .filter { $0.content.location <= range.location && range.upperBound <= $0.content.upperBound }
                .sorted { $0.content.length < $1.content.length }
        }

        /// The full range of the formatted part identified by `start` (an inline's start or a
        /// block marker's start), if it still exists.
        func element(startingAt start: Int) -> NSRange? {
            if let inline = inlines.first(where: { $0.open.length > 0 && $0.range.location == start }) {
                return inline.range
            }
            if let block = blocks.first(where: { $0.hidesMarker && $0.marker.location == start }) {
                return NSRange(location: block.marker.location, length: block.line.upperBound - block.marker.location)
            }
            return nil
        }
    }

    // MARK: - Parsing

    static func parse(_ text: String) -> Document {
        let units = Array(text.utf16)
        var document = Document()

        // Split into lines.
        var lines: [NSRange] = []
        var start = 0
        for (index, unit) in units.enumerated() where unit == Unit.newline {
            lines.append(NSRange(location: start, length: index - start))
            start = index + 1
        }
        lines.append(NSRange(location: start, length: units.count - start))

        let ns = text as NSString
        var inFence = false
        for (index, line) in lines.enumerated() {
            let string = ns.substring(with: line)
            let previous = document.blocks.last?.kind
            var block = Block(kind: .paragraph, line: line, marker: NSRange(location: line.location, length: 0), content: line)
            let trimmed = string.drop { $0 == " " || $0 == "\t" }

            if inFence {
                block.kind = trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") ? .codeFence : .code
                if block.kind == .codeFence { inFence = false }
            } else if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                block.kind = .codeFence
                inFence = true
            } else if trimmed.isEmpty {
                block.kind = .blank
            } else if string.contains("|"), previous == .table
                        || (index + 1 < lines.count && MarkdownTableSyntax.alignments(in: ns.substring(with: lines[index + 1])) != nil) {
                block.kind = .table
            } else if let level = headingLevel(string) {
                block.kind = .heading(level)
                block.marker.length = level + 1
            } else if string.hasPrefix(">") {
                block.kind = .quote
                block.marker.length = string.hasPrefix("> ") ? 2 : 1
            } else if let prefix = MarkdownEditing.listPrefix(of: string) {
                // List markers are ASCII, so character counts equal UTF-16 counts.
                let indent = prefix.indent.utf16.count
                block.marker = NSRange(location: line.location + indent, length: prefix.length - indent)
                switch prefix.kind {
                case .bullet: block.kind = .bullet
                case .task: block.kind = .task(done: prefix.isDone)
                case .numbered: block.kind = .numbered
                }
            }
            block.content = NSRange(location: block.marker.upperBound, length: line.upperBound - block.marker.upperBound)
            document.blocks.append(block)

            if block.hasInlineFormatting {
                document.inlines += inlines(in: block.content, units: units, text: ns)
            }
        }
        return document
    }

    private static func headingLevel(_ line: String) -> Int? {
        let hashes = line.prefix { $0 == "#" }.count
        guard (1...6).contains(hashes), line.dropFirst(hashes).first == " " else { return nil }
        return hashes
    }

    private enum Unit {
        static let newline: UInt16 = 10
        static let backslash: UInt16 = 92
        static let backtick: UInt16 = 96
        static let star: UInt16 = 42
        static let underscore: UInt16 = 95
        static let tilde: UInt16 = 126
        static let openBracket: UInt16 = 91
        static let closeBracket: UInt16 = 93
        static let openParen: UInt16 = 40
        static let closeParen: UInt16 = 41
        static let bang: UInt16 = 33
    }

    static func isWhitespace(_ unit: UInt16) -> Bool {
        unit == 32 || unit == 9 || unit == 10 || unit == 13 || unit == 0xA0
    }

    static func isAlphanumeric(_ unit: UInt16) -> Bool {
        guard let scalar = Unicode.Scalar(unit) else { return true }
        return CharacterSet.alphanumerics.contains(scalar)
    }

    /// Code, links, written-out addresses, then bold, italic and strikethrough in one line.
    private static func inlines(in region: NSRange, units: [UInt16], text: NSString) -> [Inline] {
        guard region.length > 0 else { return [] }
        var result: [Inline] = []
        let lower = region.location, upper = region.upperBound
        // Positions that are code, link syntax or addresses: no emphasis there.
        var taken = [Bool](repeating: false, count: region.length)
        func take(_ range: NSRange) {
            for i in range.location..<range.upperBound { taken[i - lower] = true }
        }
        func isFree(_ range: NSRange) -> Bool {
            (range.location..<range.upperBound).allSatisfy { !taken[$0 - lower] }
        }

        // Code spans: a run of backticks up to the next run of the same length.
        var i = lower
        while i < upper {
            guard units[i] == Unit.backtick else { i += 1; continue }
            var n = 0
            while i + n < upper, units[i + n] == Unit.backtick { n += 1 }
            var j = i + n
            var closing: Int?
            while j < upper {
                guard units[j] == Unit.backtick else { j += 1; continue }
                var m = 0
                while j + m < upper, units[j + m] == Unit.backtick { m += 1 }
                if m == n { closing = j; break }
                j += m
            }
            if let closing {
                let inline = Inline(kind: .code, open: NSRange(location: i, length: n), close: NSRange(location: closing, length: n))
                result.append(inline)
                take(inline.range)
                i = closing + n
            } else {
                i += n
            }
        }

        // Links: [text](address)
        i = lower
        while i < upper {
            guard units[i] == Unit.openBracket, !taken[i - lower], i == lower || units[i - 1] != Unit.bang,
                  i == lower || units[i - 1] != Unit.backslash
            else { i += 1; continue }
            var j = i + 1
            while j < upper, units[j] != Unit.closeBracket, units[j] != Unit.openBracket {
                if units[j] == Unit.backslash { j += 1 }
                j += 1
            }
            guard j + 1 < upper, units[j] == Unit.closeBracket, units[j + 1] == Unit.openParen else { i += 1; continue }
            var k = j + 2
            while k < upper, units[k] != Unit.closeParen { k += 1 }
            guard k < upper, units[k] == Unit.closeParen else { i += 1; continue }
            let inline = Inline(
                kind: .link,
                open: NSRange(location: i, length: 1),
                close: NSRange(location: j, length: k + 1 - j),
                url: text.substring(with: NSRange(location: j + 2, length: k - j - 2))
                    .trimmingCharacters(in: CharacterSet(charactersIn: "<> "))
            )
            guard isFree(inline.range) else { i += 1; continue }
            result.append(inline)
            take(inline.open)
            take(inline.close)
            i = k + 1
        }

        // Written-out addresses.
        let line = text.substring(with: region)
        let lineUnits = Array(line.utf16)
        var searchStart = line.startIndex
        while let match = line.range(of: #"https?://[^\s<>|()\[\]]+"#, options: .regularExpression, range: searchStart..<line.endIndex) {
            searchStart = match.upperBound
            var range = NSRange(match, in: line)
            while range.length > 0, ".,;:!?'\"*_~".utf16.contains(lineUnits[range.upperBound - 1]) { range.length -= 1 }
            range.location += lower
            guard range.length > 0, isFree(range),
                  !result.contains(where: { $0.kind == .link && NSIntersectionRange($0.range, range).length > 0 })
            else { continue }
            result.append(Inline(
                kind: .bareLink,
                open: NSRange(location: range.location, length: 0),
                close: NSRange(location: range.upperBound, length: 0),
                url: text.substring(with: range)
            ))
            take(range)
        }

        // Bold, italic and strikethrough: runs of * _ ~ matched as openers and closers.
        struct Run { var unit: UInt16; var location: Int; var length: Int }
        var stack: [Run] = []
        // "**" left by the italic button with nothing in it yet.
        var emptyItalics: [Run] = []
        i = lower
        while i < upper {
            let unit = units[i]
            guard unit == Unit.star || unit == Unit.underscore || unit == Unit.tilde, !taken[i - lower] else {
                i += unit == Unit.backslash ? 2 : 1
                continue
            }
            var n = 0
            while i + n < upper, units[i + n] == unit, !taken[i + n - lower] { n += 1 }
            let run = Run(unit: unit, location: i, length: n)
            i += n

            // "****" is an empty pair, as typing "**" leaves it.
            if n == 4 {
                result.append(Inline(
                    kind: unit == Unit.tilde ? .strikethrough : .bold,
                    open: NSRange(location: run.location, length: 2),
                    close: NSRange(location: run.location + 2, length: 2)
                ))
                continue
            }
            guard unit == Unit.tilde ? n == 2 : n <= 3 else { continue }

            let before: UInt16? = run.location > lower ? units[run.location - 1] : nil
            let after: UInt16? = run.location + n < upper ? units[run.location + n] : nil
            let leftFlanking = after.map { !isWhitespace($0) } ?? false
            let rightFlanking = before.map { !isWhitespace($0) } ?? false
            var canOpen = leftFlanking
            var canClose = rightFlanking
            if unit == Unit.underscore {
                // snake_case words are not emphasis.
                canOpen = canOpen && !(before.map(isAlphanumeric) ?? false)
                canClose = canClose && !(after.map(isAlphanumeric) ?? false)
            }

            var remaining = n
            if canClose {
                // Close the most recent openers, innermost first; "***" can close "*" and "**".
                var closeLocation = run.location
                while remaining > 0, let index = stack.lastIndex(where: { $0.unit == unit }) {
                    var opener = stack[index]
                    let length = min(opener.length, remaining)
                    if unit == Unit.tilde, opener.length != 2 || remaining != 2 { break }
                    stack.removeSubrange((index + 1)...)
                    let kind: InlineKind = switch (unit, length) {
                    case (Unit.tilde, _): .strikethrough
                    case (_, 1): .italic
                    case (_, 2): .bold
                    default: .boldItalic
                    }
                    result.append(Inline(
                        kind: kind,
                        open: NSRange(location: opener.location + opener.length - length, length: length),
                        close: NSRange(location: closeLocation, length: length)
                    ))
                    opener.length -= length
                    if opener.length == 0 { stack.remove(at: index) } else { stack[index] = opener }
                    closeLocation += length
                    remaining -= length
                }
            }
            if remaining == n {
                if canOpen {
                    stack.append(run)
                } else if canClose, n == 2, unit != Unit.tilde {
                    emptyItalics.append(run)
                }
            }
        }
        for run in emptyItalics {
            result.append(Inline(
                kind: .italic,
                open: NSRange(location: run.location, length: 1),
                close: NSRange(location: run.location + 1, length: 1)
            ))
        }

        return result.sorted { $0.range.location < $1.range.location }
    }
}
