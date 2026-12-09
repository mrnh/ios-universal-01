import SwiftUI
import UIKit

/// Renders markdown text with block formatting (headings, lists, quotes, code).
struct MarkdownView: View {
    private let markdown: String
    private let document: MarkdownDocument
    private let onToggleTask: ((Int) -> Void)?
    private let onTapText: ((Int) -> Void)?
    private let onTableAction: ((Int, MarkdownTableEditing.Action) -> Void)?
    private let onEditLink: ((Int) -> Void)?

    /// - Parameters:
    ///   - onToggleTask: Called with the source line index when a task checkbox
    ///     is tapped. Without it, checkboxes are read-only.
    ///   - onTapText: Called with the character offset in `markdown` under a tap on text
    ///     (links still open). Without it, text is selectable instead.
    ///   - onTableAction: Called with a table's source line and the change the user asked for
    ///     (add or delete rows and columns). Without it, tables are read-only.
    init(
        _ markdown: String,
        onToggleTask: ((Int) -> Void)? = nil,
        onTapText: ((Int) -> Void)? = nil,
        onTableAction: ((Int, MarkdownTableEditing.Action) -> Void)? = nil,
        onEditLink: ((Int) -> Void)? = nil
    ) {
        self.onEditLink = onEditLink
        self.onTableAction = onTableAction
        self.markdown = markdown
        self.document = MarkdownDocument(parsing: markdown)
        self.onToggleTask = onToggleTask
        self.onTapText = onTapText
    }

    var body: some View {
        let content = VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(document.blocks.enumerated()), id: \.offset) { index, block in
                BlockView(block: block, source: document.sources[index], context: context)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        if onTapText == nil {
            content.textSelection(.enabled)
        } else {
            content
        }
    }

    private var context: BlockContext {
        BlockContext(markdown: markdown, onToggleTask: onToggleTask, onTapText: onTapText, onTableAction: onTableAction, onEditLink: onEditLink)
    }
}

/// What every block needs to render and to report taps.
@MainActor
private struct BlockContext {
    let markdown: String
    let onToggleTask: ((Int) -> Void)?
    let onTapText: ((Int) -> Void)?
    let onTableAction: ((Int, MarkdownTableEditing.Action) -> Void)?
    /// Called with the source offset of a link's text when the user chooses "Edit URL".
    let onEditLink: ((Int) -> Void)?

    /// The source offset for a position in a block's rendered text.
    func sourceOffset(_ index: Int, rendered: AttributedString, blockText: String, source: MarkdownDocument.TextSource) -> Int {
        MarkdownSourceMap.sourceOffset(renderedIndex: index, rendered: rendered, blockText: blockText, source: source, in: markdown)
    }

    /// Inline markdown as text; tappable when the view reports taps.
    @ViewBuilder
    func text(_ blockText: String, source: MarkdownDocument.TextSource?, font: Font, uiFont: UIFont) -> some View {
        if let onTapText, let source {
            let rendered = MarkdownInline.attributedString(from: blockText, sourcePositions: true)
            TappableText(
                text: rendered,
                uiFont: uiFont,
                onEditLink: onEditLink.map { edit in
                    { index in edit(sourceOffset(index, rendered: rendered, blockText: blockText, source: source)) }
                }
            ) { index in
                onTapText(sourceOffset(index, rendered: rendered, blockText: blockText, source: source))
            }
            .font(font)
        } else {
            Text(MarkdownInline.attributedString(from: blockText))
                .font(font)
        }
    }
}

private struct BlockView: View {
    let block: MarkdownDocument.Block
    let source: MarkdownDocument.TextSource?
    let context: BlockContext

    var body: some View {
        switch block {
        case .heading(let level, let text):
            context.text(text, source: source, font: Self.font(forHeadingLevel: level), uiFont: Self.uiFont(forHeadingLevel: level))
                .accessibilityAddTraits(.isHeader)
                .padding(.top, level <= 2 ? 6 : 2)

        case .paragraph(let text):
            context.text(text, source: source, font: .body, uiFont: TextHitTester.font(.body))

        case .list(let items):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    ListItemView(item: item, context: context)
                }
            }

        case .quote(let text):
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(.tint)
                    .frame(width: 3)
                context.text(text, source: source, font: .body, uiFont: TextHitTester.font(.body))
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)

        case .code(_, let text):
            ScrollView(.horizontal) {
                Group {
                    if let onTapText = context.onTapText, let source {
                        let rendered = AttributedString(text)
                        TappableText(text: rendered, uiFont: TextHitTester.font(.callout, monospaced: true), wraps: false) { index in
                            onTapText(MarkdownSourceMap.sourceOffset(
                                renderedIndex: index, rendered: rendered, blockText: text, source: source, in: context.markdown
                            ))
                        }
                    } else {
                        Text(text)
                    }
                }
                .font(.callout.monospaced())
                .padding(12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.fill.tertiary, in: .rect(cornerRadius: 10))

        case .table(let table):
            TableBlockView(table: table, context: context)

        case .thematicBreak:
            Divider()
                .padding(.vertical, 4)
        }
    }

    private static func uiFont(forHeadingLevel level: Int) -> UIFont {
        switch level {
        case 1: TextHitTester.font(.title1, bold: true)
        case 2: TextHitTester.font(.title2, bold: true)
        case 3: TextHitTester.font(.title3, bold: true)
        default: TextHitTester.font(.headline)
        }
    }

    private static func font(forHeadingLevel level: Int) -> Font {
        switch level {
        case 1: .title.bold()
        case 2: .title2.bold()
        case 3: .title3.bold()
        default: .headline
        }
    }
}

private struct ListItemView: View {
    let item: MarkdownDocument.ListItem
    let context: BlockContext

    private var onToggleTask: ((Int) -> Void)? { context.onToggleTask }

    var body: some View {
        if let toggle {
            // Interactive task: the whole row, checkbox and text, is one button.
            Button(action: toggle) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    checkbox
                        .font(.title3)
                        .frame(minWidth: 24)
                    itemText
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 4)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.selection, trigger: isDone)
            .accessibilityLabel(Text(MarkdownInline.plainText(from: item.text)))
            .accessibilityValue(isDone ? Text("Done") : Text("Not done"))
            .accessibilityIdentifier("task.\(item.line)")
            .padding(.leading, indentation)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                marker
                    .frame(minWidth: 18, alignment: .trailing)
                context.text(item.text, source: item.source, font: .body, uiFont: TextHitTester.font(.body))
            }
            .padding(.leading, indentation)
            .accessibilityElement(children: .combine)
        }
    }

    private var indentation: CGFloat {
        CGFloat(item.level) * 20
    }

    private var itemText: some View {
        Text(MarkdownInline.attributedString(from: item.text))
            .strikethrough(isDone, color: .secondary)
            .foregroundStyle(isDone ? .secondary : .primary)
            .animation(.snappy, value: isDone)
    }

    private var toggle: (() -> Void)? {
        guard case .task = item.marker, let onToggleTask else { return nil }
        let line = item.line
        return { onToggleTask(line) }
    }

    private var isDone: Bool {
        if case .task(true) = item.marker { true } else { false }
    }

    private var checkbox: some View {
        Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(isDone ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            .contentTransition(.symbolEffect(.replace))
    }

    @ViewBuilder private var marker: some View {
        switch item.marker {
        case .bullet:
            Text(item.level == 0 ? "•" : "◦")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        case .number(let number):
            Text("\(number).")
                .monospacedDigit()
                .foregroundStyle(.secondary)
        case .task:
            checkbox
                .accessibilityLabel(isDone ? Text("Done") : Text("Not done"))
        }
    }
}

/// A table in a grid. Long-press a cell to delete its row or column; the "+" buttons
/// on the right and at the bottom add a column or a row.
private struct TableBlockView: View {
    let table: MarkdownDocument.Table
    let context: BlockContext

    private var isEditable: Bool { context.onTableAction != nil }
    private static let addButtonSize: CGFloat = 28
    private static let spacing: CGFloat = 6

    var body: some View {
        ScrollView(.horizontal) {
            VStack(alignment: .leading, spacing: Self.spacing) {
                HStack(spacing: Self.spacing) {
                    grid
                    if isEditable {
                        addButton("Add Column", identifier: "table.addColumn") { perform(.addColumn) }
                            .frame(width: Self.addButtonSize)
                            .frame(maxHeight: .infinity)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)

                if isEditable {
                    addButton("Add Row", identifier: "table.addRow") { perform(.addRow) }
                        .frame(height: Self.addButtonSize)
                        .frame(maxWidth: .infinity)
                        .padding(.trailing, Self.addButtonSize + Self.spacing)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }

    /// Cell padding and the limits for a column's width. Longer text wraps.
    private static let cellPadding = EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10)
    private static let minColumnWidth: CGFloat = 72
    private static let maxColumnWidth: CGFloat = 220

    /// Rows of cells with a fixed width per column: as wide as the column's widest
    /// content, within the limits. (A `Grid` with stretching cells would give every
    /// column the same width, so one long cell would widen them all.)
    private var grid: some View {
        let widths = columnWidths
        return VStack(spacing: 0) {
            row(table.header, index: 0, widths: widths)
                .background(.fill.tertiary)
            ForEach(Array(table.rows.enumerated()), id: \.offset) { index, cells in
                row(cells, index: index + 1, widths: widths)
            }
        }
        .clipShape(.rect(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8).strokeBorder(.separator)
        }
    }

    private func row(_ cells: [MarkdownDocument.Table.Cell], index: Int, widths: [CGFloat]) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(cells.enumerated()), id: \.offset) { column, cell in
                cellView(cell, row: index, column: column)
                    .frame(width: widths[min(column, widths.count - 1)])
            }
        }
        // Every cell in a row as tall as the tallest one.
        .fixedSize(horizontal: false, vertical: true)
    }

    private var columnWidths: [CGFloat] {
        let padding = Self.cellPadding.leading + Self.cellPadding.trailing
        return table.header.indices.map { column in
            let cells = [(table.header[column], true)] + table.rows.map { ($0[column], false) }
            let widest = cells.map { cell, isHeader in
                TextHitTester.idealWidth(
                    of: MarkdownInline.attributedString(from: cell.text),
                    font: TextHitTester.font(.body, bold: isHeader)
                )
            }.max() ?? 0
            return min(max(widest + padding, Self.minColumnWidth), Self.maxColumnWidth)
        }
    }

    private func cellView(_ cell: MarkdownDocument.Table.Cell, row: Int, column: Int) -> some View {
        let isHeader = row == 0
        let alignment = alignment(of: column)
        return Group {
            if let onTapText = context.onTapText {
                let rendered = MarkdownInline.attributedString(from: cell.text, sourcePositions: true)
                TappableText(text: rendered, uiFont: TextHitTester.font(.body, bold: isHeader)) { index in
                    onTapText(MarkdownSourceMap.sourceOffset(
                        renderedIndex: index, rendered: rendered, blockText: cell.text, source: cell.source, in: context.markdown
                    ))
                }
            } else {
                Text(MarkdownInline.attributedString(from: cell.text))
            }
        }
        .font(isHeader ? .body.bold() : .body)
        .multilineTextAlignment(textAlignment(of: column))
        .padding(Self.cellPadding)
        .frame(maxWidth: .infinity, minHeight: 40, maxHeight: .infinity, alignment: alignment)
        .border(.separator, width: 0.5)
        .contentShape(.rect)
        .onTapGesture {
            // Empty space in a cell edits at the end of the cell's text.
            guard let onTapText = context.onTapText, let start = cell.source.lineStarts.first else { return }
            onTapText(MarkdownSourceMap.sourceOffset(
                renderedIndex: cell.text.count, rendered: AttributedString(cell.text), blockText: cell.text,
                source: .init(lineStarts: [start]), in: context.markdown
            ))
        }
        .contextMenu {
            if let onEditLink = context.onEditLink {
                let rendered = MarkdownInline.attributedString(from: cell.text, sourcePositions: true)
                TappableText.editLinkButtons(TappableText.links(in: rendered)) { index in
                    onEditLink(context.sourceOffset(index, rendered: rendered, blockText: cell.text, source: cell.source))
                }
            }
            if isEditable {
                Button("Delete Row", systemImage: "minus.rectangle", role: .destructive) { perform(.deleteRow(row)) }
                Button("Delete Column", systemImage: "minus.rectangle.portrait", role: .destructive) { perform(.deleteColumn(column)) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(cell.text.isEmpty ? Text("Empty cell") : Text(MarkdownInline.plainText(from: cell.text)))
        .accessibilityAddTraits(isHeader ? [.isHeader, .isStaticText] : .isStaticText)
        .accessibilityIdentifier("table.cell.\(row).\(column)")
    }

    private func textAlignment(of column: Int) -> TextAlignment {
        switch table.alignments.indices.contains(column) ? table.alignments[column] : .leading {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }

    /// Cell content sits at the top, so short cells line up with the first line of wrapped ones.
    private func alignment(of column: Int) -> Alignment {
        switch table.alignments.indices.contains(column) ? table.alignments[column] : .leading {
        case .leading: .topLeading
        case .center: .top
        case .trailing: .topTrailing
        }
    }

    private func addButton(_ title: LocalizedStringKey, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.fill.quaternary, in: .rect(cornerRadius: 6))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityIdentifier(identifier)
    }

    private func perform(_ action: MarkdownTableEditing.Action) {
        context.onTableAction?(table.line, action)
    }
}

#Preview {
    ScrollView {
        MarkdownView("""
        # Shopping
        Things to get **this week**, see [the list](https://example.com).

        - Apples
        - Bread
          - Whole grain
        - [x] Milk
        - [ ] Coffee

        1. First
        2. Second

        > Remember the *reusable* bags.

        ```
        let total = 42
        ```

        | Item | Price |
        | --- | --: |
        | Tea | 3 |

        ---
        Done.
        """)
        .padding()
    }
}
