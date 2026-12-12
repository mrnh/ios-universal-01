import SwiftUI

/// Training settings: the current cycle (program, dates, main lifts, accessory work, aborting it)
/// and the exercise catalog.
struct TrainingSettingsView: View {
    let store: TrainingStore

    @State private var editingLifts = false
    @State private var confirmsAbort = false

    var body: some View {
        if let data = store.data, let cycle = data.currentCycle {
            let variant = cycle.variant
            let progress = cycle.progress
            List {
                Section {
                    LabeledContent("Program", value: variant.name)
                    LabeledContent("Dates", value: "\(TrainingDay.text(cycle.startDate)) – \(TrainingDay.text(cycle.endDate))")
                    LabeledContent("Plan", value: "\(variant.weekCount) weeks · \(variant.sessionsPerWeekText) sessions a week")
                    LabeledContent("Sessions done", value: "\(progress.done) of \(progress.total)")
                    if let aborted = cycle.abortedAt {
                        LabeledContent("Aborted", value: TrainingDay.text(aborted))
                    }
                    if !cycle.hasStarted {
                        DatePicker(
                            "Start date",
                            selection: Binding(
                                get: { TrainingDay.date(cycle.startDate) ?? .now },
                                set: { date in store.update { $0.setStartDate(TrainingDay.iso(date)) } }
                            ),
                            displayedComponents: .date
                        )
                    }
                } header: {
                    Text("Current Cycle")
                }

                Section {
                    ForEach(cycle.primaries.compactMap { $0 }, id: \.self) { id in
                        LabeledContent(data.exerciseName(id)) {
                            Text(liftText(cycle, variant, id))
                                .monospacedDigit()
                        }
                    }
                    if !cycle.hasStarted {
                        Button("Edit Main Lifts…") { editingLifts = true }
                            .accessibilityIdentifier("training.settings.editLifts")
                    }
                } header: {
                    Text("Main Lifts")
                } footer: {
                    Text(cycle.hasStarted
                         ? "Main lifts and 1RMs are fixed once the first session has started."
                         : (variant.program.usesTrainingMax ? "1RM → training max." : variant.retest(slot: 0) != nil ? "1RM → goal (the re-test single)." : ""))
                }

                Section {
                    NavigationLink("Accessory Work", value: TrainingRoute.groups)
                        .accessibilityIdentifier("training.settings.groups")
                    NavigationLink("Exercise Catalog", value: TrainingRoute.catalog)
                        .accessibilityIdentifier("training.settings.catalog")
                }

                if !cycle.isAborted {
                    Section {
                        Button("Abort Cycle", role: .destructive) { confirmsAbort = true }
                            .accessibilityIdentifier("training.settings.abort")
                    }
                }
            }
            .navigationTitle("Training Settings")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $editingLifts) {
                MainLiftsSheet(store: store, cycle: cycle, catalog: data.catalog)
            }
            .confirmationDialog("Abort this cycle?", isPresented: $confirmsAbort, titleVisibility: .visible) {
                Button("Abort Cycle", role: .destructive) {
                    store.update { $0.abortCycle() }
                }
            } message: {
                Text("The cycle ends here and can't be continued. Everything you finished stays in your history.\(cycle.activePlan.map { " \($0.name) is still open and is saved as it is." } ?? "") Then you can start a new cycle.")
            }
        } else {
            ContentUnavailableView("No Cycle", systemImage: "dumbbell")
        }
    }

    /// "140 kg → 147 kg" (goal) or "140 kg → TM 126 kg", else just "140 kg".
    private func liftText(_ cycle: Cycle, _ variant: ProgramVariant, _ id: String) -> String {
        let rm = cycle.oneRM[id] ?? 0
        if variant.program.usesTrainingMax { return "\(Weight.kg(rm)) → TM \(Weight.kg(rm * variant.maxFactor))" }
        if let goal = cycle.goalWeight(id) { return "\(Weight.kg(rm)) → \(Weight.kg(goal))" }
        return Weight.kg(rm)
    }
}

/// Changes the main lifts and 1RMs before the cycle has started.
private struct MainLiftsSheet: View {
    let store: TrainingStore
    let cycle: Cycle
    let catalog: [CatalogExercise]

    @Environment(\.dismiss) private var dismiss
    @State private var rows: [MainLiftRow]
    @State private var error: String?

    init(store: TrainingStore, cycle: Cycle, catalog: [CatalogExercise]) {
        self.store = store
        self.cycle = cycle
        self.catalog = catalog
        _rows = State(initialValue: cycle.primaries.map { MainLiftRow(id: $0, oneRM: $0.flatMap { cycle.oneRM[$0] }) })
    }

    var body: some View {
        let variant = cycle.variant
        NavigationStack {
            Form {
                Section {
                    ForEach(rows.indices, id: \.self) { index in
                        MainLiftField(
                            index: index,
                            row: $rows[index],
                            catalog: catalog,
                            taken: Set(rows.enumerated().compactMap { $0.offset == index ? nil : $0.element.id }),
                            trainingMaxFactor: variant.program.usesTrainingMax ? variant.maxFactor : nil,
                            prefill: { store.data?.heaviestWeight($0) }
                        )
                    }
                } footer: {
                    Text("Saving recalculates every planned weight of the cycle. Picking another exercise fills in the heaviest weight from its history.")
                }
                if let error {
                    Text(error)
                        .foregroundStyle(.red)
                }
            }
            .navigationTitle("Main Lifts")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: rows) { error = nil }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let message = MainLiftRow.error(rows) {
                            error = message
                            return
                        }
                        store.update { $0.setMainLifts(rows) }
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Accessory work

/// The exercises each group adds to its sessions: add, remove, reorder and set up each one.
struct GroupsEditorView: View {
    let store: TrainingStore

    @State private var editing: EditedEntry?

    struct EditedEntry: Identifiable {
        var group: String
        var entry: GroupEntry
        var id: String { "\(group):\(entry.id)" }
    }

    var body: some View {
        if let data = store.data, let cycle = data.currentCycle {
            let variant = cycle.variant
            List {
                Section {
                    Text("Each session adds one group. Tap an exercise to set its sets, reps, weight and rest.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                ForEach(variant.groups, id: \.self) { group in
                    let entries = data.groupList(program: variant.id, group: group)
                    Section {
                        ForEach(entries, id: \.id) { entry in
                            Button {
                                editing = EditedEntry(group: group, entry: entry)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    // Concrete colors: in a list button .primary/.secondary resolve to the tint
                                    Text(data.exerciseName(entry.id))
                                        .foregroundStyle(Color.primary)
                                    Text("\(entry.text(bodyweight: data.isBodyweight(entry.id))) · rest \(SetText.minSec(entry.rest))")
                                        .font(.footnote)
                                        .foregroundStyle(Color.secondary)
                                        .monospacedDigit()
                                }
                            }
                        }
                        .onDelete { offsets in
                            store.update { $0.updateGroup(group) { $0.remove(atOffsets: offsets) } }
                        }
                        .onMove { from, to in
                            store.update { $0.updateGroup(group) { $0.move(fromOffsets: from, toOffset: to) } }
                        }
                        let available = data.catalog
                            .filter { exercise in !entries.contains { $0.id == exercise.id } }
                            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                        Menu {
                            ForEach(available) { exercise in
                                Button(exercise.name) {
                                    store.update { $0.addToGroup(group, exercise: exercise.id) }
                                }
                            }
                        } label: {
                            // The whole row opens the menu, not only the label's text
                            Label("Add Exercise", systemImage: "plus")
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(.rect)
                        }
                        .disabled(available.isEmpty)
                        .accessibilityIdentifier("training.groups.add.\(group)")
                    } header: {
                        Text(groupTitle(variant, group))
                    } footer: {
                        if entries.isEmpty { Text("No exercises yet.") }
                    }
                }
            }
            .navigationTitle("Accessory Work")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { EditButton() }
            .sheet(item: $editing) { edited in
                PrescriptionSheet(
                    title: "\(data.exerciseName(edited.entry.id)) · Group \(edited.group)",
                    entry: edited.entry,
                    bodyweight: data.isBodyweight(edited.entry.id)
                ) { entry in
                    store.update { data in
                        data.updateGroup(edited.group) { list in
                            if let index = list.firstIndex(where: { $0.id == entry.id }) { list[index] = entry }
                        }
                    }
                }
            }
        } else {
            ContentUnavailableView("No Cycle", systemImage: "dumbbell")
        }
    }

    /// "Group A · Session 1", or just "Group D" when the first week doesn't have it.
    private func groupTitle(_ variant: ProgramVariant, _ group: String) -> String {
        if let session = variant.weeks.first?.first(where: { $0.group == group })?.session {
            return "Group \(group) · Session \(session)"
        }
        return "Group \(group)"
    }
}

/// Sets, reps, weight (0 = bodyweight) and rest of an accessory exercise.
struct PrescriptionSheet: View {
    let title: String
    let bodyweight: Bool
    let onSave: (GroupEntry) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var entry: GroupEntry

    init(title: String, entry: GroupEntry, bodyweight: Bool, onSave: @escaping (GroupEntry) -> Void) {
        self.title = title
        self.bodyweight = bodyweight
        self.onSave = onSave
        _entry = State(initialValue: entry)
    }

    var body: some View {
        NavigationStack {
            Form {
                Stepper("Sets: \(entry.sets)", value: $entry.sets, in: 1...maxAccessorySets)
                Stepper("Reps: \(entry.reps)", value: $entry.reps, in: 1...50)
                if !bodyweight {
                    LabeledContent("Weight") {
                        WeightTextField(label: "Weight", value: Binding(get: { entry.weight }, set: { entry.weight = $0 ?? 0 }))
                    }
                }
                Picker("Rest", selection: $entry.rest) {
                    ForEach(Array(stride(from: 15, through: 600, by: 15)), id: \.self) { seconds in
                        Text(SetText.minSec(seconds)).tag(seconds)
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if bodyweight { entry.weight = 0 }
                        onSave(entry)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Exercise catalog

/// Every exercise, A to Z; each opens its history. Main lifts and accessory work are picked from it.
struct ExerciseCatalogView: View {
    let store: TrainingStore

    @State private var adding = false

    var body: some View {
        let catalog = (store.data?.catalog ?? []).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        List(catalog) { exercise in
            NavigationLink(value: TrainingRoute.exercise(exercise.id)) {
                HStack {
                    Text(exercise.name)
                    if exercise.isBodyweight {
                        Spacer()
                        Text("Bodyweight")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Exercise Catalog")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add Exercise", systemImage: "plus") { adding = true }
                    .accessibilityIdentifier("training.catalog.add")
            }
        }
        .sheet(isPresented: $adding) {
            EditExerciseSheet(exercise: CatalogExercise(id: "", name: ""), title: "New Exercise") { name, bodyweight in
                store.update { $0.addExercise(name: name, bodyweight: bodyweight) }
            }
        }
    }
}
