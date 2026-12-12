import Foundation

/*
 * What a cycle plans: its program with the options it was started with, the planned sets and
 * weights of each session, the goal and what the next cycle starts from, and its dates.
 * A port of the web app's plan.js.
 */
extension Cycle {
    /// The plan the cycle follows: its program with the options chosen when it was started.
    var variant: ProgramVariant { TrainingProgram.byID(program).variant(options) }

    /// Catalog id of the exercise in a planned main-lift slot; nil = empty slot.
    func liftID(_ lift: PlannedLift) -> String? {
        primaries.indices.contains(lift.slot) ? primaries[lift.slot] : nil
    }

    /// The planned main lifts of a session whose slot has an exercise in this cycle.
    func mainLifts(_ plan: SessionPlan) -> [PlannedLift] {
        plan.lifts.filter { liftID($0) != nil }
    }

    /// The planned weight at a percentage of a lift's number, plus a fixed weight, rounded up to 0.1 kg.
    private func plannedWeight(_ id: String, pct: Double, add: Double) -> Double {
        Weight.roundUp((oneRM[id] ?? 0) * pct / 100 + add)
    }

    /// The planned sets of a main lift: the same for every set unless the plan has a set plan.
    func plannedSets(_ lift: PlannedLift) -> [PlannedSet] {
        guard let id = liftID(lift) else { return [] }
        let specs = lift.setPlan ?? Array(repeating: PlannedLift.SetSpec(reps: lift.reps, pct: lift.pct), count: lift.sets)
        return specs.map { PlannedSet(w: plannedWeight(id, pct: $0.pct, add: lift.add), r: $0.reps, plus: $0.plus) }
    }

    /// The weight of a planned main lift: of its (last) top set.
    func targetWeight(_ lift: PlannedLift) -> Double {
        plannedSets(lift).last?.w ?? 0
    }

    func prescription(_ lift: PlannedLift) -> Prescription {
        Prescription(sets: lift.sets, reps: lift.reps, weight: targetWeight(lift), perSet: lift.setPlan == nil ? nil : plannedSets(lift))
    }

    /// The cycle's goal for a main lift: its re-test single. nil for programs without a re-test.
    func goalWeight(_ id: String) -> Double? {
        guard let slot = primaries.firstIndex(of: id), let retest = variant.retest(slot: slot) else { return nil }
        return plannedWeight(id, pct: retest.lift.pct, add: retest.lift.add)
    }

    /// What the next cycle adds to a main lift's number (programs without a re-test), else nil.
    /// The program's increase is for the training max, so with a 1RM entered it is a little more.
    func suggestedIncrease(_ id: String) -> Double? {
        let variant = variant
        guard let slot = primaries.firstIndex(of: id), let increase = variant.increase, increase.indices.contains(slot) else { return nil }
        return Weight.round1(increase[slot] / variant.maxFactor)
    }

    /// The re-test single of each main lift as it was ticked; nil if not ticked (or not done yet).
    func retestResults() -> [String: Double?] {
        var out: [String: Double?] = [:]
        let variant = variant
        for (slot, id) in primaries.enumerated() {
            guard let id else { continue }
            guard let key = variant.retest(slot: slot)?.plan.key,
                  let entry = finished[key]?.entries.first(where: { $0.kind == .main && $0.retest == true && $0.exerciseId == id })
            else {
                out[id] = .some(nil)
                continue
            }
            if entry.hasResult {
                out[id] = .some(entry.result)
            } else if let first = entry.sets.first, first.isDone {
                out[id] = .some(first.w)
            } else {
                out[id] = .some(nil)
            }
        }
        return out
    }

    /// The number the next cycle starts from, per main lift.
    struct NextNumber: Equatable, Sendable {
        var value: Double
        /// The suggested increase (programs without a re-test).
        var increase: Double?
        /// Whether the re-test was ticked (programs with a re-test); otherwise the number is kept.
        var result: Bool
    }

    func nextCycleNumbers() -> [String: NextNumber] {
        let results = retestResults()
        var out: [String: NextNumber] = [:]
        for case let id? in primaries {
            let current = oneRM[id] ?? 0
            if let increase = suggestedIncrease(id) {
                out[id] = NextNumber(value: Weight.round1(current + increase), increase: increase, result: false)
            } else if let result = results[id] ?? nil {
                out[id] = NextNumber(value: result, increase: nil, result: true)
            } else {
                out[id] = NextNumber(value: current, increase: nil, result: false)
            }
        }
        return out
    }

    func isFinished(_ plan: SessionPlan) -> Bool { finished[plan.key] != nil }

    var isAborted: Bool { abortedAt != nil }

    /// Complete once every session of the last week (the re-tests) is finished.
    var isComplete: Bool {
        guard let last = variant.weeks.last else { return false }
        return last.allSatisfy(isFinished)
    }

    /// Started once a planned session is open or finished; its start date is then fixed.
    var hasStarted: Bool {
        if let active, !SessionPlan.isUnplannedKey(active.key) { return true }
        return finished.keys.contains { !SessionPlan.isUnplannedKey($0) }
    }

    /// The open session, if any.
    var activePlan: SessionPlan? {
        active.flatMap { variant.plan(for: $0.key) }
    }

    /// The first planned session not finished yet.
    var nextSession: SessionPlan? {
        variant.sessions.first { !isFinished($0) }
    }

    /// The week that holds the next unstarted session (the last week once everything is done).
    var currentWeek: Int {
        let weeks = variant.weeks
        if let i = weeks.firstIndex(where: { $0.contains { !isFinished($0) } }) { return i + 1 }
        return weeks.count
    }

    func weekStart(_ week: Int) -> String { TrainingDay.adding((week - 1) * 7, to: startDate) }
    func weekEnd(_ week: Int) -> String { TrainingDay.adding((week - 1) * 7 + 6, to: startDate) }

    /// The cycle's last day: the end of its last week.
    var endDate: String { TrainingDay.adding(variant.weekCount * 7 - 1, to: startDate) }

    /// Finished planned sessions / all planned sessions.
    var progress: (done: Int, total: Int) {
        let sessions = variant.sessions
        return (sessions.filter(isFinished).count, sessions.count)
    }
}

/// Starting a cycle: checks the main-lift rows of the setup screen.
struct MainLiftRow: Equatable, Sendable {
    /// Catalog id; nil = empty slot.
    var id: String?
    var oneRM: Double?

    /// Empty rows for a program: its default lifts, no numbers yet.
    static func empty(for program: TrainingProgram) -> [MainLiftRow] {
        program.defaultLifts.map { MainLiftRow(id: $0, oneRM: nil) }
    }

    /// What is missing: at least one lift, and a 1RM for each picked lift. nil when complete.
    static func error(_ rows: [MainLiftRow]) -> String? {
        let picked = rows.filter { $0.id != nil }
        if picked.isEmpty { return "Pick at least one main lift." }
        if picked.contains(where: { ($0.oneRM ?? 0) <= 0 }) { return "Enter a 1RM for each main lift." }
        return nil
    }
}

extension TrainingData {
    /// The heaviest weight ever logged for an exercise, in any finished session; nil if none.
    func heaviestWeight(_ id: String) -> Double? {
        let weights = cycles.flatMap { cycle in
            cycle.finished.values.flatMap { record in
                record.entries.filter { $0.exerciseId == id }.flatMap { $0.sets.map { $0.w ?? 0 } }
            }
        }
        return weights.max()
    }
}
