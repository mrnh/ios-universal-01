import SwiftUI

/// A session of the cycle: what is planned, or what was logged once it is finished.
/// Logging a workout follows in a later version.
struct SessionPlanView: View {
    let data: TrainingData
    let cycle: Cycle
    let plan: SessionPlan

    var body: some View {
        List {
            if let record = cycle.finished[plan.key] {
                finishedSections(record)
            } else {
                plannedSections
            }
        }
        .navigationTitle(plan.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Planned

    @ViewBuilder
    private var plannedSections: some View {
        let lifts = cycle.mainLifts(plan)
        if !lifts.isEmpty {
            Section("Main Lifts") {
                ForEach(lifts, id: \.self) { lift in
                    if let id = cycle.liftID(lift) {
                        ExerciseLine(name: data.exerciseName(id), detail: cycle.prescription(lift).text(bodyweight: data.isBodyweight(id)), badge: lift.retest ? "Re-test" : nil)
                    }
                }
            }
        }
        let accessories = data.groupList(program: cycle.variant.id, group: plan.group) + cycle.sessionExtras(plan)
        Section {
            if accessories.isEmpty {
                Text("No accessory work")
                    .foregroundStyle(.secondary)
            }
            ForEach(accessories, id: \.self) { entry in
                ExerciseLine(name: data.exerciseName(entry.id), detail: entry.text(bodyweight: data.isBodyweight(entry.id)), badge: nil)
            }
        } header: {
            Text(plan.group.map { "Accessory Work · Group \($0)" } ?? "Accessory Work")
        } footer: {
            if cycle.active?.key == plan.key {
                Text("This session is in progress. Logging sets isn't available in this version of the app yet.")
            }
        }
    }

    // MARK: Finished

    @ViewBuilder
    private func finishedSections(_ record: SessionRecord) -> some View {
        Section {
            ForEach(Array(record.entries.enumerated()), id: \.offset) { _, entry in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(entry.name)
                        if entry.retest == true {
                            Text("Re-test")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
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

/// An exercise with its planned work.
private struct ExerciseLine: View {
    let name: String
    let detail: String
    let badge: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(name)
                if let badge {
                    Text(badge)
                        .font(.caption)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Color.accentColor.opacity(0.15), in: .capsule)
                }
            }
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }
}
