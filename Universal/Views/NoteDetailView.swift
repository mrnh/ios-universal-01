import Combine
import OSLog
import PhotosUI
import SwiftData
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Shows one note, rendered as formatted markdown, and switches to an editor for changes.
struct NoteDetailView: View {
    /// What the photo picker is for.
    private enum PickerTarget: Equatable {
        case add
        case replace(UUID)
    }

    let note: Note
    /// Called after the user confirmed deleting the note.
    let onDelete: () -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var isEditing: Bool
    @State private var isShowingPhotoPicker = false
    @State private var pickerTarget = PickerTarget.add
    @State private var pickerItems: [PhotosPickerItem] = []
    /// Index (in the stacking order) of the photo currently on top of the stack.
    @State private var topPhotoIndex = 0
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
        .photosPicker(
            isPresented: $isShowingPhotoPicker,
            selection: $pickerItems,
            maxSelectionCount: pickerTarget == .add ? 10 : 1,
            selectionBehavior: .ordered,
            matching: .images
        )
        .task(id: pickerItems) {
            await loadPickedImages()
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
            PhotoViewer(photos: note.orderedPhotos.map(\.imageData), index: $topPhotoIndex)
                .navigationTransition(.zoom(sourceID: "photo", in: photoTransition))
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
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(note.displayTitle)
                        .font(.largeTitle.bold())
                        .foregroundStyle(hasTitle ? .primary : .secondary)
                        .textSelection(.enabled)
                    Text("Edited \(note.modifiedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                photoSection
            }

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
            HStack(alignment: .top, spacing: 12) {
                TextField("Title", text: titleBinding)
                    .font(.largeTitle.bold())
                    .focused($isTitleFocused)
                    .accessibilityIdentifier("note.title")
                    .submitLabel(.next)
                    .onSubmit { isBodyFocused = true }
                    .frame(maxWidth: .infinity, alignment: .leading)

                photoSection
            }

            MarkdownTextView(
                text: bodyBinding,
                isFocused: $isBodyFocused,
                placeholder: String(localized: "Start writing. Markdown is supported."),
                controller: editorController,
                accessory: AnyView(FormattingBar(controller: editorController))
            )
        }
    }

    /// The photo stack at the top right, next to the title.
    @ViewBuilder private var photoSection: some View {
        let photos = note.orderedPhotos
        if !photos.isEmpty {
            PhotoStackView(photos: photos, topIndex: $topPhotoIndex) {
                isTitleFocused = false
                isBodyFocused = false
                isShowingFullPhoto = true
            }
            .matchedTransitionSource(id: "photo", in: photoTransition)
            .overlay {
                if isLoadingImage { loadingIndicator }
            }
            .contextMenu {
                if let photo = topPhoto {
                    photoMenu(for: photo)
                }
            }
        } else if isLoadingImage {
            loadingIndicator
                .frame(width: PhotoStackView.cardSize, height: PhotoStackView.cardSize)
                .background(.fill.tertiary, in: .rect(cornerRadius: 10))
        }
    }

    private var loadingIndicator: some View {
        ProgressView()
            .accessibilityLabel(Text("Adding photo"))
    }

    /// Long-press menu of the photo on top of the stack.
    @ViewBuilder private func photoMenu(for photo: NotePhoto) -> some View {
        if note.titlePhoto?.id == photo.id {
            Label("Title Image", systemImage: "star.fill")
        } else {
            Button("Set as Title Image", systemImage: "star") {
                note.setTitlePhoto(photo)
                topPhotoIndex = 0
                save()
            }
        }
        Divider()
        Button("Copy", systemImage: "doc.on.doc") {
            UIPasteboard.general.setData(photo.imageData, forPasteboardType: UTType.jpeg.identifier)
        }
        Button("Paste", systemImage: "doc.on.clipboard") {
            Task { await pasteImage(over: photo) }
        }
        .disabled(!hasPasteboardImage)
        Button("Replace…", systemImage: "photo.on.rectangle") {
            showPicker(for: .replace(photo.id))
        }
        Button("Add Photos…", systemImage: "photo.badge.plus") {
            showPicker(for: .add)
        }
        Divider()
        Button("Remove Photo", systemImage: "trash", role: .destructive) {
            note.removePhoto(photo)
            topPhotoIndex = min(topPhotoIndex, max(note.orderedPhotos.count - 1, 0))
            save()
        }
    }

    private var topPhoto: NotePhoto? {
        let photos = note.orderedPhotos
        guard !photos.isEmpty else { return nil }
        return photos[min(max(topPhotoIndex, 0), photos.count - 1)]
    }

    // MARK: Toolbar

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button("Add Photos", systemImage: "photo.badge.plus") {
                    showPicker(for: .add)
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

    private func showPicker(for target: PickerTarget) {
        pickerTarget = target
        isShowingPhotoPicker = true
    }

    /// Adds the picked photos, or uses the first one to replace a photo.
    private func loadPickedImages() async {
        let items = pickerItems
        guard !items.isEmpty else { return }
        isLoadingImage = true
        defer {
            isLoadingImage = false
            pickerItems = []
        }
        var failed = false
        for item in items {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    throw NoteImageProcessor.ProcessingError.unreadableImage
                }
                let image = try await NoteImageProcessor.processInBackground(data)
                try Task.checkCancellation()
                store(image)
            } catch is CancellationError {
                return
            } catch {
                Logger.notes.error("Could not add photo: \(error)")
                failed = true
            }
        }
        save()
        isShowingImageError = failed
    }

    /// Puts a processed image where the picker was opened for.
    private func store(_ image: ProcessedImage) {
        switch pickerTarget {
        case .replace(let id):
            if let photo = note.orderedPhotos.first(where: { $0.id == id }) {
                note.replacePhoto(photo, with: image)
            }
        case .add:
            let photo = note.addPhoto(image)
            // Show the newly added photo on top.
            topPhotoIndex = note.orderedPhotos.firstIndex { $0.id == photo.id } ?? 0
        }
    }

    /// Replaces a photo with the image on the clipboard.
    private func pasteImage(over photo: NotePhoto) async {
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
            let image = try await NoteImageProcessor.processInBackground(data)
            note.replacePhoto(photo, with: image)
            save()
        } catch {
            Logger.notes.error("Could not paste photo: \(error)")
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
