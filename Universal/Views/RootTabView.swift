import SwiftUI

/// The app's top level: a tab bar with the notes and a placeholder tab for upcoming features.
struct RootTabView: View {
    enum AppTab: Hashable {
        case notes
        case test
    }

    @State private var selection: AppTab = .notes

    var body: some View {
        TabView(selection: $selection) {
            Tab("Notes", systemImage: "note.text", value: AppTab.notes) {
                NoteListView()
            }
            Tab("Test", systemImage: "flask", value: AppTab.test) {
                TestTabView()
            }
        }
    }
}

#Preview {
    RootTabView()
        .modelContainer(PreviewData.container())
}
