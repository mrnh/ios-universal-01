import SwiftUI

/// A finished workout of any cycle, from its permanent record. "Edit" corrects what was logged:
/// weight, reps and done per set, sets added or removed, comments, exercises added or removed, the
/// session note and the date. Every change is saved straight away; the workout doesn't open again.
struct FinishedWorkoutView: View {
    let store: TrainingStore
    let cycleIndex: Int
    let key: String

    @State private var editing = false
    @State private var adding = false

    var body: some View {
        if let data = store.data, data.cycles.indices.contains(cycleIndex),
           let record = data.cycles[cycleIndex].finished[key],
           let plan = data.cycles[cycleIndex].variant.plan(for: key) {
            List {
                if editing {
                    editSections(data, record)
                } else {
                    readSections(data, record)
                }
            }
            .navigationTitle(title(data, plan))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(editing ? "Done" : "Edit") { withAnimation { editing.toggle() } }
                        .fontWeight(editing ? .semibold : .regular)
                        .accessibilityIdentifier("training.workout.edit")
                }
            }
            .sheet(isPresented: $adding) {
                AddExerciseSheet(data: data, excluded: Set(record.entries.filter { $0.kind == .secondary }.map(\.exerciseId)), suggestsLastTime: false) { entry in
                    change { record in
                        record.entries.append(RecordEntry(
                            kind: .secondary, exerciseId: entry.id, name: data.exerciseName(entry.id), added: true,
                            prescription: .init(sets: entry.sets, reps: entry.reps, weight: entry.weight),
                            // The planned sets, to be ticked
                            sets: Array(repeating: LoggedSet(w: entry.weight, r: entry.reps, done: false), count: entry.sets),
                            rest: entry.rest
                        ))
                    }
                }
            }
        } else {
            ContentUnavailableView("No Workout", systemImage: "figure.strengthtraining.traditional")
        }
    }

    /// "Session 2.3", with the cycle's number for older cycles.
    private func title(_ data: TrainingData, _ plan: SessionPlan) -> String {
        cycleIndex == data.cycles.count - 1 ? plan.name : "\(plan.name) · Cycle \(cycleIndex + 1)"
    }

    private func change(_ edit: (inout SessionRecord) -> Void) {
        store.update { $0.updateRecord(cycle: cycleIndex, key: key, edit) }
    }

    // MARK: Reading

    @ViewBuilder
    private func readSections(_ data: TrainingData, _ record: SessionRecord) -> some View {
        Section {
            ForEach(Array(record.entries.enumerated()), id: \.offset) { _, entry in
                let bodyweight = data.isBodyweight(entry.exerciseId)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        if data.exercise(entry.exerciseId) != nil {
                            NavigationLink(entry.name, value: TrainingRoute.exercise(entry.exerciseId))
                                .font(.headline)
                        } else {
                            Text(entry.name).font(.headline)
                        }
                    }
                    if entry.retest == true { RetestBadge() }
                    if let p = entry.prescription {
                        Text("Planned: \(Prescription(sets: p.sets, reps: p.reps, weight: p.weight, perSet: p.perSet).text(bodyweight: bodyweight || (entry.kind == .secondary && p.weight == 0)))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    if entry.sets.isEmpty {
                        Label("No sets logged", systemImage: "xmark")
                            .font(.subheadline)
                            .foregroundStyle(.red)
                    }
                    ForEach(Array(ExerciseStats.groupSets(bodyweight ? entry.sets.map { LoggedSet(w: 0, r: $0.r, done: $0.done) } : entry.sets).enumerated()), id: \.offset) { _, group in
                        Label {
                            Text(group.count > 1 ? SetText.summary(Array(repeating: group.set, count: group.count)) : SetText.set(group.set))
                                .monospacedDigit()
                        } icon: {
                            Image(systemName: group.set.isDone ? "checkmark" : "xmark")
                                .foregroundStyle(group.set.isDone ? Color.green : Color.red)
                        }
                        .font(.subheadline)
                        .foregroundStyle(group.set.isDone ? .primary : .secondary)
                        .accessibilityValue(group.set.isDone ? "done" : "not done")
                    }
                    if let note = entry.note {
                        Text(note)
                            .font(.footnote)
                            .italic()
                    }
                }
                .padding(.vertical, 2)
            }
        } header: {
            Text(record.finishedAt.map { "Finished \(TrainingDay.text($0))" } ?? "Finished")
        }
        if let note = record.note {
            Section("Session Note") {
                Text(note)
            }
        }
    }

    // MARK: Editing

    @ViewBuilder
    private func editSections(_ data: TrainingData, _ record: SessionRecord) -> some View {
        Section {
            DatePicker(
                "Date",
                selection: Binding(
                    get: { record.finishedAt.flatMap(TrainingDay.date) ?? .now },
                    set: { date in change { $0.finishedAt = TrainingDay.iso(date) } }
                ),
                in: ...Date.now,
                displayedComponents: .date
            )
        }
        ForEach(Array(record.entries.enumerated()), id: \.offset) { index, entry in
            EditEntrySection(
                entry: entry,
                bodyweight: data.isBodyweight(entry.exerciseId),
                onChange: { edit in change { record in
                    guard record.entries.indices.contains(index) else { return }
                    edit(&record.entries[index])
                } },
                onRemove: { change { record in
                    guard record.entries.indices.contains(index) else { return }
                    record.entries.remove(at: index)
                } }
            )
        }
        Section {
            Button("Add Exercise", systemImage: "plus") { adding = true }
        }
        Section("Session Note") {
            NoteField(prompt: "Add a session note", text: record.note ?? "") { text in
                change { $0.note = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text }
            }
        }
    }
}

/// One exercise while correcting a finished workout: weight, reps and done per set, sets added or
/// removed, its comment, and removing it.
private struct EditEntrySection: View {
    let entry: RecordEntry
    let bodyweight: Bool
    let onChange: ((inout RecordEntry) -> Void) -> Void
    let onRemove: () -> Void

    @State private var confirmsRemove = false

    var body: some View {
        Section {
            if entry.retest == true {
                Text("The next cycle's 1RM was set when this workout was finished. Changes here don't affect it.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(entry.sets.indices, id: \.self) { i in
                HStack {
                    Text("Set \(i + 1)")
                    Spacer()
                    if !bodyweight {
                        NumberField(
                            label: "Set \(i + 1) weight",
                            prompt: entry.prescription.map { Weight.text($0.weight) } ?? "0",
                            value: Binding(get: { entry.sets[i].w }, set: { w in onChange { $0.sets[i].w = w } }),
                            unit: "kg"
                        )
                    }
                    NumberField(
                        label: "Set \(i + 1) reps",
                        prompt: entry.prescription.map { String($0.reps) } ?? "0",
                        value: Binding(get: { entry.sets[i].r.map(Double.init) }, set: { r in onChange { $0.sets[i].r = r.map { Int($0.rounded()) } } }),
                        unit: "reps",
                        integer: true
                    )
                    Button {
                        onChange { $0.sets[i].done = !$0.sets[i].isDone }
                    } label: {
                        Image(systemName: entry.sets[i].isDone ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(entry.sets[i].isDone ? Color.green : Color.secondary)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Set \(i + 1) done")
                    .accessibilityAddTraits(entry.sets[i].isDone ? .isSelected : [])
                }
            }
            HStack {
                Button("Remove Set", systemImage: "minus") { onChange { _ = $0.sets.popLast() } }
                    .disabled(entry.sets.isEmpty)
                Spacer()
                Button("Add Set", systemImage: "plus") {
                    onChange { entry in
                        // A new set copies the last one (or the plan), not yet done
                        let last = entry.sets.last
                        entry.sets.append(LoggedSet(w: last?.w ?? entry.prescription?.weight, r: last?.r ?? entry.prescription?.reps, done: false))
                    }
                }
                .disabled(entry.sets.count >= maxAccessorySets)
            }
            .buttonStyle(.borderless)
            NoteField(prompt: "Add a comment", text: entry.note ?? "") { text in
                onChange { $0.note = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text }
            }
            Button("Remove Exercise", role: .destructive) { confirmsRemove = true }
                .confirmationDialog("Remove \(entry.name)?", isPresented: $confirmsRemove, titleVisibility: .visible) {
                    Button("Remove", role: .destructive, action: onRemove)
                } message: {
                    Text("It is removed from this workout with all its sets.")
                }
        } header: {
            Text(entry.name)
        }
    }
}

/// A multi-line text that saves as it is typed.
struct NoteField: View {
    let prompt: String
    let text: String
    let onChange: (String) -> Void

    @State private var draft = ""

    var body: some View {
        TextField(prompt, text: $draft, axis: .vertical)
            .onAppear { draft = text }
            .onChange(of: draft) {
                if draft != text { onChange(draft) }
            }
    }
}
