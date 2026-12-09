import SwiftUI
import UIKit

/// Renders markdown text with block formatting (headings, lists, quotes, code).
struct MarkdownView: View {
    private let markdown: String
    private let document: MarkdownDocument
    private let onToggleTask: ((Int) -> Void)?
    private let onTapText: ((Int) -> Void)?

    /// - Parameters:
    ///   - onToggleTask: Called with the source line index when a task checkbox
    ///     is tapped. Without it, checkboxes are read-only.
    ///   - onTapText: Called with the character offset in `markdown` under a tap on text
    ///     (links still open). Without it, text is selectable instead.
    init(_ markdown: String, onToggleTask: ((Int) -> Void)? = nil, onTapText: ((Int) -> Void)? = nil) {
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
        BlockContext(markdown: markdown, onToggleTask: onToggleTask, onTapText: onTapText)
    }
}

/// What every block needs to render and to report taps.
@MainActor
private struct BlockContext {
    let markdown: String
    let onToggleTask: ((Int) -> Void)?
    let onTapText: ((Int) -> Void)?

    /// Inline markdown as text; tappable when the view reports taps.
    @ViewBuilder
    func text(_ blockText: String, source: MarkdownDocument.TextSource?, font: Font, uiFont: UIFont) -> some View {
        if let onTapText, let source {
            let rendered = MarkdownInline.attributedString(from: blockText, sourcePositions: true)
            TappableText(text: rendered, uiFont: uiFont) { index in
                onTapText(MarkdownSourceMap.sourceOffset(
                    renderedIndex: index, rendered: rendered, blockText: blockText, source: source, in: markdown
                ))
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

        ---
        Done.
        """)
        .padding()
    }
}
