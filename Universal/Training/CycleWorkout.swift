import Foundation

/*
 * Working through a session: starting it, logging sets, the exercise in focus, notes, rest times,
 * exercises added during the workout, the rest timer, finishing and cancelling. A port of the web
 * app's session.js and the session screen's logic, kept free of UI so it can be tested.
 */

/// Moments as the web app stores them: "2026-12-08T15:14:19.104Z".
enum TrainingTime {
    private static func formatter(fractionalSeconds: Bool) -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = fractionalSeconds ? [.withInternetDateTime, .withFractionalSeconds] : [.withInternetDateTime]
        return formatter
    }

    static func string(_ date: Date) -> String {
        formatter(fractionalSeconds: true).string(from: date)
    }

    static func date(_ string: String) -> Date? {
        formatter(fractionalSeconds: true).date(from: string) ?? formatter(fractionalSeconds: false).date(from: string)
    }
}

/// A finished exercise in the history: the ticked sets of one exercise in one finished session.
struct ExerciseHistoryEntry: Equatable, Sendable {
    var cycleIndex: Int
    /// Position of the session in its cycle: planned ones in plan order, extra ones after them.
    var order: Int
    var plan: SessionPlan
    var kind: RecordEntry.Kind
    var date: String?
    /// Only the ticked sets.
    var sets: [LoggedSet]
    /// The exercise's comment in that session.
    var note: String? = nil
}

/// Main-lift sets not ticked in a session, for the finish confirmation.
struct UntickedSets: Equatable, Sendable {
    var exerciseId: String
    var missing: Int
    var total: Int
}

extension Cycle {
    /// Sessions before this one that are neither finished nor open: skipped so far.
    func unfinishedBefore(_ plan: SessionPlan) -> [SessionPlan] {
        let sessions = variant.sessions
        guard let index = sessions.firstIndex(where: { $0.key == plan.key }) else { return [] }
        return sessions[..<index].filter { !isFinished($0) && $0.key != active?.key }
    }

    /// The key for the next extra session: "u1", "u2", …
    var nextUnplannedKey: String {
        let keys = Array(finished.keys) + [active?.key].compactMap { $0 }
        let numbers = keys.filter(SessionPlan.isUnplannedKey).compactMap { Int($0.dropFirst()) }
        return "u\((numbers.max() ?? 0) + 1)"
    }

    /// Every finished session, planned ones in plan order, then extra ones.
    var finishedSessions: [(plan: SessionPlan, order: Int, record: SessionRecord)] {
        let planned = variant.sessions.enumerated().compactMap { order, plan in
            finished[plan.key].map { (plan: plan, order: order, record: $0) }
        }
        let extra = finished.keys.filter(SessionPlan.isUnplannedKey)
            .compactMap { key in Int(key.dropFirst()).map { (key, $0) } }
            .sorted { $0.1 < $1.1 }
            .compactMap { key, number in finished[key].map { (plan: SessionPlan.unplanned(key: key), order: 1000 + number, record: $0) } }
        return planned + extra
    }

    /// Main-lift sets not ticked, per lift.
    func untickedSets(_ plan: SessionPlan) -> [UntickedSets] {
        mainLifts(plan).compactMap { lift in
            guard let id = liftID(lift) else { return nil }
            let total = mainSetCount(plan, lift)
            let done = (0..<total).filter { logs[SessionKeys.set(plan.key, id, $0)]?.isDone == true }.count
            return done < total ? UntickedSets(exerciseId: id, missing: total - done, total: total) : nil
        }
    }

    // MARK: Changing the draft

    /// The exercise the open session is at.
    mutating func setCurrent(_ card: String) {
        active?.current = card
    }

    /// Ticks or unticks a set. A tick stores the values shown for it (the plan, unless changed).
    mutating func toggleSet(_ key: String, shown: LoggedSet) {
        let wasDone = logs[key]?.isDone ?? false
        logs[key] = LoggedSet(w: shown.w, r: shown.r, done: !wasDone)
    }

    /// Saves the sets dialog of a card: new number of sets and weight and reps per set (ticks stay).
    mutating func saveSets(sessionKey: String, entry: String, rows: [LoggedSet], previousCount: Int) {
        for i in rows.count..<max(rows.count, previousCount) {
            logs[SessionKeys.set(sessionKey, entry, i)] = nil
        }
        for (i, row) in rows.enumerated() {
            let key = SessionKeys.set(sessionKey, entry, i)
            logs[key] = LoggedSet(w: row.w, r: row.r, done: logs[key]?.done)
        }
        setCounts[SessionKeys.card(sessionKey, entry)] = rows.count
    }

    /// A note of a session (key = session key) or of an exercise (key = card key). Empty removes it.
    mutating func setNote(_ key: String, _ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        notes[key] = trimmed.isEmpty ? nil : text
    }

    mutating func setRest(card: String, seconds: Int) {
        if rest == nil { rest = [:] }
        rest?[card] = seconds
    }

    /// Adds an exercise to a session only.
    mutating func addExtra(_ plan: SessionPlan, _ entry: GroupEntry) {
        if extras == nil { extras = [:] }
        extras?[plan.key, default: []].append(entry)
    }

    /// Removes an exercise added to a session, with everything logged for it.
    mutating func removeExtra(_ plan: SessionPlan, _ id: String) {
        let remaining = sessionExtras(plan).filter { $0.id != id }
        extras?[plan.key] = remaining
        let prefix = SessionKeys.card(plan.key, SessionKeys.secondary(id))
        let own = { (key: String) in key == prefix || key.hasPrefix("\(prefix):") }
        logs = logs.filter { !own($0.key) }
        notes = notes.filter { !own($0.key) }
        setCounts = setCounts.filter { !own($0.key) }
        rest = rest?.filter { !own($0.key) }
        if timer?.card == prefix { timer = nil }
    }

    // MARK: Rest timer (one at a time)

    /// Starts (or restarts) the timer of a card; it replaces any other one.
    mutating func startTimer(card: String, now: Date = .now) {
        timer = RestTimerState(card: card, startedAt: TrainingTime.string(now))
    }

    mutating func pauseTimer(now: Date = .now) {
        guard timer != nil, timer?.pausedAt == nil else { return }
        timer?.pausedAt = TrainingTime.string(now)
    }

    /// Resuming moves the start later by the time spent paused.
    mutating func resumeTimer(now: Date = .now) {
        guard let timer, let paused = timer.pausedAt.flatMap(TrainingTime.date), let started = TrainingTime.date(timer.startedAt) else { return }
        self.timer = RestTimerState(card: timer.card, startedAt: TrainingTime.string(started.addingTimeInterval(now.timeIntervalSince(paused))))
    }

    /// More rest: the timer moves back by `seconds` (never to before its start).
    mutating func addRest(_ seconds: Double = 15, now: Date = .now) {
        guard let timer, timer.pausedAt == nil, let started = TrainingTime.date(timer.startedAt) else { return }
        self.timer?.startedAt = TrainingTime.string(min(started.addingTimeInterval(seconds), now))
    }

    mutating func resetTimer() {
        timer = nil
    }
}

extension TrainingData {
    /// The open session's index in `cycles` and the cycle, for changes.
    private var currentIndex: Int? { cycles.indices.last }

    /// Changes the current cycle.
    mutating func updateCurrentCycle(_ change: (inout Cycle) -> Void) {
        guard let index = currentIndex else { return }
        change(&cycles[index])
    }

    /// Starts a session. An open session (another one) is finished as it is first.
    mutating func startSession(_ plan: SessionPlan, now: Date = .now) {
        guard let index = currentIndex else { return }
        if let open = cycles[index].activePlan, open.key != plan.key {
            finishSession(open, on: TrainingDay.today(now))
        }
        cycles[index].active = ActiveSession(key: plan.key, startedAt: TrainingTime.string(now))
    }

    /// Moves a session from draft to finished.
    mutating func finishSession(_ plan: SessionPlan, on day: String) {
        guard let index = currentIndex else { return }
        cycles[index].finished[plan.key] = buildRecord(cycles[index], plan, finishedAt: day)
        cycles[index].clearDraft(plan)
    }

    /// Throws the open session's draft away; no record is made.
    mutating func cancelSession(_ plan: SessionPlan) {
        updateCurrentCycle { $0.clearDraft(plan) }
    }

    /// Every finished, ticked work of an exercise, oldest cycle first; `kind` limits it to main lifts or accessory work.
    func exerciseHistory(_ id: String, kind: RecordEntry.Kind? = nil) -> [ExerciseHistoryEntry] {
        cycles.enumerated().flatMap { cycleIndex, cycle in
            cycle.finishedSessions.flatMap { plan, order, record in
                record.entries.compactMap { entry -> ExerciseHistoryEntry? in
                    guard entry.exerciseId == id, kind == nil || entry.kind == kind else { return nil }
                    let sets = entry.sets.filter(\.isDone)
                    guard !sets.isEmpty else { return nil }
                    return ExerciseHistoryEntry(cycleIndex: cycleIndex, order: order, plan: plan, kind: entry.kind, date: record.finishedAt, sets: sets, note: entry.note)
                }
            }
        }
    }

    /// The latest earlier time an accessory exercise was done, for the "Last time" line: as accessory
    /// work before this session (extra sessions count too); in an extra session, any earlier time.
    func lastTime(_ id: String, before plan: SessionPlan) -> ExerciseHistoryEntry? {
        guard let cycleIndex = currentIndex, let cycle = currentCycle else { return nil }
        let order = plan.unplanned ? Int.max : (cycle.variant.sessions.firstIndex { $0.key == plan.key } ?? Int.max)
        let earlier = exerciseHistory(id, kind: plan.unplanned ? nil : .secondary).filter {
            $0.cycleIndex < cycleIndex || ($0.cycleIndex == cycleIndex && ($0.order < order || $0.plan.unplanned) && $0.plan.key != plan.key)
        }
        // The latest by date; for equal dates the later one in the list
        return earlier.reduce(nil) { best, entry in
            guard let best else { return entry }
            return (entry.date ?? "") >= (best.date ?? "") ? entry : best
        }
    }
}

// MARK: - Exercise cards

/// One exercise of a session as the session screen shows it: its plan, its sets and what an
/// empty set stands for. The same for main lifts and accessory work.
struct ExerciseCard: Equatable, Identifiable, Sendable {
    /// "w2s3:squat" or "w2s3:+dips".
    var cardKey: String
    var sessionKey: String
    /// The card's part of the keys: the lift id, or "+id" for accessory work.
    var entry: String
    var exerciseId: String
    var name: String
    var isMain: Bool
    var isRetest: Bool
    /// Added during the workout: can be removed.
    var isExtra: Bool
    var bodyweight: Bool
    var prescription: Prescription?
    /// Logged values, one per set (nil = not entered).
    var sets: [LoggedSet]
    /// What an empty value stands for: the plan, else last time.
    var hints: [PlannedSet?]
    /// Rest between sets, in seconds.
    var rest: Int
    var note: String?
    /// Accessory work: the last time it was done.
    var lastTime: ExerciseHistoryEntry?

    var id: String { cardKey }

    /// The values a set shows: what was entered, else its hint. Bodyweight sets have no weight.
    func shown(_ index: Int) -> LoggedSet {
        let set = sets[index]
        let hint = hints[index]
        return LoggedSet(
            w: bodyweight ? 0 : (set.w ?? hint?.w),
            r: set.r ?? hint?.r,
            done: set.done
        )
    }

    /// Whether a set's values differ from its plan, so they are shown under its toggle.
    func deviates(_ index: Int) -> Bool {
        let s = shown(index)
        let hint = hints[index]
        return (s.w ?? 0) != (bodyweight ? 0 : hint?.w ?? 0) || s.r != hint?.r
    }

    /// A ticked set that fell short of its plan.
    func belowPlan(_ index: Int) -> Bool {
        guard let hint = hints[index] else { return false }
        let s = shown(index)
        return (s.r ?? 0) < hint.r || (s.w ?? 0) < (bodyweight ? 0 : hint.w)
    }

    var allDone: Bool { !sets.isEmpty && sets.allSatisfy(\.isDone) }
    var anyDone: Bool { sets.contains(where: \.isDone) }
    /// The first set not ticked.
    var nextSet: Int? { sets.firstIndex { !$0.isDone } }
}

extension TrainingData {
    /// The exercise cards of a session: main lifts first, then accessory work (group, added, logged).
    func cards(_ cycle: Cycle, _ plan: SessionPlan) -> [ExerciseCard] {
        let mains: [ExerciseCard] = cycle.mainLifts(plan).compactMap { lift in
            guard let id = cycle.liftID(lift) else { return nil }
            let prescription = cycle.prescription(lift)
            return card(cycle, plan, entry: id, exerciseId: id, isMain: true, isRetest: lift.retest, prescription: prescription, defaultRest: defaultRestSeconds, last: nil)
        }
        let secondaries: [ExerciseCard] = draftSecondaries(cycle, plan).map { id in
            let entry = sessionEntry(cycle, plan, id)
            return card(
                cycle, plan, entry: SessionKeys.secondary(id), exerciseId: id, isMain: false, isRetest: false,
                prescription: entry.map { Prescription(sets: $0.sets, reps: $0.reps, weight: $0.weight) },
                defaultRest: entry?.rest ?? defaultRestSeconds,
                last: lastTime(id, before: plan)
            )
        }
        return mains + secondaries
    }

    private func card(
        _ cycle: Cycle, _ plan: SessionPlan, entry: String, exerciseId: String, isMain: Bool, isRetest: Bool,
        prescription: Prescription?, defaultRest: Int, last: ExerciseHistoryEntry?
    ) -> ExerciseCard {
        let cardKey = SessionKeys.card(plan.key, entry)
        let count = cycle.setCounts[cardKey] ?? prescription?.sets ?? max(last?.sets.count ?? 3, 1)
        let hints: [PlannedSet?] = (0..<count).map { i in
            if let prescription {
                if let perSet = prescription.perSet, !perSet.isEmpty { return i < perSet.count ? perSet[i] : perSet.last }
                return PlannedSet(w: prescription.weight, r: prescription.reps)
            }
            guard let sets = last?.sets, !sets.isEmpty else { return nil }
            let set = i < sets.count ? sets[i] : sets[sets.count - 1]
            return set.r.map { PlannedSet(w: set.w ?? 0, r: $0) }
        }
        let sets = (0..<count).map { i in
            let log = cycle.logs[SessionKeys.set(plan.key, entry, i)]
            return LoggedSet(w: log?.w, r: log?.r, done: log?.isDone ?? false)
        }
        return ExerciseCard(
            cardKey: cardKey, sessionKey: plan.key, entry: entry, exerciseId: exerciseId, name: exerciseName(exerciseId),
            isMain: isMain, isRetest: isRetest,
            isExtra: !isMain && cycle.sessionExtras(plan).contains { SessionKeys.secondary($0.id) == entry },
            bodyweight: isBodyweight(exerciseId), prescription: prescription, sets: sets, hints: hints,
            rest: cycle.restSeconds(card: cardKey, fallback: defaultRest),
            note: cycle.notes[cardKey], lastTime: last
        )
    }
}

// MARK: - Texts

enum SetText {
    /// "5 @ 80 kg"; "10 reps" without weight.
    static func set(_ s: LoggedSet, unit: Bool = true) -> String {
        let reps = s.r.map(String.init) ?? "–"
        guard let w = s.w, w != 0 else { return "\(reps) reps" }
        return unit ? "\(reps) @ \(Weight.kg(w))" : "\(reps) @ \(Weight.text(w))"
    }

    /// Compact summary of done sets: "3×10 @ 40 kg", "10-9-7 reps", "5 @ 80 kg, 3×3 @ 85 kg".
    static func summary(_ sets: [LoggedSet]) -> String {
        guard !sets.isEmpty else { return "" }
        var groups: [(w: Double, reps: [Int?])] = []
        for s in sets {
            let w = s.w ?? 0
            if let last = groups.last, last.w == w {
                groups[groups.count - 1].reps.append(s.r)
            } else {
                groups.append((w, [s.r]))
            }
        }
        func repsText(_ reps: [Int?]) -> String {
            let texts = reps.map { $0.map(String.init) ?? "–" }
            if texts.count == 1 { return texts[0] }
            return texts.allSatisfy { $0 == texts[0] } ? "\(texts.count)×\(texts[0])" : texts.joined(separator: "-")
        }
        if groups.count == 1, groups[0].w == 0 { return "\(repsText(groups[0].reps)) reps" }
        return groups.map { "\(repsText($0.reps)) @ \(Weight.kg($0.w))" }.joined(separator: ", ")
    }

    /// 125 -> "2:05".
    static func minSec(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: - Rest timer

/// Where a card's rest timer stands at a moment: it runs for rest × sets from its start.
struct RestTimerReading: Equatable, Sendable {
    /// Seconds since the start (standing still while paused); nil when this card's timer doesn't run.
    var elapsed: Double?
    var rest: Int
    var sets: Int
    var paused: Bool

    init(timer: RestTimerState?, card: String, rest: Int, sets: Int, now: Date) {
        self.rest = max(1, rest)
        self.sets = max(1, sets)
        if let timer, timer.card == card, let started = TrainingTime.date(timer.startedAt) {
            let paused = timer.pausedAt.flatMap(TrainingTime.date)
            self.paused = paused != nil
            elapsed = max(0, (paused ?? now).timeIntervalSince(started))
        } else {
            paused = false
            elapsed = nil
        }
    }

    var total: Int { rest * sets }
    var isRunning: Bool { elapsed != nil && !isDone }
    var isDone: Bool {
        guard let elapsed else { return false }
        return elapsed >= Double(total)
    }

    /// The set whose rest is running.
    var index: Int {
        guard let elapsed else { return -1 }
        return min(sets - 1, Int(elapsed / Double(rest)))
    }

    /// Seconds left in the current set's rest.
    var left: Int {
        guard let elapsed else { return 0 }
        return Int((Double(rest) - (elapsed - Double(index * rest))).rounded(.up))
    }

    /// Seconds left of the whole timer.
    var totalLeft: Int {
        guard let elapsed else { return total }
        return max(0, Int((Double(total) - elapsed).rounded(.up)))
    }

    /// How full the segment of a set is, 0 to 1.
    func fill(_ set: Int) -> Double {
        guard let elapsed else { return 0 }
        if isDone || set < index { return 1 }
        if set == index { return (elapsed - Double(index * rest)) / Double(rest) }
        return 0
    }

    /// The moments (seconds from the start) at which a set's rest ends; the last one ends the timer.
    var restEnds: [Int] { (1...sets).map { $0 * rest } }

    /// What to signal between two looks at the timer: a set's rest ended, the whole timer ended, or
    /// one of the last 3 seconds before a set's rest ended. Steps over 3 s (the app was away, or
    /// extra rest moved the timer) signal nothing.
    static func alert(before: Double, after: Double, rest: Int, sets: Int) -> RestAlert? {
        guard rest > 0, sets > 0, after > before, after - before <= 3 else { return nil }
        let ended = { (t: Double) in min(sets, Int(t / Double(rest))) }
        let from = ended(before)
        let to = ended(after)
        if to != from { return to == sets ? .end : .set }
        for k in 1..<max(sets, 1) {
            for left in 1...3 {
                let moment = Double(k * rest - left)
                if before < moment && moment <= after { return .tick }
            }
        }
        return nil
    }
}

enum RestAlert: Equatable, Sendable {
    case tick, set, end
}
