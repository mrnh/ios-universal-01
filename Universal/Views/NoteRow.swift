import SwiftData
import SwiftUI
import UIKit

/// One note in the overview: title, date, a preview of the text and the image thumbnail.
struct NoteRow: View {
    let note: Note

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(note.displayTitle)
                    .font(.headline)
                    .foregroundStyle(hasTitle ? .primary : .secondary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(NoteDateLabel.text(for: note.modifiedAt))
                    Text(preview)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            if let thumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 48, height: 48)
                    .clipShape(.rect(cornerRadius: 8))
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityHint(thumbnail == nil ? Text("") : Text("Has a photo"))
    }

    private var hasTitle: Bool {
        !note.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var preview: String {
        let text = MarkdownDocument.previewText(for: note.body, maxLength: 120)
        return text.isEmpty ? String(localized: "No additional text") : text
    }

    private var thumbnail: UIImage? {
        note.thumbnailData.flatMap(UIImage.init(data:))
    }
}

#Preview {
    let container = PreviewData.container()
    let notes = (try? container.mainContext.fetch(NoteStore.recentFirst)) ?? []
    return List(notes) { NoteRow(note: $0) }
        .modelContainer(container)
}
