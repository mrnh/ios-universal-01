import OSLog
import PhotosUI
import SwiftData
import SwiftUI

/// Shows one note, rendered as formatted markdown, and switches to an editor for changes.
struct NoteDetailView: View {
    private enum Field: Hashable {
        case title
        case body
    }

    let note: Note
    /// Called after the user confirmed deleting the note.
    let onDelete: () -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var isEditing: Bool
    @State private var isShowingPhotoPicker = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var isLoadingImage = false
    @State private var isShowingImageError = false
    @State private var isConfirmingDelete = false
    @FocusState private var focusedField: Field?

    init(note: Note, onDelete: @escaping () -> Void) {
        self.note = note
        self.onDelete = onDelete
        // A new, empty note opens ready for typing; existing notes open for reading.
        _isEditing = State(initialValue: note.isEmpty)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if isEditing {
                    editor
                } else {
                    reader
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        // Presented from here rather than as a PhotosPicker inside the menu: a picker
        // placed in a menu goes away with the menu and never shows up.
        .photosPicker(isPresented: $isShowingPhotoPicker, selection: $pickerItem, matching: .images)
        .task(id: pickerItem) {
            await loadPickedImage()
        }
        .onAppear {
            if isEditing {
                focusedField = note.title.isEmpty ? .title : .body
            }
        }
        .alert("Couldn’t Add Photo", isPresented: $isShowingImageError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The selected image could not be read. Please try another one.")
        }
        .confirmationDialog("Delete this note?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete Note", role: .destructive, action: onDelete)
        } message: {
            Text("This can’t be undone.")
        }
    }

    // MARK: Modes

    private var reader: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(note.displayTitle)
                    .font(.largeTitle.bold())
                    .foregroundStyle(hasTitle ? .primary : .secondary)
                    .textSelection(.enabled)
                Text("Edited \(note.modifiedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            imageSection

            if note.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("No text yet. Tap Edit to start writing.")
                    .foregroundStyle(.secondary)
            } else {
                MarkdownView(note.body)
            }
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 16) {
            TextField("Title", text: titleBinding)
                .font(.largeTitle.bold())
                .focused($focusedField, equals: .title)
                .accessibilityIdentifier("note.title")
                .submitLabel(.next)
                .onSubmit { focusedField = .body }

            imageSection

            TextField("Start writing. Markdown is supported.", text: bodyBinding, axis: .vertical)
                .focused($focusedField, equals: .body)
                .accessibilityIdentifier("note.body")
                .frame(maxWidth: .infinity, minHeight: 200, alignment: .topLeading)
                .contentShape(.rect)
                .onTapGesture { focusedField = .body }
        }
    }

    @ViewBuilder private var imageSection: some View {
        if isLoadingImage {
            ProgressView("Adding photo…")
                .frame(maxWidth: .infinity, minHeight: 160)
                .background(.fill.tertiary, in: .rect(cornerRadius: 12))
        } else if let imageData = note.imageData {
            NoteImageView(data: imageData)
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button(
                    note.imageData == nil ? "Add Photo" : "Replace Photo",
                    systemImage: "photo.badge.plus"
                ) {
                    isShowingPhotoPicker = true
                }
                if note.imageData != nil {
                    Button("Remove Photo", systemImage: "photo.badge.minus") {
                        note.setImage(nil)
                    }
                }
                Divider()
                Button("Delete Note", systemImage: "trash", role: .destructive) {
                    isConfirmingDelete = true
                }
            } label: {
                Label("More", systemImage: "ellipsis")
            }
        }

        ToolbarItem(placement: .topBarTrailing) {
            Button(isEditing ? "Done" : "Edit") {
                setEditing(!isEditing)
            }
            .fontWeight(isEditing ? .semibold : .regular)
        }
    }

    // MARK: Actions

    private var hasTitle: Bool {
        !note.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var titleBinding: Binding<String> {
        Binding(get: { note.title }, set: { note.setTitle($0) })
    }

    private var bodyBinding: Binding<String> {
        Binding(get: { note.body }, set: { note.setBody($0) })
    }

    private func setEditing(_ editing: Bool) {
        withAnimation(.snappy) {
            isEditing = editing
        }
        if editing {
            focusedField = .body
        } else {
            focusedField = nil
            save()
        }
    }

    private func loadPickedImage() async {
        guard let item = pickerItem else { return }
        isLoadingImage = true
        defer {
            isLoadingImage = false
            pickerItem = nil
        }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                throw NoteImageProcessor.ProcessingError.unreadableImage
            }
            let image = try await NoteImageProcessor.processInBackground(data)
            try Task.checkCancellation()
            note.setImage(image)
            save()
        } catch is CancellationError {
            // The view went away; nothing to do.
        } catch {
            Logger.notes.error("Could not add photo: \(error)")
            isShowingImageError = true
        }
    }

    private func save() {
        do {
            try modelContext.save()
        } catch {
            Logger.notes.error("Could not save note: \(error)")
        }
    }
}

#Preview("Reading") {
    let container = PreviewData.container()
    let note = (try? container.mainContext.fetch(NoteStore.recentFirst))?.first ?? Note()
    return NavigationStack {
        NoteDetailView(note: note) {}
    }
    .modelContainer(container)
}

#Preview("New note") {
    let container = PreviewData.container(withSamples: false)
    let note = Note()
    container.mainContext.insert(note)
    return NavigationStack {
        NoteDetailView(note: note) {}
    }
    .modelContainer(container)
}
