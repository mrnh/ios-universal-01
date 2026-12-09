import SwiftUI

/// Asks for a link's web address and the text to show for it.
struct LinkEditorSheet: View {
    enum Mode {
        case add
        case edit
    }

    let mode: Mode
    let onSave: (_ url: String, _ text: String) -> Void
    /// Offered when editing: turns the link back into plain text.
    let onRemove: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var url: String
    @State private var text: String
    @FocusState private var focusedField: Field?

    private enum Field {
        case url, text
    }

    init(mode: Mode, url: String, text: String, onSave: @escaping (String, String) -> Void, onRemove: (() -> Void)? = nil) {
        self.mode = mode
        self.onSave = onSave
        self.onRemove = onRemove
        _url = State(initialValue: url)
        _text = State(initialValue: text)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("URL", text: $url, prompt: Text("example.com"))
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focusedField, equals: .url)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .text }
                        .accessibilityIdentifier("link.url")
                    TextField("Text to show", text: $text, prompt: Text("Text to show (optional)"))
                        .focused($focusedField, equals: .text)
                        .submitLabel(.done)
                        .onSubmit(save)
                        .accessibilityIdentifier("link.text")
                } footer: {
                    Text("Without text, the address itself is shown.")
                }

                if let onRemove {
                    Section {
                        Button("Remove Link", role: .destructive) {
                            onRemove()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(mode == .add ? "Add Link" : "Edit Link")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(mode == .add ? "Add" : "Save", action: save)
                        .disabled(!canSave)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear {
            focusedField = url.isEmpty ? .url : .text
        }
    }

    private var canSave: Bool {
        !url.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func save() {
        guard canSave else { return }
        onSave(url, text)
        dismiss()
    }
}
