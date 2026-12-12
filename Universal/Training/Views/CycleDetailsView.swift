import SwiftUI

/// Starting a cycle, step 2: the program's options, the start date and the main lifts with their 1RMs.
struct CycleDetailsView: View {
    let store: TrainingStore
    let mode: CycleSetupMode
    let program: TrainingProgram
    let onDone: () -> Void

    @State private var options: CycleOptions
    @State private var startDate = Date.now
    @State private var rows: [MainLiftRow]
    @State private var error: String?

    init(store: TrainingStore, mode: CycleSetupMode, program: TrainingProgram, onDone: @escaping () -> Void) {
        self.store = store
        self.mode = mode
        self.program = program
        self.onDone = onDone
        let current = store.data?.currentCycle
        if case .next(let numbers) = mode, let current, TrainingProgram.byID(current.program).id == program.id {
            // The same program again: its options, lifts and numbers carry over
            _options = State(initialValue: program.resolved(current.options))
            _rows = State(initialValue: current.primaries.map { id in
                MainLiftRow(id: id, oneRM: id.flatMap { numbers[$0] ?? current.oneRM[$0] })
            })
        } else {
            _options = State(initialValue: program.defaults)
            _rows = State(initialValue: MainLiftRow.empty(for: program))
        }
    }

    private var variant: ProgramVariant { program.variant(options) }
    private var catalog: [CatalogExercise] { store.data?.catalog ?? TrainingData.defaultCatalog }

    var body: some View {
        ScrollViewReader { proxy in
            form
                .onChange(of: error) {
                    // The message sits below the lifts: bring it into view
                    if error != nil { withAnimation { proxy.scrollTo(Self.errorID, anchor: .bottom) } }
                }
        }
        .navigationTitle(program.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Start", action: start)
                    .accessibilityIdentifier("training.details.start")
            }
        }
        .onChange(of: rows) { error = nil }
    }

    private static let errorID = "error"

    private var form: some View {
        Form {
            Section {
                Text(variant.intro)
                    .foregroundStyle(.secondary)
                if mode != .first, let open = store.data?.currentCycle?.activePlan {
                    Label("\(open.name) is still open. Starting the new cycle finishes it as it is.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }

            Section {
                ForEach(program.options.filter { $0 != .trainingMax }, id: \.self) { option in
                    optionRow(option)
                }
                DatePicker("Start date", selection: $startDate, displayedComponents: .date)
                    .accessibilityIdentifier("training.details.startDate")
            } footer: {
                let hints = program.options.filter { $0 != .trainingMax }.compactMap { program.hints[$0] }
                if !hints.isEmpty {
                    Text(hints.joined(separator: "\n\n"))
                }
            }

            Section {
                ForEach(rows.indices, id: \.self) { index in
                    MainLiftField(
                        index: index,
                        row: $rows[index],
                        catalog: catalog,
                        taken: Set(rows.enumerated().compactMap { $0.offset == index ? nil : $0.element.id }),
                        trainingMaxFactor: program.usesTrainingMax ? variant.maxFactor : nil,
                        prefill: { store.data?.heaviestWeight($0) }
                    )
                }
                if program.options.contains(.trainingMax) {
                    optionRow(.trainingMax)
                }
            } header: {
                Text("Main lifts (1RM)")
            } footer: {
                if let hint = program.hints[.trainingMax] {
                    Text(hint)
                }
            }

            if let error {
                Section {
                    Text(error)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("training.details.error")
                }
                .id(Self.errorID)
            }
        }
    }

    @ViewBuilder
    private func optionRow(_ option: ProgramOption) -> some View {
        switch option {
        case .days(let values):
            Picker("Training days per week", selection: Binding(get: { options.days ?? values[0] }, set: { options.days = $0 })) {
                ForEach(values.sorted(), id: \.self) { Text("\($0) days").tag($0) }
            }
        case .trainingMax:
            Picker("Weights are based on", selection: Binding(get: { options.trainingMax ?? true }, set: { options.trainingMax = $0 })) {
                Text("90% of 1RM").tag(true)
                Text("1RM").tag(false)
            }
        case .weeklyIncrease:
            LabeledContent("Weekly increase") {
                WeightTextField(label: "Weekly increase", value: Binding(get: { options.increase }, set: { options.increase = $0 ?? 0 }))
            }
        case .testWeek:
            Picker("Test week", selection: Binding(get: { options.test ?? true }, set: { options.test = $0 })) {
                Text("With test").tag(true)
                Text("Without").tag(false)
            }
        }
    }

    private func start() {
        if let message = MainLiftRow.error(rows) {
            error = message
            return
        }
        var oneRM: [String: Double] = [:]
        for row in rows {
            if let id = row.id, let value = row.oneRM { oneRM[id] = value }
        }
        let cycle = Cycle(
            program: program.id,
            options: program.options.isEmpty ? nil : options,
            startDate: TrainingDay.iso(startDate),
            primaries: rows.map(\.id),
            oneRM: oneRM
        )
        store.start(cycle)
        onDone()
    }
}

/// A main-lift slot: the exercise and its 1RM, and the training max where the program uses one.
private struct MainLiftField: View {
    let index: Int
    @Binding var row: MainLiftRow
    let catalog: [CatalogExercise]
    /// Exercises in other slots; an exercise can only be in one.
    let taken: Set<String>
    let trainingMaxFactor: Double?
    /// The 1RM suggested when the slot switches exercise.
    let prefill: (String) -> Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Picker("Main lift \(index + 1)", selection: Binding(get: { row.id }, set: { id in
                row = MainLiftRow(id: id, oneRM: id.flatMap(prefill))
            })) {
                Text("None").tag(String?.none)
                ForEach(catalog) { exercise in
                    Text(exercise.name)
                        .tag(Optional(exercise.id))
                        .selectionDisabled(taken.contains(exercise.id))
                }
            }
            .accessibilityIdentifier("training.details.lift.\(index)")
            if row.id != nil {
                LabeledContent("1RM") {
                    HStack(spacing: 8) {
                        WeightTextField(label: "1RM of main lift \(index + 1)", value: $row.oneRM, identifier: "training.details.rm.\(index)")
                        if let trainingMaxFactor {
                            Text("TM \(Weight.kg((row.oneRM ?? 0) * trainingMaxFactor))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
            }
        }
    }
}

/// A weight typed in kg. Accepts a dot or a comma; empty is nil.
struct WeightTextField: View {
    let label: String
    @Binding var value: Double?
    var identifier: String?
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 4) {
            TextField(label, text: $text, prompt: Text("0"))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(minWidth: 50, maxWidth: 80)
                .focused($focused)
                .accessibilityIdentifier(identifier ?? label)
                .onChange(of: text) {
                    let parsed = Weight.parse(text)
                    if parsed != value { value = parsed }
                }
            Text("kg")
                .foregroundStyle(.secondary)
        }
        .onAppear { text = value.map(Weight.text) ?? "" }
        .onChange(of: value) {
            // Outside changes (a prefilled 1RM) replace the text; typing keeps it as typed
            if !focused { text = value.map(Weight.text) ?? "" }
        }
    }
}
