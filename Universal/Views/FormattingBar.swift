import SwiftUI

/// Markdown shortcuts shown above the keyboard while the note text is edited.
struct FormattingBar: View {
    let controller: MarkdownEditorController

    var body: some View {
        HStack(spacing: 4) {
            Menu {
                headingButton("Title", level: 1)
                headingButton("Heading", level: 2)
                headingButton("Subheading", level: 3)
                headingButton("Body", level: 0)
            } label: {
                Label("Text Style", systemImage: "textformat.size")
                    .modifier(BarItem(isOn: state.headingLevel > 0))
            }
            .accessibilityAddTraits(state.headingLevel > 0 ? .isSelected : [])
            .tint(.primary)
            // Menus opened near the bottom of the screen list their items in reverse
            // order by default; keep Title on top and Body at the bottom.
            .menuOrder(.fixed)

            barButton("Bulleted List", systemImage: "list.bullet", isOn: state.list == .bullet) {
                MarkdownEditing.toggleList(.bullet, in: $0, selection: $1)
            }
            barButton("Numbered List", systemImage: "list.number", isOn: state.list == .numbered) {
                MarkdownEditing.toggleList(.numbered, in: $0, selection: $1)
            }
            barButton("Checklist", systemImage: "checklist", isOn: state.list == .task) {
                MarkdownEditing.toggleList(.task, in: $0, selection: $1)
            }
            toggleButton("Bold", systemImage: "bold", isOn: state.isBold) {
                controller.toggle(bold: true)
            }
            toggleButton("Italic", systemImage: "italic", isOn: state.isItalic) {
                controller.toggle(bold: false)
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

    private var state: FormatState { controller.state }

    private func headingButton(_ title: LocalizedStringKey, level: Int) -> some View {
        Button {
            heading(level)
        } label: {
            if state.headingLevel == level {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }

    private func toggleButton(
        _ title: LocalizedStringKey,
        systemImage: String,
        isOn: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .modifier(BarItem(isOn: isOn))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func heading(_ level: Int) {
        controller.perform { MarkdownEditing.setHeading(level: level, in: $0, selection: $1) }
    }

    private func barButton(
        _ title: LocalizedStringKey,
        systemImage: String,
        isOn: Bool = false,
        command: @escaping (String, Range<Int>) -> TextEdit
    ) -> some View {
        toggleButton(title, systemImage: systemImage, isOn: isOn) {
            controller.perform(command)
        }
    }
}

private struct BarItem: ViewModifier {
    /// Whether the text at the cursor has this format: then the item is highlighted.
    var isOn = false

    func body(content: Content) -> some View {
        content
            .labelStyle(.iconOnly)
            .font(.body.weight(isOn ? .bold : .medium))
            .foregroundStyle(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .frame(width: 44, height: 44)
            .background {
                if isOn {
                    Circle()
                        .fill(.tint.opacity(0.16))
                        .frame(width: 36, height: 36)
                }
            }
            .contentShape(.rect)
            .animation(.snappy(duration: 0.15), value: isOn)
    }
}
