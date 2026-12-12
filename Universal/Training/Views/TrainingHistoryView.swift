import SwiftUI

/// Every finished workout (newest or oldest first), each with a check per main lift, the
/// accessory group and added exercises; and the exercises with a history.
struct TrainingHistoryView: View {
    let store: TrainingStore

    @AppStorage("training.history.oldestFirst") private var oldestFirst = false

    var body: some View {
        let data = store.data
        let workouts = data?.finishedWorkouts ?? []
        let current = (data?.cycles.count ?? 1) - 1
        List {
            if let data, !data.exercisesWithHistory.isEmpty {
                Section("Exercises") {
                    ForEach(data.exercisesWithHistory) { exercise in
                        NavigationLink(exercise.name, value: TrainingRoute.exercise(exercise.id))
                    }
                }
            }
            Section {
                if workouts.isEmpty {
                    Text("No finished workouts yet.")
                        .foregroundStyle(.secondary)
                }
                ForEach(oldestFirst ? Array(workouts.reversed()) : workouts) { workout in
                    NavigationLink(value: TrainingRoute.workout(cycle: workout.cycleIndex, key: workout.plan.key)) {
                        WorkoutHistoryRow(workout: workout, isCurrentCycle: workout.cycleIndex == current)
                    }
                    .accessibilityIdentifier("training.history.\(workout.id)")
                }
            } header: {
                Text("Workouts")
            }
        }
        .navigationTitle("History")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(oldestFirst ? "Newest First" : "Oldest First", systemImage: oldestFirst ? "arrow.up" : "arrow.down") {
                    oldestFirst.toggle()
                }
                .accessibilityLabel(oldestFirst ? "Oldest first. Show newest first" : "Newest first. Show oldest first")
            }
        }
    }
}

/// A finished workout: date and session, then a check per main lift, the accessory group and each added exercise.
private struct WorkoutHistoryRow: View {
    let workout: FinishedWorkout
    let isCurrentCycle: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(workout.plan.unplanned ? "Extra" : "\(workout.plan.week).\(workout.plan.session)")
                    .font(.headline)
                    .monospacedDigit()
                if !isCurrentCycle {
                    Text("Cycle \(workout.cycleIndex + 1)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(workout.record.finishedAt.map(TrainingDay.text) ?? "–")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(workout.record.rows) { row in
                Label {
                    Text(row.name)
                } icon: {
                    Image(systemName: row.status == .notDone ? "xmark" : "checkmark")
                        .foregroundStyle(row.status == .asPrescribed ? Color.green : row.status == .otherwise ? Color.orange : Color.red)
                }
                .font(.subheadline)
                .accessibilityValue(row.status == .asPrescribed ? "done as prescribed" : row.status == .otherwise ? "not as prescribed" : "not done")
            }
        }
        .padding(.vertical, 2)
    }
}
