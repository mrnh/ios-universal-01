import SwiftUI

/// The open session. Every change is saved straight away. One exercise is in focus (the first until
/// moved on): it shows its sets, rest timer and actions; the others are dimmed and cut down until tapped.
struct WorkoutView: View {
    let store: TrainingStore
    let data: TrainingData
    let cycle: Cycle
    let plan: SessionPlan

    @State private var confirmsFinish = false
    @State private var confirmsCancel = false
    @State private var adding = false
    @State private var editing: ExerciseCard?
    @State private var commenting: ExerciseCard?
    @State private var sessionNote = ""

    private var cards: [ExerciseCard] { data.cards(cycle, plan) }

    /// The card in focus: the stored one, else the first.
    private var current: String? {
        let keys = cards.map(\.cardKey)
        if let stored = cycle.active?.current, keys.contains(stored) { return stored }
        return keys.first
    }

    var body: some View {
        let cards = cards
        let current = current
        ScrollViewReader { proxy in
            List {
                Section {
                    SessionClock(startedAt: cycle.active?.startedAt)
                }
                ForEach(Array(cards.enumerated()), id: \.element.cardKey) { index, card in
                    let isCurrent = card.cardKey == current
                    let next = index + 1 < cards.count ? cards[index + 1].cardKey : nil
                    ExerciseCardView(
                        card: card,
                        isCurrent: isCurrent,
                        timer: cycle.timer,
                        onFocus: { change { $0.setCurrent(card.cardKey) } },
                        onToggle: { i in change { $0.toggleSet(SessionKeys.set(plan.key, card.entry, i), shown: card.shown(i)) } },
                        onEdit: { editing = card },
                        onComment: { commenting = card },
                        onRest: { seconds in change { $0.setRest(card: card.cardKey, seconds: seconds) } },
                        onRemove: card.isExtra ? { change { $0.removeExtra(plan, card.exerciseId) } } : nil,
                        onTimer: { action in timer(action, card: card) },
                        onNext: next.map { key in
                            {
                                change { $0.setCurrent(key) }
                                withAnimation { proxy.scrollTo(key, anchor: .top) }
                            }
                        }
                    )
                    .id(card.cardKey)
                }
                if cards.isEmpty {
                    Text(plan.unplanned ? "Add the exercises of this session." : "No exercises in this session.")
                        .foregroundStyle(.secondary)
                }

                Section {
                    Button("Add Exercise", systemImage: "plus") { adding = true }
                        .accessibilityIdentifier("training.session.addExercise")
                }

                Section("Session Note") {
                    TextField("Add a session note", text: $sessionNote, axis: .vertical)
                        .accessibilityIdentifier("training.session.note")
                        .onChange(of: sessionNote) {
                            if sessionNote != (cycle.notes[plan.key] ?? "") {
                                change { $0.setNote(plan.key, sessionNote) }
                            }
                        }
                }

                Section {
                    Button("Cancel Session", role: .destructive) { confirmsCancel = true }
                        .accessibilityIdentifier("training.session.cancel")
                }
            }
            .listSectionSpacing(.compact)
        }
        .safeAreaInset(edge: .bottom) {
            if let card = cards.first(where: { $0.cardKey == current }), let set = card.nextSet {
                CurrentSetBar(card: card, set: set, timer: cycle.timer) {
                    change { $0.toggleSet(SessionKeys.set(plan.key, card.entry, set), shown: card.shown(set)) }
                } onStartTimer: {
                    timer(.start, card: card)
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Finish") { confirmsFinish = true }
                    .accessibilityIdentifier("training.session.finish")
            }
        }
        .onAppear { sessionNote = cycle.notes[plan.key] ?? "" }
        .confirmationDialog("Finish session?", isPresented: $confirmsFinish, titleVisibility: .visible) {
            Button("Finish Session") {
                store.update { $0.finishSession(plan, on: TrainingDay.today()) }
            }
            .accessibilityIdentifier("training.session.finishConfirm")
        } message: {
            Text("Finishing saves this session permanently.\(untickedText)")
        }
        .confirmationDialog("Cancel this session?", isPresented: $confirmsCancel, titleVisibility: .visible) {
            Button("Cancel Session", role: .destructive) {
                store.update { $0.cancelSession(plan) }
            }
            Button("Continue", role: .cancel) {}
        } message: {
            Text("Anything entered or adjusted in this session will be discarded.")
        }
        .sheet(isPresented: $adding) {
            AddExerciseSheet(data: data, excluded: Set(data.draftSecondaries(cycle, plan)), suggestsLastTime: plan.unplanned) { entry in
                store.update { $0.updateCurrentCycle { $0.addExtra(plan, entry) } }
            }
        }
        .sheet(item: $editing) { card in
            SetsEditorSheet(card: card) { rows in
                change { $0.saveSets(sessionKey: plan.key, entry: card.entry, rows: rows, previousCount: card.sets.count) }
            } onRemove: {
                if card.isExtra { change { $0.removeExtra(plan, card.exerciseId) } }
            }
        }
        .sheet(item: $commenting) { card in
            CommentSheet(title: card.name, text: card.note ?? "") { text in
                change { $0.setNote(card.cardKey, text) }
            }
        }
    }

    private var untickedText: String {
        let lines = cycle.untickedSets(plan).map { "\($0.missing) of \($0.total) \(data.exerciseName($0.exerciseId).lowercased()) sets not ticked" }
        return lines.isEmpty ? "" : "\n\n" + lines.joined(separator: "\n")
    }

    private func change(_ edit: (inout Cycle) -> Void) {
        store.update { $0.updateCurrentCycle(edit) }
    }

    private func timer(_ action: RestTimerAction, card: ExerciseCard) {
        change { cycle in
            switch action {
            case .start: cycle.startTimer(card: card.cardKey)
            case .pause: cycle.pauseTimer()
            case .resume: cycle.resumeTimer()
            case .addRest: cycle.addRest()
            case .reset: cycle.resetTimer()
            }
        }
    }
}

enum RestTimerAction {
    case start, pause, resume, addRest, reset
}

/// How long the session has been open.
private struct SessionClock: View {
    let startedAt: String?

    var body: some View {
        if let start = startedAt.flatMap(TrainingTime.date) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                LabeledContent("Time in session") {
                    Text(Duration.seconds(max(0, context.date.timeIntervalSince(start))).formatted(.time(pattern: .hourMinuteSecond)))
                        .monospacedDigit()
                }
            }
        }
    }
}

// MARK: - Exercise card

/// One exercise of the open session: plan, set toggles, rest timer and actions.
private struct ExerciseCardView: View {
    let card: ExerciseCard
    let isCurrent: Bool
    let timer: RestTimerState?
    let onFocus: () -> Void
    let onToggle: (Int) -> Void
    let onEdit: () -> Void
    let onComment: () -> Void
    let onRest: (Int) -> Void
    let onRemove: (() -> Void)?
    let onTimer: (RestTimerAction) -> Void
    let onNext: (() -> Void)?

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                header
                if !(card.allDone && !isCurrent) {
                    plan
                }
                if isCurrent || card.anyDone {
                    SetToggles(card: card, enabled: isCurrent, onToggle: onToggle)
                }
                if let note = card.note {
                    Label(note, systemImage: "text.bubble")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if isCurrent {
                    RestTimerView(card: card, timer: timer, onAction: onTimer, onNext: onNext)
                }
            }
            .padding(.vertical, 4)
            .opacity(isCurrent ? 1 : 0.5)
            .contentShape(.rect)
            .onTapGesture {
                if !isCurrent { onFocus() }
            }
            // A container of its own, so the card's identifier doesn't replace its buttons' identifiers
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("training.card.\(card.entry)")
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(card.name)
                .font(.headline)
            if card.isRetest { RetestBadge() }
            Spacer()
            if isCurrent {
                Menu {
                    Button("Edit Sets…", systemImage: "pencil", action: onEdit)
                    Button(card.note == nil ? "Add Comment…" : "Edit Comment…", systemImage: "text.bubble", action: onComment)
                    Picker(selection: Binding(get: { card.rest }, set: { onRest($0) })) {
                        ForEach(Array(stride(from: 15, through: 600, by: 15)), id: \.self) { seconds in
                            Text(SetText.minSec(seconds)).tag(seconds)
                        }
                    } label: {
                        Label("Rest \(SetText.minSec(card.rest))", systemImage: "timer")
                    }
                    .pickerStyle(.menu)
                    if let onRemove {
                        Divider()
                        Button("Remove Exercise", systemImage: "trash", role: .destructive, action: onRemove)
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                        .accessibilityLabel("\(card.name) options")
                }
                .accessibilityIdentifier("training.card.menu.\(card.entry)")
            }
        }
    }

    @ViewBuilder
    private var plan: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let prescription = card.prescription {
                Text(prescription.text(bodyweight: card.bodyweight || (!card.isMain && prescription.weight == 0)))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            if isCurrent, !card.isMain {
                Text(card.lastTime.map { "Last time (\($0.plan.name)): \(SetText.summary($0.sets))" } ?? "First time, no history yet")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if isCurrent, card.isRetest {
                Text(retestHint)
                    .font(.footnote)
            }
        }
    }
}

/// A numbered toggle per set, six to a row; a set done differently from the plan shows its values underneath.
private struct SetToggles: View {
    let card: ExerciseCard
    let enabled: Bool
    let onToggle: (Int) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: min(max(card.sets.count, 1), 6)), spacing: 8) {
            ForEach(card.sets.indices, id: \.self) { index in
                let done = card.sets[index].isDone
                let below = done && card.belowPlan(index)
                VStack(spacing: 2) {
                    Button {
                        onToggle(index)
                    } label: {
                        Text("\(index + 1)")
                            .font(.headline)
                            .monospacedDigit()
                            .frame(width: 40, height: 40)
                            // In a dimmed card white digits on the faded fill can't be read
                            .foregroundStyle(done && enabled ? Color.white : Color.primary)
                            .background(Circle().fill(done ? (below ? Color.orange : Color.accentColor) : Color.clear))
                            .overlay(Circle().strokeBorder(done ? Color.clear : Color.secondary.opacity(0.6), lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .disabled(!enabled)
                    .sensoryFeedback(.selection, trigger: done)
                    .accessibilityLabel("Set \(index + 1), \(SetText.set(card.shown(index)))\(done ? (below ? ", done, below plan" : ", done") : "")")
                    .accessibilityAddTraits(done ? .isSelected : [])
                    .accessibilityIdentifier("training.set.\(card.entry).\(index)")
                    if card.deviates(index) {
                        Text(SetText.set(card.shown(index), unit: false))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
            }
        }
    }
}

/// At the bottom of the screen: the next set of the exercise in focus, its rest, and a button to tick it.
private struct CurrentSetBar: View {
    let card: ExerciseCard
    let set: Int
    let timer: RestTimerState?
    let onTick: () -> Void
    let onStartTimer: () -> Void

    var body: some View {
        let shown = card.shown(set)
        let plus = card.hints[set]?.isPlus ?? false
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Set \(set + 1) of \(card.sets.count) · \(card.name)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(setText(shown, plus: plus))
                    .font(.title2.weight(.semibold))
                    .monospacedDigit()
                    .accessibilityIdentifier("training.bar.set")
            }
            Spacer()
            TimelineView(.periodic(from: .now, by: 0.25)) { context in
                let reading = RestTimerReading(timer: timer, card: card.cardKey, rest: card.rest, sets: card.sets.count, now: context.date)
                if reading.isRunning {
                    Text(SetText.minSec(reading.left))
                        .font(.title2.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(reading.paused ? Color.secondary : restColor(reading.left))
                } else {
                    Button(SetText.minSec(card.rest), systemImage: "timer", action: onStartTimer)
                        .buttonStyle(.bordered)
                        .monospacedDigit()
                        .accessibilityLabel("Start rest timer, \(SetText.minSec(card.rest))")
                }
            }
            Button(action: onTick) {
                Image(systemName: "checkmark")
                    .font(.title2.weight(.bold))
                    .frame(width: 48, height: 48)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.circle)
            .accessibilityLabel("Tick set \(set + 1), \(SetText.set(shown))")
            .accessibilityIdentifier("training.bar.tick")
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private func setText(_ shown: LoggedSet, plus: Bool) -> String {
        let reps = "\(shown.r.map(String.init) ?? "–")\(plus ? "+" : "")"
        guard let w = shown.w, w != 0 else { return "\(reps) reps" }
        return "\(reps) @ \(Weight.kg(w))"
    }
}

/// The colour of the rest left: 60 s or more green, 30–59 yellow, 15–29 orange, under 15 red.
func restColor(_ secondsLeft: Int) -> Color {
    secondsLeft >= 60 ? .green : secondsLeft >= 30 ? .yellow : secondsLeft >= 15 ? .orange : .red
}
