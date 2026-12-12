import SwiftUI

/// A session of the current cycle: the preview with "Start Session", the open workout, or what was
/// logged once it is finished.
struct SessionView: View {
    let store: TrainingStore
    let key: String

    var body: some View {
        if let data = store.data, let cycle = data.currentCycle, let plan = cycle.variant.plan(for: key) {
            Group {
                if let record = cycle.finished[plan.key] {
                    FinishedSessionView(data: data, plan: plan, record: record)
                } else if cycle.active?.key == plan.key {
                    WorkoutView(store: store, data: data, cycle: cycle, plan: plan)
                } else if plan.unplanned {
                    // A cancelled extra session is gone
                    ContentUnavailableView("No Session", systemImage: "figure.strengthtraining.traditional")
                } else {
                    SessionPreviewView(store: store, data: data, cycle: cycle, plan: plan)
                }
            }
            .navigationTitle(plan.name)
            .navigationBarTitleDisplayMode(.inline)
        } else {
            ContentUnavailableView("No Session", systemImage: "figure.strengthtraining.traditional")
        }
    }
}

// MARK: - Not started

/// A session not started yet: what is planned, exercises added for it, and "Start Session".
private struct SessionPreviewView: View {
    let store: TrainingStore
    let data: TrainingData
    let cycle: Cycle
    let plan: SessionPlan

    @State private var confirmsStart = false
    @State private var adding = false

    private var cards: [ExerciseCard] { data.cards(cycle, plan) }

    var body: some View {
        List {
            if !cycle.isAborted {
                Section {
                    let skipped = !cycle.unfinishedBefore(plan).isEmpty
                    if skipped {
                        Label("There are unfinished previous sessions.", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                    }
                    if let open = cycle.activePlan {
                        Text("\(open.name) is still open. Starting this session finishes it.")
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        if cycle.active != nil { confirmsStart = true } else { start() }
                    } label: {
                        Label("Start Session", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("training.session.start")
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
            }

            let mains = cards.filter(\.isMain)
            if !mains.isEmpty {
                Section("Main Lifts") {
                    ForEach(mains) { card in
                        PlannedExerciseRow(card: card, hint: card.isRetest ? retestHint : nil)
                    }
                }
            }
            Section {
                ForEach(cards.filter { !$0.isMain }) { card in
                    PlannedExerciseRow(card: card, hint: nil)
                        .deleteDisabled(!card.isExtra)
                }
                .onDelete { offsets in
                    let accessory = cards.filter { !$0.isMain }
                    store.update { data in
                        data.updateCurrentCycle { cycle in
                            for index in offsets where accessory[index].isExtra {
                                cycle.removeExtra(plan, accessory[index].exerciseId)
                            }
                        }
                    }
                }
                Button("Add Exercise", systemImage: "plus") { adding = true }
                    .accessibilityIdentifier("training.session.addExercise")
            } header: {
                Text(plan.group.map { "Accessory Work · Group \($0)" } ?? "Accessory Work")
            } footer: {
                if cards.allSatisfy(\.isMain), let group = plan.group {
                    Text("No accessory work in group \(group) yet.")
                }
            }
        }
        .confirmationDialog("Start this session?", isPresented: $confirmsStart, titleVisibility: .visible) {
            Button("Finish It and Start") { start() }
        } message: {
            if let open = cycle.activePlan {
                Text("\(open.name) is still open. Starting \(plan.name) finishes it as it is and saves it permanently.\(untickedText(open))")
            }
        }
        .sheet(isPresented: $adding) {
            AddExerciseSheet(store: store, data: data, cycle: cycle, plan: plan)
        }
    }

    private func start() {
        store.update { $0.startSession(plan) }
    }

    private func untickedText(_ open: SessionPlan) -> String {
        let lines = cycle.untickedSets(open).map { "\($0.missing) of \($0.total) \(data.exerciseName($0.exerciseId).lowercased()) sets not ticked" }
        return lines.isEmpty ? "" : "\n\n" + lines.joined(separator: "\n")
    }
}

let retestHint = "Tick the single you actually lifted. Its weight becomes your 1RM for the next cycle."

/// An exercise with its planned work, before the session starts.
private struct PlannedExerciseRow: View {
    let card: ExerciseCard
    let hint: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(card.name)
                if card.isRetest { RetestBadge() }
                if card.isExtra {
                    Text("Added")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if let prescription = card.prescription {
                Text(prescription.text(bodyweight: card.bodyweight || (!card.isMain && prescription.weight == 0)))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            if let hint {
                Text(hint)
                    .font(.footnote)
            }
        }
    }
}

struct RetestBadge: View {
    var body: some View {
        Text("Re-test")
            .font(.caption)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Color.accentColor.opacity(0.15), in: .capsule)
    }
}

// MARK: - Finished

/// A finished session: what was logged.
struct FinishedSessionView: View {
    let data: TrainingData
    let plan: SessionPlan
    let record: SessionRecord

    var body: some View {
        List {
            Section {
                ForEach(Array(record.entries.enumerated()), id: \.offset) { _, entry in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(entry.name)
                            if entry.retest == true { RetestBadge() }
                        }
                        Text(setsText(entry))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        if let note = entry.note {
                            Text(note)
                                .font(.footnote)
                                .italic()
                        }
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                if let day = record.finishedAt {
                    Text("Finished \(TrainingDay.text(day))")
                } else {
                    Text("Finished")
                }
            } footer: {
                if let note = record.note {
                    Text(note)
                }
            }
        }
    }

    /// "80 × 4 ✓ · 80 × 4 ✓ · 80 × 3"; bodyweight sets show reps only.
    private func setsText(_ entry: RecordEntry) -> String {
        if entry.sets.isEmpty { return "No sets logged" }
        let bodyweight = data.isBodyweight(entry.exerciseId)
        return entry.sets.map { set in
            let reps = set.r.map(String.init) ?? "–"
            let text = bodyweight || (set.w ?? 0) == 0 ? "\(reps) reps" : "\(Weight.text(set.w)) × \(reps)"
            return set.isDone ? "\(text) ✓" : text
        }
        .joined(separator: " · ")
    }
}
