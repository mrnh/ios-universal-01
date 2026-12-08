import Foundation

/// The result of an editing command: the new text and where the selection goes.
/// Positions are character offsets into `text`.
struct TextEdit: Equatable, Sendable {
    var text: String
    var selection: Range<Int>

    init(text: String, selection: Range<Int>) {
        self.text = text
        self.selection = selection
    }

    init(text: String, cursor: Int) {
        self.init(text: text, selection: cursor..<cursor)
    }
}

/// Text commands for writing markdown: list continuation, list and heading formatting,
/// bold and italic, and toggling task checkboxes.
///
/// Pure functions on strings, so the rules can be tested without any UI.
enum MarkdownEditing {
    enum ListKind: Sendable {
        case bullet
        case numbered
        case task
    }

    /// The list marker at the start of a line, such as `"  - "`, `"3. "` or `"- [x] "`.
    struct ListPrefix: Equatable, Sendable {
        var indent: String
        var kind: ListKind
        /// The marker character for bullets and tasks (`-`, `*` or `+`).
        var bullet: Character = "-"
        /// The number and delimiter (`.` or `)`) of a numbered item.
        var number: Int = 0
        var delimiter: Character = "."
        var isDone = false
        /// Number of characters of the line taken by indentation and marker.
        var length: Int
    }

    // MARK: - Line analysis

    static func listPrefix(of line: some StringProtocol) -> ListPrefix? {
        let chars = Array(line)
        var i = 0
        while i < chars.count, chars[i] == " " || chars[i] == "\t" { i += 1 }
        let indent = String(chars[..<i])
        guard i < chars.count else { return nil }

        if "-*+".contains(chars[i]), i + 1 < chars.count, chars[i + 1] == " " {
            let bullet = chars[i]
            if i + 4 < chars.count, chars[i + 2] == "[", " xX".contains(chars[i + 3]), chars[i + 4] == "]",
               i + 5 == chars.count || chars[i + 5] == " " {
                return ListPrefix(
                    indent: indent, kind: .task, bullet: bullet, isDone: chars[i + 3] != " ",
                    length: min(i + 6, chars.count)
                )
            }
            return ListPrefix(indent: indent, kind: .bullet, bullet: bullet, length: i + 2)
        }

        var j = i
        while j < chars.count, j - i < 9, chars[j].isASCII, chars[j].isNumber { j += 1 }
        if j > i, j + 1 < chars.count, chars[j] == "." || chars[j] == ")", chars[j + 1] == " ",
           let number = Int(String(chars[i..<j])) {
            return ListPrefix(indent: indent, kind: .numbered, number: number, delimiter: chars[j], length: j + 2)
        }
        return nil
    }

    /// Length of a heading marker such as `"## "` at the start of a line, or 0.
    static func headingPrefixLength(of line: some StringProtocol) -> Int {
        let hashes = line.prefix { $0 == "#" }.count
        guard (1...6).contains(hashes) else { return 0 }
        let rest = line.dropFirst(hashes)
        if rest.isEmpty { return hashes }
        return rest.first == " " ? hashes + 1 : 0
    }

    // MARK: - List continuation

    /// Continues a list when the user typed a line break at the end of (or inside) a list item.
    ///
    /// Compares the text before and after a change. If the change inserted exactly one
    /// line break into a list item that has content, the next line gets the same kind of
    /// marker (numbers count up, new tasks start unchecked). If the item was empty, its
    /// marker is removed instead and no line break is added, which ends the list.
    /// Returns `nil` when the change is anything else, so the text stays as typed.
    ///
    /// - Parameter cursor: The cursor position before the change, if known. Next to an
    ///   existing line break, the inserted one could be on either side; the cursor decides.
    ///   Without it, the earliest possible position is assumed.
    static func continueList(old: String, new: String, cursor: Int? = nil) -> TextEdit? {
        let oldChars = Array(old)
        let newChars = Array(new)
        guard newChars.count == oldChars.count + 1 else { return nil }

        var p = 0
        while p < oldChars.count, oldChars[p] == newChars[p] { p += 1 }
        guard newChars[p] == "\n", Array(newChars[(p + 1)...]) == Array(oldChars[p...]) else { return nil }
        // p is the last position where the break fits. All positions back over a run of
        // line breaks give the same result; pick the cursor's, or the earliest.
        var earliest = p
        while earliest > 0, oldChars[earliest - 1] == "\n" { earliest -= 1 }
        if let cursor, (earliest...p).contains(cursor) {
            p = cursor
        } else {
            p = earliest
        }

        let lineStart = (oldChars[..<p].lastIndex(of: "\n") ?? -1) + 1
        let lineEnd = oldChars[p...].firstIndex(of: "\n") ?? oldChars.count
        let line = String(oldChars[lineStart..<lineEnd])
        guard let prefix = listPrefix(of: line), p >= lineStart + prefix.length else { return nil }

        let content = line.dropFirst(prefix.length)
        if content.allSatisfy({ $0 == " " || $0 == "\t" }) {
            // Empty item: remove the marker and end the list.
            var chars = oldChars
            chars.replaceSubrange(lineStart..<lineEnd, with: [])
            return TextEdit(text: String(chars), cursor: lineStart)
        }

        let marker: String
        switch prefix.kind {
        case .bullet: marker = "\(prefix.indent)\(prefix.bullet) "
        case .task: marker = "\(prefix.indent)\(prefix.bullet) [ ] "
        case .numbered: marker = "\(prefix.indent)\(prefix.number + 1)\(prefix.delimiter) "
        }
        var chars = newChars
        chars.insert(contentsOf: marker, at: p + 1)
        return TextEdit(text: String(chars), cursor: p + 1 + marker.count)
    }

    // MARK: - Line formatting

    /// Turns the lines touched by the selection into list items of `kind`,
    /// or back into plain lines when they already are. Existing list or heading
    /// markers are replaced.
    static func toggleList(_ kind: ListKind, in text: String, selection: Range<Int>) -> TextEdit {
        let lines = touchedLines(in: text, selection: selection)
        let relevant = lines.lines.filter { lines.count == 1 || !isBlank($0) }
        let alreadyKind = !relevant.isEmpty && relevant.allSatisfy { listPrefix(of: $0)?.kind == kind }

        var number = 0
        return replaceLines(in: text, selection: selection) { line in
            guard lines.count == 1 || !isBlank(line) else { return line }
            let existing = listPrefix(of: line)
            let indent = existing?.indent ?? String(line.prefix { $0 == " " || $0 == "\t" })
            let headingLength = existing == nil ? headingPrefixLength(of: line.dropFirst(indent.count)) : 0
            let content = line.dropFirst(existing?.length ?? (indent.count + headingLength))
            if alreadyKind { return indent + content }
            number += 1
            switch kind {
            case .bullet: return "\(indent)- \(content)"
            case .numbered: return "\(indent)\(number). \(content)"
            case .task: return "\(indent)- [ ] \(content)"
            }
        }
    }

    /// Makes the lines touched by the selection headings of `level` (1 to 3),
    /// or plain text with level 0. List markers on those lines are removed.
    static func setHeading(level: Int, in text: String, selection: Range<Int>) -> TextEdit {
        let lines = touchedLines(in: text, selection: selection)
        return replaceLines(in: text, selection: selection) { line in
            guard lines.count == 1 || !isBlank(line) else { return line }
            let content: Substring
            if let prefix = listPrefix(of: line) {
                content = line.dropFirst(prefix.length)
            } else {
                content = line.dropFirst(headingPrefixLength(of: line))
            }
            return level > 0 ? String(repeating: "#", count: level) + " " + content : String(content)
        }
    }

    // MARK: - Inline formatting

    /// Wraps the selection in `marker` (for example `**` for bold), or removes the
    /// marker if the selection is already wrapped. Without a selection, inserts a pair
    /// of markers and puts the cursor between them.
    static func toggleWrap(_ marker: String, in text: String, selection: Range<Int>) -> TextEdit {
        var chars = Array(text)
        let range = clamp(selection, to: chars.count)
        let m = Array(marker)

        let before = range.lowerBound - m.count
        let after = range.upperBound + m.count
        if before >= 0, after <= chars.count,
           Array(chars[before..<range.lowerBound]) == m, Array(chars[range.upperBound..<after]) == m {
            chars.removeSubrange(range.upperBound..<after)
            chars.removeSubrange(before..<range.lowerBound)
            return TextEdit(text: String(chars), selection: before..<(range.upperBound - m.count))
        }

        chars.insert(contentsOf: m, at: range.upperBound)
        chars.insert(contentsOf: m, at: range.lowerBound)
        return TextEdit(text: String(chars), selection: (range.lowerBound + m.count)..<(range.upperBound + m.count))
    }

    // MARK: - Tasks

    /// Checks or unchecks the task item on line `lineIndex` (counted from 0).
    /// Returns the text unchanged if that line is no task item.
    static func toggleTask(atLine lineIndex: Int, in text: String) -> String {
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard lines.indices.contains(lineIndex),
              let prefix = listPrefix(of: lines[lineIndex]), prefix.kind == .task
        else { return text }

        var chars = Array(lines[lineIndex])
        let boxIndex = prefix.indent.count + 3
        chars[boxIndex] = prefix.isDone ? " " : "x"
        lines[lineIndex] = String(chars)
        return lines.joined(separator: "\n")
    }

    // MARK: - Helpers

    private static func isBlank(_ line: some StringProtocol) -> Bool {
        line.allSatisfy { $0 == " " || $0 == "\t" }
    }

    private static func clamp(_ range: Range<Int>, to count: Int) -> Range<Int> {
        let lower = min(max(range.lowerBound, 0), count)
        let upper = min(max(range.upperBound, lower), count)
        return lower..<upper
    }

    /// The lines that the selection touches, and the character range they span.
    private static func touchedLines(in text: String, selection: Range<Int>)
        -> (lines: [String], range: Range<Int>, count: Int) {
        let chars = Array(text)
        let range = clamp(selection, to: chars.count)
        let start = (chars[..<range.lowerBound].lastIndex(of: "\n") ?? -1) + 1
        // A selection ending right after a line break does not include the next line.
        let lastPosition = range.isEmpty ? range.upperBound : max(range.upperBound - 1, start)
        let end = chars[lastPosition...].firstIndex(of: "\n") ?? chars.count
        let lines = String(chars[start..<end]).split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        return (lines, start..<end, lines.count)
    }

    /// Rewrites each line touched by the selection and computes the new selection:
    /// a cursor stays at the same place in its line's content, a range covers all rewritten lines.
    private static func replaceLines(
        in text: String,
        selection: Range<Int>,
        transform: (String) -> String
    ) -> TextEdit {
        let chars = Array(text)
        let touched = touchedLines(in: text, selection: selection)
        let newLines = touched.lines.map(transform)
        let replacement = newLines.joined(separator: "\n")
        let newText = String(chars[..<touched.range.lowerBound]) + replacement + String(chars[touched.range.upperBound...])

        let range = clamp(selection, to: chars.count)
        if range.isEmpty, touched.count == 1 {
            // Keep the cursor at the same spot relative to the end of the line.
            let fromEnd = touched.range.upperBound - range.lowerBound
            let lineEnd = touched.range.lowerBound + replacement.count
            let cursor = max(touched.range.lowerBound, lineEnd - fromEnd)
            return TextEdit(text: newText, cursor: cursor)
        }
        return TextEdit(text: newText, selection: touched.range.lowerBound..<(touched.range.lowerBound + replacement.count))
    }
}
