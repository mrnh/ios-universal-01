import SwiftUI

/// Weight and reps of every set of an exercise at once, and adding or removing sets. Empty fields
/// stand for the plan. Nothing is saved until "Save".
struct SetsEditorSheet: View {
    let card: ExerciseCard
    let onSave: ([LoggedSet]) -> Void
    let onRemove: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var rows: [LoggedSet]

    init(card: ExerciseCard, onSave: @escaping ([LoggedSet]) -> Void, onRemove: @escaping () -> Void) {
        self.card = card
        self.onSave = onSave
        self.onRemove = onRemove
        _rows = State(initialValue: card.sets.map { LoggedSet(w: $0.w, r: $0.r, done: $0.done) })
    }

    private func hint(_ index: Int) -> PlannedSet? {
        let hints = card.hints
        if index < hints.count { return hints[index] }
        return hints.last ?? nil
    }

    var body: some View {
        NavigationStack {
            Form {
                if let prescription = card.prescription {
                    Section {
                        LabeledContent("Planned", value: prescription.text(bodyweight: card.bodyweight))
                    }
                }
                Section {
                    ForEach(rows.indices, id: \.self) { index in
                        HStack {
                            Text("Set \(index + 1)")
                            Spacer()
                            if !card.bodyweight {
                                NumberField(
                                    label: "Set \(index + 1) weight",
                                    prompt: hint(index).map { Weight.text($0.w) } ?? "0",
                                    value: Binding(get: { rows[index].w }, set: { rows[index].w = $0 }),
                                    unit: "kg"
                                )
                            }
                            NumberField(
                                label: "Set \(index + 1) reps",
                                prompt: hint(index).map { String($0.r) } ?? "0",
                                value: Binding(get: { rows[index].r.map(Double.init) }, set: { rows[index].r = $0.map { Int($0.rounded()) } }),
                                unit: "reps",
                                integer: true
                            )
                        }
                    }
                } footer: {
                    Text("Empty fields stand for the plan.")
                }
                Section {
                    Button("Add Set", systemImage: "plus") { rows.append(LoggedSet(w: nil, r: nil, done: false)) }
                        .disabled(rows.count >= maxAccessorySets)
                    Button("Remove Last Set", systemImage: "minus") { rows.removeLast() }
                        .disabled(rows.count <= 1)
                }
                if card.isExtra {
                    Section {
                        Button("Remove Exercise", role: .destructive) {
                            onRemove()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(card.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(rows)
                        dismiss()
                    }
                    .accessibilityIdentifier("training.sets.save")
                }
            }
        }
    }
}

/// A number typed in a short field, with its unit. Empty is nil.
struct NumberField: View {
    let label: String
    let prompt: String
    @Binding var value: Double?
    let unit: String
    var integer = false

    @State private var text = ""

    var body: some View {
        HStack(spacing: 4) {
            TextField(label, text: $text, prompt: Text(prompt))
                .keyboardType(integer ? .numberPad : .decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 56)
                .accessibilityIdentifier(label)
                .onChange(of: text) { value = Weight.parse(text) }
            Text(unit)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(minWidth: 28, alignment: .leading)
        }
        .onAppear { text = value.map(Weight.text) ?? "" }
    }
}

/// A comment on an exercise. Empty removes it.
struct CommentSheet: View {
    let title: String
    let onSave: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var text: String

    init(title: String, text: String, onSave: @escaping (String) -> Void) {
        self.title = title
        self.onSave = onSave
        _text = State(initialValue: text)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Comment", text: $text, axis: .vertical)
                    .lineLimit(3...10)
                    .accessibilityIdentifier("training.comment.text")
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(text)
                        dismiss()
                    }
                    .accessibilityIdentifier("training.comment.save")
                }
            }
        }
        .presentationDetents([.medium])
    }
}

/// Adds an exercise to this session only: the exercise and its sets, reps, weight and rest.
/// In an extra session it starts from what was done last time.
struct AddExerciseSheet: View {
    let store: TrainingStore
    let data: TrainingData
    let cycle: Cycle
    let plan: SessionPlan

    @Environment(\.dismiss) private var dismiss
    @State private var exerciseID: String?
    @State private var sets = 3
    @State private var reps = 10
    @State private var weight: Double?
    @State private var rest = defaultRestSeconds

    /// Every catalog exercise not already among this session's accessory work.
    private var choices: [CatalogExercise] {
        let taken = Set(data.draftSecondaries(cycle, plan))
        return data.catalog.filter { !taken.contains($0.id) }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Exercise", selection: $exerciseID) {
                    Text("Choose").tag(String?.none)
                    ForEach(choices) { exercise in
                        Text(exercise.name).tag(Optional(exercise.id))
                    }
                }
                .accessibilityIdentifier("training.add.exercise")
                .onChange(of: exerciseID) { suggest() }

                Section {
                    Stepper("Sets: \(sets)", value: $sets, in: 1...maxAccessorySets)
                    Stepper("Reps: \(reps)", value: $reps, in: 1...100)
                    if !(exerciseID.map(data.isBodyweight) ?? false) {
                        LabeledContent("Weight") {
                            WeightTextField(label: "Weight", value: $weight, identifier: "training.add.weight")
                        }
                    }
                    Picker("Rest", selection: $rest) {
                        ForEach(Array(stride(from: 15, through: 600, by: 15)), id: \.self) { seconds in
                            Text(SetText.minSec(seconds)).tag(seconds)
                        }
                    }
                } footer: {
                    Text("For this session only. A weight of 0 means bodyweight.")
                }
            }
            .navigationTitle("Add Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: add)
                        .disabled(exerciseID == nil)
                        .accessibilityIdentifier("training.add.save")
                }
            }
        }
    }

    /// An extra session starts an exercise from last time: its number of sets, and the reps and weight of the last set.
    private func suggest() {
        guard plan.unplanned, let id = exerciseID, let last = data.exerciseHistory(id).last, let top = last.sets.last else { return }
        sets = min(max(last.sets.count, 1), maxAccessorySets)
        reps = max(top.r ?? 1, 1)
        weight = top.w ?? 0
    }

    private func add() {
        guard let id = exerciseID else { return }
        let entry = GroupEntry(id: id, sets: sets, reps: reps, weight: data.isBodyweight(id) ? 0 : (weight ?? 0), rest: rest)
        store.update { $0.updateCurrentCycle { $0.addExtra(plan, entry) } }
        dismiss()
    }
}
