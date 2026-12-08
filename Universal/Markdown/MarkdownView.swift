import SwiftUI

/// Renders markdown text with block formatting (headings, lists, quotes, code).
struct MarkdownView: View {
    private let document: MarkdownDocument

    init(_ markdown: String) {
        self.document = MarkdownDocument(parsing: markdown)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(document.blocks.enumerated()), id: \.offset) { _, block in
                BlockView(block: block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }
}

private struct BlockView: View {
    let block: MarkdownDocument.Block

    var body: some View {
        switch block {
        case .heading(let level, let text):
            Text(MarkdownInline.attributedString(from: text))
                .font(Self.font(forHeadingLevel: level))
                .accessibilityAddTraits(.isHeader)
                .padding(.top, level <= 2 ? 6 : 2)

        case .paragraph(let text):
            Text(MarkdownInline.attributedString(from: text))

        case .list(let items):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    ListItemView(item: item)
                }
            }

        case .quote(let text):
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(.tint)
                    .frame(width: 3)
                Text(MarkdownInline.attributedString(from: text))
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)

        case .code(_, let text):
            ScrollView(.horizontal) {
                Text(text)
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

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            marker
                .frame(minWidth: 18, alignment: .trailing)
            Text(MarkdownInline.attributedString(from: item.text))
                .strikethrough(isDone, color: .secondary)
                .foregroundStyle(isDone ? .secondary : .primary)
        }
        .padding(.leading, CGFloat(item.level) * 20)
        .accessibilityElement(children: .combine)
    }

    private var isDone: Bool {
        if case .task(true) = item.marker { true } else { false }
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
        case .task(let isDone):
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isDone ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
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
