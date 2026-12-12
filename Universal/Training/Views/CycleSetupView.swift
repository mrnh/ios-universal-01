import SwiftUI

/// Starting a cycle, step 1: choose a program. Used for the first start and for every later cycle.
struct CycleSetupView: View {
    let store: TrainingStore
    let mode: CycleSetupMode
    /// Called once the cycle has started (closes the sheet of a later cycle).
    let onDone: () -> Void

    @State private var programID: String
    @State private var info: TrainingProgram?
    @State private var showsDetails = false
    @State private var importing = false
    @State private var importError: String?

    init(store: TrainingStore, mode: CycleSetupMode, onDone: @escaping () -> Void) {
        self.store = store
        self.mode = mode
        self.onDone = onDone
        _programID = State(initialValue: TrainingProgram.byID(store.data?.currentCycle?.program).id)
    }

    var body: some View {
        List {
            Section {
                ForEach(TrainingProgram.all) { program in
                    ProgramRow(program: program, isSelected: program.id == programID) {
                        programID = program.id
                    } onInfo: {
                        info = program
                    }
                }
            } header: {
                Text(mode == .first ? "Choose your program." : "Choose the program for the new cycle. The current cycle stays in your history.")
                    .textCase(nil)
            }

            if mode == .first {
                Section {
                    Button("Import Backup…") { importing = true }
                        .accessibilityIdentifier("training.setup.import")
                } footer: {
                    Text("Already training with the web app? Import its exported backup to carry on with your cycle.")
                }
            }
        }
        .navigationTitle("New Training Cycle")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Next") { showsDetails = true }
                    .accessibilityIdentifier("training.setup.next")
            }
        }
        .navigationDestination(isPresented: $showsDetails) {
            CycleDetailsView(store: store, mode: mode, program: TrainingProgram.byID(programID), onDone: onDone)
        }
        .sheet(item: $info) { program in
            ProgramInfoSheet(program: program)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .data]) { result in
            importError = importTrainingBackup(result, into: store)
        }
        .alert("Couldn't Import Backup", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError ?? "")
        }
    }
}

/// A program to choose: its name and size, a checkmark when chosen, and an info button.
private struct ProgramRow: View {
    let program: TrainingProgram
    let isSelected: Bool
    let onSelect: () -> Void
    let onInfo: () -> Void

    var body: some View {
        HStack {
            Button(action: onSelect) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(program.name)
                            .foregroundStyle(.primary)
                        Text(program.facts.joined(separator: " · "))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark")
                            .fontWeight(.semibold)
                            .foregroundStyle(.tint)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier("training.program.\(program.id)")

            Button("About \(program.name)", systemImage: "info.circle", action: onInfo)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
        }
    }
}

/// A program's description.
struct ProgramInfoSheet: View {
    let program: TrainingProgram
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(program.facts.joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    ForEach(program.description, id: \.self) { paragraph in
                        Text(paragraph)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle(program.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

extension TrainingProgram: Equatable, Hashable {
    static func == (lhs: TrainingProgram, rhs: TrainingProgram) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}
