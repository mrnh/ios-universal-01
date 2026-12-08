import OSLog
import SwiftData
import SwiftUI

/// The overview: all notes, the most recently changed first.
struct NoteListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(NoteStore.recentFirst) private var notes: [Note]
    @State private var path: [Note] = []

    var body: some View {
        NavigationStack(path: $path) {
            List {
                ForEach(notes) { note in
                    NavigationLink(value: note) {
                        NoteRow(note: note)
                    }
                    .contextMenu {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            delete(note)
                        }
                    }
                }
                .onDelete { offsets in
                    offsets.map { notes[$0] }.forEach(delete)
                }
            }
            .overlay {
                if notes.isEmpty {
                    emptyState
                }
            }
            .navigationTitle("Notes")
            .navigationDestination(for: Note.self) { note in
                NoteDetailView(note: note) {
                    path.removeAll { $0 == note }
                    delete(note)
                }
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("New Note", systemImage: "square.and.pencil", action: createNote)
                }
            }
            .onChange(of: path) { oldPath, newPath in
                discardEmptyNotes(closed: oldPath.filter { !newPath.contains($0) })
            }
            .task {
                // Clean up new notes that were never filled in, e.g. because the app was closed.
                do {
                    try NoteStore.deleteEmptyNotes(in: modelContext)
                } catch {
                    Logger.notes.error("Could not delete empty notes: \(error)")
                }
            }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No Notes", systemImage: "note.text")
        } description: {
            Text("Notes you create appear here.")
        } actions: {
            Button("New Note", action: createNote)
                .buttonStyle(.borderedProminent)
        }
    }

    private func createNote() {
        let note = Note()
        modelContext.insert(note)
        path.append(note)
    }

    private func delete(_ note: Note) {
        modelContext.delete(note)
        save()
    }

    /// Deletes notes that were left without any content when their detail view closed.
    private func discardEmptyNotes(closed notes: [Note]) {
        for note in notes where !note.isDeleted && note.isEmpty {
            modelContext.delete(note)
        }
        save()
    }

    private func save() {
        do {
            try modelContext.save()
        } catch {
            Logger.notes.error("Could not save notes: \(error)")
        }
    }
}

#Preview("Notes") {
    NoteListView()
        .modelContainer(PreviewData.container())
}

#Preview("Empty") {
    NoteListView()
        .modelContainer(PreviewData.container(withSamples: false))
}
