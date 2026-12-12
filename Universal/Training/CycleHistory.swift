import Foundation

/*
 * Finished workouts and an exercise's history: the checks of the history list, personal bests,
 * the progress chart's values, and correcting a finished workout. A port of the web app's history.js.
 */

/// A finished workout of any cycle.
struct FinishedWorkout: Identifiable, Equatable, Sendable {
    var cycleIndex: Int
    var plan: SessionPlan
    var record: SessionRecord

    var id: String { "\(cycleIndex):\(plan.key)" }
}

/// How an exercise (or the accessory group) of a finished workout went.
enum WorkoutStatus: Equatable, Sendable {
    /// Done as prescribed.
    case asPrescribed
    /// Done, but not as prescribed.
    case otherwise
    /// Nothing ticked.
    case notDone
}

/// A line of a finished workout in the history list: a main lift, the accessory group or an added exercise.
struct WorkoutRow: Equatable, Sendable, Identifiable {
    var id: String
    var name: String
    var status: WorkoutStatus
}

/// What the progress chart shows per session.
enum ProgressMetric: String, CaseIterable, Identifiable, Sendable {
    case weight, reps, volume

    var id: String { rawValue }
    var title: String {
        switch self {
        case .weight: "Weight"
        case .reps: "Reps"
        case .volume: "Volume"
        }
    }
}

/// A point of the progress chart: the best value of one session.
struct ProgressPoint: Equatable, Identifiable, Sendable {
    var cycleIndex: Int
    var order: Int
    var plan: SessionPlan
    var date: String?
    var value: Double
    var sets: [LoggedSet]

    var id: String { "\(cycleIndex):\(order)" }
}

/// The heaviest ticked set for an exact number of reps, and the day it was first lifted.
struct PersonalBest: Equatable, Sendable {
    var weight: Double
    var date: String?
}

extension RecordEntry {
    /// Whether a set reached its plan: at least the planned reps and weight (more is fine).
    static func meetsPlan(_ set: LoggedSet, _ plan: PlannedSet) -> Bool {
        (set.r ?? 0) >= plan.r && (set.w ?? 0) >= plan.w
    }

    /// Every set ticked and at least the planned number of sets; main lifts also reach the
    /// planned reps and weight in every set. For accessory work, ticking all sets is enough.
    var isAsPrescribed: Bool {
        guard !sets.isEmpty, sets.allSatisfy(\.isDone) else { return false }
        guard let p = prescription else { return true }
        if sets.count < p.sets { return false }
        if kind != .main { return true }
        return sets.enumerated().allSatisfy { i, set in
            let plan: PlannedSet
            if let perSet = p.perSet, !perSet.isEmpty {
                plan = i < perSet.count ? perSet[i] : perSet[perSet.count - 1]
            } else {
                plan = PlannedSet(w: p.weight, r: p.reps)
            }
            return Self.meetsPlan(set, plan)
        }
    }

    var isNotDone: Bool { !sets.contains(where: \.isDone) }
}

extension SessionRecord {
    /// The lines of the history list: one per main lift, one for the accessory group, one per added exercise.
    var rows: [WorkoutRow] {
        func status(_ entries: [RecordEntry]) -> WorkoutStatus {
            if entries.allSatisfy(\.isAsPrescribed) { return .asPrescribed }
            if entries.allSatisfy(\.isNotDone) { return .notDone }
            return .otherwise
        }
        let main = entries.filter { $0.kind == .main }
        let group = entries.filter { $0.kind == .secondary && $0.added != true }
        let added = entries.filter { $0.kind == .secondary && $0.added == true }
        var rows = main.map { WorkoutRow(id: "m-\($0.exerciseId)", name: $0.name, status: status([$0])) }
        if !group.isEmpty {
            rows.append(WorkoutRow(id: "group", name: self.group.map { "Accessory work \($0)" } ?? "Accessory work", status: status(group)))
        }
        rows += added.map { WorkoutRow(id: "a-\($0.exerciseId)", name: $0.name, status: status([$0])) }
        return rows
    }
}

extension TrainingData {
    /// Every finished workout across all cycles, newest first (by cycle and position in the plan,
    /// which also works for records without a date).
    var finishedWorkouts: [FinishedWorkout] {
        let all = cycles.enumerated().flatMap { index, cycle in
            cycle.finishedSessions.map { FinishedWorkout(cycleIndex: index, plan: $0.plan, record: $0.record) }
        }
        return Array(all.reversed())
    }

    /// The exercises with a history, main lifts of the current cycle first, then by name.
    var exercisesWithHistory: [CatalogExercise] {
        var done = Set<String>()
        for cycle in cycles {
            for record in cycle.finished.values {
                for entry in record.entries where entry.sets.contains(where: \.isDone) {
                    done.insert(entry.exerciseId)
                }
            }
        }
        let mains = (currentCycle?.primaries ?? []).compactMap { $0 }
        let main = mains.compactMap(exercise)
        let others = catalog.filter { !mains.contains($0.id) && done.contains($0.id) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return main + others
    }

    // MARK: Correcting a finished workout

    /// Changes a finished record. A re-test result from before the web app's 0.20.0 is fixed first,
    /// so a correction can't change the next cycle's 1RM.
    mutating func updateRecord(cycle: Int, key: String, _ change: (inout SessionRecord) -> Void) {
        guard cycles.indices.contains(cycle), var record = cycles[cycle].finished[key] else { return }
        for index in record.entries.indices where record.entries[index].retest == true && !record.entries[index].hasResult {
            let first = record.entries[index].sets.first
            record.entries[index].result = first?.isDone == true ? first?.w : nil
            record.entries[index].hasResult = true
        }
        change(&record)
        cycles[cycle].finished[key] = record
    }

    // MARK: The catalog

    mutating func editExercise(_ id: String, name: String, bodyweight: Bool) {
        guard let index = catalog.firstIndex(where: { $0.id == id }) else { return }
        catalog[index].name = name
        catalog[index].bodyweight = bodyweight ? true : nil
    }

    /// Why an exercise can't be deleted (a main lift, or in accessory groups of the current program); nil if it can.
    func deleteBlocker(_ id: String) -> String? {
        if cycles.contains(where: { $0.primaries.contains(id) }) { return "This is a main lift, so it can't be deleted." }
        guard let cycle = currentCycle else { return nil }
        let variant = cycle.variant
        let groups = variant.groups.filter { group in groupList(program: variant.id, group: group).contains { $0.id == id } }
        return groups.isEmpty ? nil : "Used in group \(groups.joined(separator: ", ")). Remove it there before deleting."
    }

    /// Deletes an exercise from the catalog and every accessory group. Finished workouts keep it.
    mutating func deleteExercise(_ id: String) {
        catalog.removeAll { $0.id == id }
        for program in groups.keys {
            for group in groups[program, default: [:]].keys {
                groups[program]?[group]?.removeAll { $0.id == id }
            }
        }
    }
}

enum ExerciseStats {
    /// Heaviest ticked set for exactly 1 … `maxReps` reps; index 0 is the 1RM. nil = never done.
    /// History must be oldest first: a repeat of the same weight keeps the first date.
    static func bestByReps(_ history: [ExerciseHistoryEntry], maxReps: Int = 5) -> [PersonalBest?] {
        var best = [PersonalBest?](repeating: nil, count: maxReps)
        for entry in history {
            for set in entry.sets {
                guard let r = set.r, r >= 1, r <= maxReps else { continue }
                let w = set.w ?? 0
                if best[r - 1] == nil || w > best[r - 1]!.weight {
                    best[r - 1] = PersonalBest(weight: w, date: entry.date)
                }
            }
        }
        return best
    }

    /// The best value of each finished session, oldest first. Main-lift and accessory entries of
    /// the same session count together.
    static func progress(_ history: [ExerciseHistoryEntry], metric: ProgressMetric) -> [ProgressPoint] {
        let value: (LoggedSet) -> Double = switch metric {
        case .weight: { $0.w ?? 0 }
        case .reps: { Double($0.r ?? 0) }
        case .volume: { ($0.w ?? 0) * Double($0.r ?? 0) }
        }
        var points: [ProgressPoint] = []
        for entry in history {
            let best = entry.sets.map(value).max() ?? 0
            if let index = points.firstIndex(where: { $0.cycleIndex == entry.cycleIndex && $0.order == entry.order }) {
                if best > points[index].value {
                    points[index].value = best
                    points[index].sets = entry.sets
                }
            } else {
                points.append(ProgressPoint(cycleIndex: entry.cycleIndex, order: entry.order, plan: entry.plan, date: entry.date, value: best, sets: entry.sets))
            }
        }
        return points
    }

    /// Runs of neighbouring sets with the same reps, weight and done state.
    static func groupSets(_ sets: [LoggedSet]) -> [(set: LoggedSet, count: Int)] {
        var groups: [(set: LoggedSet, count: Int)] = []
        for set in sets {
            if let last = groups.last, last.set.r == set.r, (last.set.w ?? 0) == (set.w ?? 0), last.set.isDone == set.isDone {
                groups[groups.count - 1].count += 1
            } else {
                groups.append((set, 1))
            }
        }
        return groups
    }
}

// MARK: - Settings

/// A new accessory exercise in a group starts with this prescription.
let defaultGroupEntry = (sets: 3, reps: 10, weight: 0.0, rest: defaultRestSeconds)

extension TrainingData {
    /// Ends the current cycle here: an open session is finished as it is, nothing else is lost.
    mutating func abortCycle(now: Date = .now) {
        finishOpenSession(on: TrainingDay.today(now))
        updateCurrentCycle {
            $0.timer = nil
            $0.abortedAt = TrainingDay.today(now)
        }
    }

    /// Changes the current cycle's main lifts and 1RMs (only before it has started).
    /// Returns what is missing, or nil when saved.
    @discardableResult
    mutating func setMainLifts(_ rows: [MainLiftRow]) -> String? {
        if let error = MainLiftRow.error(rows) { return error }
        guard currentCycle?.hasStarted == false else { return "The cycle has started; its main lifts are fixed." }
        updateCurrentCycle { cycle in
            cycle.primaries = rows.map(\.id)
            var oneRM: [String: Double] = [:]
            for row in rows {
                if let id = row.id, let value = row.oneRM { oneRM[id] = value }
            }
            cycle.oneRM = oneRM
        }
        return nil
    }

    /// Moves the current cycle's start (only before it has started).
    mutating func setStartDate(_ day: String) {
        guard currentCycle?.hasStarted == false else { return }
        updateCurrentCycle { $0.startDate = day }
    }

    /// Adds an exercise to the catalog; returns its id.
    @discardableResult
    mutating func addExercise(name: String, bodyweight: Bool) -> String {
        let id = UUID().uuidString.lowercased()
        catalog.append(CatalogExercise(id: id, name: name.trimmingCharacters(in: .whitespaces), bodyweight: bodyweight ? true : nil))
        return id
    }

    /// Changes the accessory work of a group of the current program.
    mutating func updateGroup(_ group: String, _ change: (inout [GroupEntry]) -> Void) {
        guard let program = currentCycle?.variant.id else { return }
        var list = groups[program]?[group] ?? []
        change(&list)
        groups[program, default: [:]][group] = list
    }

    mutating func addToGroup(_ group: String, exercise id: String) {
        updateGroup(group) { list in
            guard !list.contains(where: { $0.id == id }) else { return }
            list.append(GroupEntry(id: id, sets: defaultGroupEntry.sets, reps: defaultGroupEntry.reps, weight: defaultGroupEntry.weight, rest: defaultGroupEntry.rest))
        }
    }
}
