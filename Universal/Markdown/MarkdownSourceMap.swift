import Foundation

/// Traces a position in rendered markdown back to the markdown source, so the editor can
/// put the cursor exactly where the user tapped in the formatted preview.
enum MarkdownSourceMap {
    /// The character offset in the note's markdown for a position in a block's rendered text.
    /// - Parameters:
    ///   - renderedIndex: Character offset in `rendered`, 0 through its length.
    ///   - rendered: The block text rendered by `MarkdownInline` with source positions.
    ///   - blockText: The block's markdown text, as `MarkdownDocument` stores it.
    ///   - source: Where the lines of `blockText` start in `markdown`.
    ///   - markdown: The whole note text.
    static func sourceOffset(
        renderedIndex: Int,
        rendered: AttributedString,
        blockText: String,
        source: MarkdownDocument.TextSource,
        in markdown: String
    ) -> Int {
        let blockLines = blockText.split(separator: "\n", omittingEmptySubsequences: false)
        let offset = blockOffset(renderedIndex: renderedIndex, rendered: rendered, blockText: blockText)

        // Character offset in the block text -> line and column.
        var line = 0
        var column = 0
        for character in blockText.prefix(min(max(offset, 0), blockText.count)) {
            if character == "\n" { line += 1; column = 0 } else { column += 1 }
        }
        line = min(line, blockLines.count - 1)
        column = min(column, blockLines[line].count)

        guard line < source.lineStarts.count else { return markdown.count }
        let start = source.lineStarts[line]
        let sourceLines = markdown.split(separator: "\n", omittingEmptySubsequences: false)
        guard start.line < sourceLines.count else { return markdown.count }
        let lineOffset = sourceLines[..<start.line].reduce(0) { $0 + $1.count + 1 }
        let lineLength = sourceLines[start.line].count
        return lineOffset + min(start.column + column, lineLength)
    }

    /// Character offset in the block's markdown text for a rendered position.
    ///
    /// The parser reports a run's start as line and UTF-8 column; with whitespace preserved
    /// the whole block counts as line 1, so both are folded into one byte offset.
    private static func blockOffset(renderedIndex: Int, rendered: AttributedString, blockText: String) -> Int {
        let characterCount = rendered.characters.count
        let index = min(max(renderedIndex, 0), characterCount)
        // The end of the rendered text is the end of the block, after any closing syntax.
        guard index < characterCount else { return blockText.count }

        var runStart = 0
        var lastEnd: (rendered: Int, source: Int)?
        for run in rendered.runs {
            let length = rendered[run.range].characters.count
            if let position = run.markdownSourcePosition {
                let start = characterOffset(of: position, in: blockText)
                if index < runStart + length {
                    return start + (index - runStart)
                }
                lastEnd = (runStart + length, start + length)
            }
            runStart += length
        }
        // No source position for this run: continue from the last run that had one.
        if let lastEnd {
            return lastEnd.source + (index - lastEnd.rendered)
        }
        return index
    }

    private static func characterOffset(of position: AttributedString.MarkdownSourcePosition, in text: String) -> Int {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        let line = min(max(position.startLine - 1, 0), lines.count - 1)
        let bytesBefore = lines[..<line].reduce(0) { $0 + $1.utf8.count + 1 }
        let bytes = Array(text.utf8.prefix(bytesBefore + max(position.startColumn - 1, 0)))
        return String(decoding: bytes, as: UTF8.self).count
    }
}
