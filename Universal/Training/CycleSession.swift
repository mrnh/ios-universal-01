import Foundation

/*
 * The open session of a cycle: its draft and turning it into a permanent record. A port of the
 * web app's session.js.
 *
 * An open session lives in the cycle's logs, notes and set counts. Finishing it builds a record
 * in `finished` and clears the draft.
 */
enum SessionKeys {
    /// Accessory entries get their own key ("+id"), so a main lift can also be accessory work in the same session.
    static func secondary(_ id: String) -> String { "+\(id)" }
    static func card(_ sessionKey: String, _ entry: String) -> String { "\(sessionKey):\(entry)" }
    static func set(_ sessionKey: String, _ entry: String, _ index: Int) -> String { "\(sessionKey):\(entry):\(index)" }
}

/// Default rest between sets, in seconds.
let defaultRestSeconds = 120
/// Most sets an accessory exercise can have.
let maxAccessorySets = 12

extension Cycle {
    /// Number of sets of a main lift in a session: the program's, unless changed during the session.
    func mainSetCount(_ plan: SessionPlan, _ lift: PlannedLift) -> Int {
        guard let id = liftID(lift) else { return 0 }
        return setCounts[SessionKeys.card(plan.key, id)] ?? lift.sets
    }

    /// The exercises added during a session.
    func sessionExtras(_ plan: SessionPlan) -> [GroupEntry] {
        extras?[plan.key] ?? []
    }

    func restSeconds(card: String, fallback: Int = defaultRestSeconds) -> Int {
        rest?[card] ?? fallback
    }

    /// Main-lift sets ticked / total in the draft.
    func draftProgress(_ plan: SessionPlan) -> (done: Int, total: Int) {
        var done = 0
        var total = 0
        for lift in mainLifts(plan) {
            guard let id = liftID(lift) else { continue }
            for i in 0..<mainSetCount(plan, lift) {
                total += 1
                if logs[SessionKeys.set(plan.key, id, i)]?.isDone == true { done += 1 }
            }
        }
        return (done, total)
    }
}

extension TrainingData {
    /// Catalog ids of the accessory exercises in a draft: its group, the ones added, plus any already logged.
    func draftSecondaries(_ cycle: Cycle, _ plan: SessionPlan) -> [String] {
        var ids = groupList(program: cycle.variant.id, group: plan.group).map(\.id)
        for entry in cycle.sessionExtras(plan) where !ids.contains(entry.id) {
            ids.append(entry.id)
        }
        let keys = Array(cycle.logs.keys) + Array(cycle.setCounts.keys) + Array(cycle.notes.keys)
        for key in keys.sorted() {
            let parts = key.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count >= 2, parts[0] == plan.key, parts[1].hasPrefix("+") else { continue }
            let id = String(parts[1].dropFirst())
            if !ids.contains(id) { ids.append(id) }
        }
        return ids
    }

    /// The prescription of an accessory exercise in a session: its group entry, else the one added there.
    func sessionEntry(_ cycle: Cycle, _ plan: SessionPlan, _ id: String) -> GroupEntry? {
        groupList(program: cycle.variant.id, group: plan.group).first { $0.id == id }
            ?? cycle.sessionExtras(plan).first { $0.id == id }
    }

    /// The permanent record of a session, built from its draft.
    func buildRecord(_ cycle: Cycle, _ plan: SessionPlan, finishedAt: String?) -> SessionRecord {
        // Main lifts: every set is kept, ticked or not; an untouched set stands for the prescription
        let main: [RecordEntry] = cycle.mainLifts(plan).compactMap { lift in
            guard let id = cycle.liftID(lift) else { return nil }
            let planned = cycle.plannedSets(lift)
            let sets = (0..<cycle.mainSetCount(plan, lift)).map { i -> LoggedSet in
                let log = cycle.logs[SessionKeys.set(plan.key, id, i)]
                let target: PlannedSet? = i < planned.count ? planned[i] : planned.last
                return LoggedSet(w: log?.w ?? target?.w, r: log?.r ?? target?.r, done: log?.isDone ?? false)
            }
            let card = SessionKeys.card(plan.key, id)
            return RecordEntry(
                kind: .main, exerciseId: id, name: exerciseName(id), pct: lift.pct, retest: lift.retest,
                // The re-test's new 1RM is fixed now: correcting the workout later doesn't change it
                result: lift.retest && sets.first?.isDone == true ? sets.first?.w : nil,
                hasResult: lift.retest,
                prescription: cycle.prescription(lift).record,
                sets: sets,
                rest: cycle.restSeconds(card: card),
                note: cycle.notes[card].flatMap { $0.isEmpty ? nil : $0 }
            )
        }
        let secondary: [RecordEntry] = draftSecondaries(cycle, plan).map { id in
            let entry = SessionKeys.secondary(id)
            var sets: [LoggedSet] = []
            for i in 0..<maxAccessorySets {
                if let log = cycle.logs[SessionKeys.set(plan.key, entry, i)], log.isDone || log.w != nil || log.r != nil {
                    sets.append(LoggedSet(w: log.w, r: log.r, done: log.isDone))
                }
            }
            let prescription = sessionEntry(cycle, plan, id)
            let card = SessionKeys.card(plan.key, entry)
            return RecordEntry(
                kind: .secondary, exerciseId: id, name: exerciseName(id),
                added: cycle.sessionExtras(plan).contains { $0.id == id } ? true : nil,
                prescription: prescription.map { RecordEntry.Prescription(sets: $0.sets, reps: $0.reps, weight: $0.weight) },
                sets: sets,
                rest: cycle.restSeconds(card: card, fallback: prescription?.rest ?? defaultRestSeconds),
                note: cycle.notes[card].flatMap { $0.isEmpty ? nil : $0 }
            )
        }
        return SessionRecord(
            finishedAt: finishedAt,
            group: plan.group,
            note: cycle.notes[plan.key].flatMap { $0.isEmpty ? nil : $0 },
            entries: main + secondary
        )
    }
}

extension Cycle {
    /// Deletes everything kept for a session's draft and closes it.
    mutating func clearDraft(_ plan: SessionPlan) {
        let own = { (key: String) in key == plan.key || key.hasPrefix("\(plan.key):") }
        logs = logs.filter { !own($0.key) }
        notes = notes.filter { !own($0.key) }
        setCounts = setCounts.filter { !own($0.key) }
        rest = rest?.filter { !own($0.key) }
        extras?[plan.key] = nil
        if active?.key == plan.key { active = nil }
        if let timer, own(timer.card) { self.timer = nil }
    }
}

extension TrainingData {
    /// Moves the current cycle's open session (if any) from draft to finished, as it is.
    mutating func finishOpenSession(on day: String) {
        guard let index = cycles.indices.last, let plan = cycles[index].activePlan else { return }
        cycles[index].finished[plan.key] = buildRecord(cycles[index], plan, finishedAt: day)
        cycles[index].clearDraft(plan)
    }

    /// Starts a new cycle after the current one, which stays in the history; an open session is finished as it is.
    mutating func startCycle(_ cycle: Cycle, today: String = TrainingDay.today()) {
        finishOpenSession(on: today)
        if let index = cycles.indices.last { cycles[index].timer = nil }
        let program = TrainingProgram.byID(cycle.program)
        var lists = groups[program.id] ?? [:]
        for group in program.variant(cycle.options).groups where lists[group] == nil {
            lists[group] = []
        }
        groups[program.id] = lists
        cycles.append(cycle)
    }
}
