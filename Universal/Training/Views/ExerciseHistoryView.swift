import Charts
import SwiftUI

/// One exercise: personal bests, a progress chart, every finished session it was done in
/// (newest first), and editing or deleting it.
struct ExerciseHistoryView: View {
    let store: TrainingStore
    let exerciseID: String

    @State private var metric = ProgressMetric.weight
    @State private var selectedDate: Date?
    @State private var editing = false
    @State private var confirmsDelete = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let data = store.data, let exercise = data.exercise(exerciseID) {
            let history = data.exerciseHistory(exerciseID) // oldest first
            List {
                if !exercise.isBodyweight {
                    Section("Personal Bests") {
                        PersonalBestsRow(best: ExerciseStats.bestByReps(history))
                    }
                }
                Section {
                    progress(history, bodyweight: exercise.isBodyweight)
                } header: {
                    Text("Progress")
                }
                Section("History") {
                    if history.isEmpty {
                        Text("Not done in a finished session yet.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(Array(history.reversed().enumerated()), id: \.offset) { _, entry in
                        NavigationLink(value: TrainingRoute.workout(cycle: entry.cycleIndex, key: entry.plan.key)) {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(entry.date.map(TrainingDay.text) ?? entry.plan.name)
                                    Spacer()
                                    Text(entry.plan.unplanned ? "Extra" : "\(entry.plan.week).\(entry.plan.session)")
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }
                                .font(.subheadline)
                                Text(SetText.summary(exercise.isBodyweight ? entry.sets.map { LoggedSet(w: 0, r: $0.r, done: $0.done) } : entry.sets))
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                if let note = entry.note {
                                    Label(note, systemImage: "text.bubble")
                                        .font(.footnote)
                                }
                            }
                        }
                    }
                }
                Section {
                    let blocker = data.deleteBlocker(exerciseID)
                    Button("Delete Exercise", role: .destructive) { confirmsDelete = true }
                        .disabled(blocker != nil)
                    if let blocker {
                        Text(blocker)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Edit") { editing = true }
                }
            }
            .sheet(isPresented: $editing) {
                EditExerciseSheet(exercise: exercise) { name, bodyweight in
                    store.update { $0.editExercise(exerciseID, name: name, bodyweight: bodyweight) }
                }
            }
            .confirmationDialog("Delete \(exercise.name)?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    dismiss()
                    store.update { $0.deleteExercise(exerciseID) }
                }
            } message: {
                Text("It disappears from your exercise catalog. Sessions you already finished keep their record of it.")
            }
        } else {
            ContentUnavailableView("No Exercise", systemImage: "dumbbell")
        }
    }

    @ViewBuilder
    private func progress(_ history: [ExerciseHistoryEntry], bodyweight: Bool) -> some View {
        let metric = bodyweight ? ProgressMetric.reps : metric
        let points = ExerciseStats.progress(history, metric: metric).compactMap { point in
            point.date.flatMap(TrainingDay.date).map { ChartPoint(date: $0, point: point) }
        }
        if points.count < 2 {
            Text("Do this exercise in at least two sessions to see its progress.")
                .foregroundStyle(.secondary)
        } else {
            let selected = selectedDate.flatMap { date in points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) } } ?? points.last
            VStack(alignment: .leading, spacing: 8) {
                if let selected {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(valueText(selected.point.value, metric))
                            .font(.title3.weight(.semibold))
                            .monospacedDigit()
                        Text("\(TrainingDay.text(TrainingDay.iso(selected.date))) · \(SetText.summary(selected.point.sets))")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Chart(points) { item in
                    LineMark(x: .value("Date", item.date, unit: .day), y: .value(metric.title, item.point.value))
                        .interpolationMethod(.monotone)
                    PointMark(x: .value("Date", item.date, unit: .day), y: .value(metric.title, item.point.value))
                        .symbolSize(item.date == selected?.date ? 80 : 30)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartXSelection(value: $selectedDate)
                .frame(height: 180)
                .accessibilityLabel("Progress chart")
                if !bodyweight {
                    Picker("Value shown", selection: $metric) {
                        ForEach(ProgressMetric.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func valueText(_ value: Double, _ metric: ProgressMetric) -> String {
        metric == .reps ? "\(Int(value)) reps" : Weight.kg(value)
    }
}

/// Heaviest ticked set for exactly 1 to 5 reps, with the day it was first lifted.
private struct PersonalBestsRow: View {
    let best: [PersonalBest?]

    var body: some View {
        HStack(alignment: .top) {
            ForEach(best.indices, id: \.self) { index in
                VStack(spacing: 2) {
                    Text("\(index + 1)RM")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(best[index].map { Weight.text($0.weight) } ?? "–")
                        .font(.headline)
                        .monospacedDigit()
                    Text(best[index]?.date.map(TrainingDay.shortText) ?? " ")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Renames an exercise and marks it as bodyweight only.
struct EditExerciseSheet: View {
    let exercise: CatalogExercise
    var title = "Edit Exercise"
    let onSave: (String, Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var bodyweight: Bool

    init(exercise: CatalogExercise, title: String = "Edit Exercise", onSave: @escaping (String, Bool) -> Void) {
        self.exercise = exercise
        self.title = title
        self.onSave = onSave
        _name = State(initialValue: exercise.name)
        _bodyweight = State(initialValue: exercise.isBodyweight)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                Toggle("Bodyweight only", isOn: $bodyweight)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(name.trimmingCharacters(in: .whitespaces), bodyweight)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

/// A progress point with its day as a date, for the chart.
private struct ChartPoint: Identifiable {
    var date: Date
    var point: ProgressPoint

    var id: String { point.id }
}
