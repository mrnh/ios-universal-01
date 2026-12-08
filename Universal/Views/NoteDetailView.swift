import Combine
import OSLog
import PhotosUI
import SwiftData
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Shows one note, rendered as formatted markdown, and switches to an editor for changes.
struct NoteDetailView: View {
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
    @State private var isBodyFocused = false
    @State private var isShowingFullPhoto = false
    @Namespace private var photoTransition
    @State private var editorController = MarkdownEditorController()
    @State private var hasPasteboardImage = UIPasteboard.general.hasImages
    @FocusState private var isTitleFocused: Bool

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
                if note.title.isEmpty { isTitleFocused = true } else { isBodyFocused = true }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in
            hasPasteboardImage = UIPasteboard.general.hasImages
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            // Another app may have copied something in the meantime.
            hasPasteboardImage = UIPasteboard.general.hasImages
        }
        .fullScreenCover(isPresented: $isShowingFullPhoto) {
            if let imageData = note.imageData {
                PhotoViewer(data: imageData)
                    .navigationTransition(.zoom(sourceID: "photo", in: photoTransition))
            }
        }
        .alert("Couldn’t Add Photo", isPresented: $isShowingImageError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The image could not be read. Please try another one.")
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
                MarkdownView(note.body) { line in
                    note.setBody(MarkdownEditing.toggleTask(atLine: line, in: note.body))
                    save()
                }
            }
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 16) {
            TextField("Title", text: titleBinding)
                .font(.largeTitle.bold())
                .focused($isTitleFocused)
                .accessibilityIdentifier("note.title")
                .submitLabel(.next)
                .onSubmit { isBodyFocused = true }

            imageSection

            MarkdownTextView(
                text: bodyBinding,
                isFocused: $isBodyFocused,
                placeholder: String(localized: "Start writing. Markdown is supported."),
                controller: editorController,
                accessory: AnyView(FormattingBar(controller: editorController))
            )
        }
    }

    @ViewBuilder private var imageSection: some View {
        if isLoadingImage {
            ProgressView()
                .frame(width: 140, height: 140)
                .background(.fill.tertiary, in: .rect(cornerRadius: 10))
                .accessibilityLabel(Text("Adding photo"))
        } else if let imageData = note.imageData {
            Button {
                isTitleFocused = false
                isBodyFocused = false
                isShowingFullPhoto = true
            } label: {
                // Clipped before framing, so the corners follow the photo, not the frame.
                NoteImageView(data: imageData)
                    .clipShape(.rect(cornerRadius: 10))
                    .matchedTransitionSource(id: "photo", in: photoTransition)
                    .frame(maxWidth: 200, maxHeight: 140, alignment: .leading)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Photo"))
            .accessibilityHint(Text("Opens the photo in full screen"))
            .accessibilityIdentifier("note.photo")
            .contextMenu {
                    Button("Copy", systemImage: "doc.on.doc") {
                        UIPasteboard.general.setData(imageData, forPasteboardType: UTType.jpeg.identifier)
                    }
                    Button("Paste", systemImage: "doc.on.clipboard") {
                        Task { await pasteImage() }
                    }
                    .disabled(!hasPasteboardImage)
                    Button("Replace…", systemImage: "photo.on.rectangle") {
                        isShowingPhotoPicker = true
                    }
                }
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
            isBodyFocused = true
        } else {
            isTitleFocused = false
            isBodyFocused = false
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
            try await setImage(from: data)
        } catch is CancellationError {
            // The view went away; nothing to do.
        } catch {
            Logger.notes.error("Could not add photo: \(error)")
            isShowingImageError = true
        }
    }

    /// Replaces the photo with the image on the clipboard.
    private func pasteImage() async {
        let pasteboard = UIPasteboard.general
        // Ask for a single representation: each read may show the system's paste prompt.
        let type = [UTType.heic, .jpeg, .png, .image]
            .map(\.identifier)
            .first { pasteboard.contains(pasteboardTypes: [$0]) }
        let data = type.flatMap { pasteboard.data(forPasteboardType: $0) } ?? pasteboard.image?.pngData()
        guard let data else {
            isShowingImageError = true
            return
        }
        isLoadingImage = true
        defer { isLoadingImage = false }
        do {
            try await setImage(from: data)
        } catch {
            Logger.notes.error("Could not paste photo: \(error)")
            isShowingImageError = true
        }
    }

    private func setImage(from data: Data) async throws {
        let image = try await NoteImageProcessor.processInBackground(data)
        try Task.checkCancellation()
        note.setImage(image)
        save()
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
