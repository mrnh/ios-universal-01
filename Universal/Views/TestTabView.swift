import SwiftUI

/// A placeholder tab. It only shows that it is the active tab until real content arrives.
struct TestTabView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label("Test", systemImage: "flask.fill")
            } description: {
                Text("This tab is a placeholder for upcoming features.")
            }
            .accessibilityIdentifier("test.placeholder")
            .navigationTitle("Test")
        }
    }
}

#Preview {
    TestTabView()
}
