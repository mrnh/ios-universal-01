import SwiftUI

/// Markdown shortcuts shown above the keyboard while the note text is edited.
struct FormattingBar: View {
    let controller: MarkdownEditorController

    var body: some View {
        HStack(spacing: 4) {
            Menu {
                Button("Title") { heading(1) }
                Button("Heading") { heading(2) }
                Button("Subheading") { heading(3) }
                Button("Body") { heading(0) }
            } label: {
                Label("Text Style", systemImage: "textformat.size")
                    .modifier(BarItem())
            }
            .tint(.primary)
            // Menus opened near the bottom of the screen list their items in reverse
            // order by default; keep Title on top and Body at the bottom.
            .menuOrder(.fixed)

            barButton("Bulleted List", systemImage: "list.bullet") {
                MarkdownEditing.toggleList(.bullet, in: $0, selection: $1)
            }
            barButton("Numbered List", systemImage: "list.number") {
                MarkdownEditing.toggleList(.numbered, in: $0, selection: $1)
            }
            barButton("Checklist", systemImage: "checklist") {
                MarkdownEditing.toggleList(.task, in: $0, selection: $1)
            }
            barButton("Bold", systemImage: "bold") {
                MarkdownEditing.toggleWrap("**", in: $0, selection: $1)
            }
            barButton("Italic", systemImage: "italic") {
                MarkdownEditing.toggleWrap("*", in: $0, selection: $1)
            }
            Button {
                controller.requestLink()
            } label: {
                Label("Link", systemImage: "link")
                    .modifier(BarItem())
            }
            .buttonStyle(.plain)
            barButton("Table", systemImage: "tablecells") {
                MarkdownTableEditing.insertTable(in: $0, selection: $1)
            }
        }
        .padding(.horizontal, 6)
        .glassEffect(.regular.interactive(), in: .capsule)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
    }

    private func heading(_ level: Int) {
        controller.perform { MarkdownEditing.setHeading(level: level, in: $0, selection: $1) }
    }

    private func barButton(
        _ title: LocalizedStringKey,
        systemImage: String,
        command: @escaping (String, Range<Int>) -> TextEdit
    ) -> some View {
        Button {
            controller.perform(command)
        } label: {
            Label(title, systemImage: systemImage)
                .modifier(BarItem())
        }
        .buttonStyle(.plain)
    }
}

private struct BarItem: ViewModifier {
    func body(content: Content) -> some View {
        content
            .labelStyle(.iconOnly)
            .font(.body.weight(.medium))
            .foregroundStyle(.primary)
            .frame(width: 44, height: 44)
            .contentShape(.rect)
    }
}
