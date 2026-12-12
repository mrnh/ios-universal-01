import Foundation

extension TrainingData {
    /// Sample data for previews and UI tests: a Russian Masters cycle in its second week, with four
    /// finished sessions and Session 2.2 open. Dates are relative to `now`.
    static func sample(now: Date = .now) -> TrainingData {
        // Session 2.2 is planned for day 9, so the cycle started 9 days ago
        let start = TrainingDay.adding(-9, to: TrainingDay.today(now))
        let day = { (n: Int) in TrainingDay.adding(n, to: start) }

        func main(_ id: String, _ name: String, _ sets: Int, _ reps: Int, _ weight: Double) -> RecordEntry {
            RecordEntry(
                kind: .main, exerciseId: id, name: name, pct: 80, retest: false,
                prescription: .init(sets: sets, reps: reps, weight: weight),
                sets: Array(repeating: LoggedSet(w: weight, r: reps, done: true), count: sets), rest: 120
            )
        }
        func accessory(_ entry: GroupEntry, _ name: String) -> RecordEntry {
            RecordEntry(
                kind: .secondary, exerciseId: entry.id, name: name,
                prescription: .init(sets: entry.sets, reps: entry.reps, weight: entry.weight),
                sets: Array(repeating: LoggedSet(w: entry.weight, r: entry.reps, done: true), count: entry.sets), rest: entry.rest
            )
        }

        let groupA = [GroupEntry(id: "overhead-press", sets: 3, reps: 8, weight: 40, rest: 90), GroupEntry(id: "pullups", sets: 3, reps: 8, weight: 0, rest: 120)]
        let groupB = [GroupEntry(id: "dips", sets: 3, reps: 10, weight: 0, rest: 90), GroupEntry(id: "seal-rows", sets: 3, reps: 10, weight: 30, rest: 90)]
        let groupC = [GroupEntry(id: "bulgarian-split-squat", sets: 3, reps: 8, weight: 20, rest: 90), GroupEntry(id: "nordic-curls", sets: 3, reps: 5, weight: 0, rest: 120)]
        let names = Dictionary(uniqueKeysWithValues: defaultCatalog.map { ($0.id, $0.name) })
        let accessories = { (list: [GroupEntry]) in list.map { accessory($0, names[$0.id] ?? $0.id) } }

        var cycle = Cycle(
            id: "sample-cycle",
            program: TrainingProgram.russianMasters.id,
            options: nil,
            startDate: start,
            primaries: ["squat", "bench", "deadlift"],
            oneRM: ["squat": 140, "bench": 100, "deadlift": 180]
        )
        cycle.finished = [
            "w1s1": SessionRecord(finishedAt: day(0), group: "A", entries: [main("squat", "Squat", 6, 3, 112), main("deadlift", "Deadlift", 6, 2, 144)] + accessories(groupA)),
            "w1s2": SessionRecord(finishedAt: day(2), group: "B", entries: [main("bench", "Bench Press", 6, 3, 80), main("squat", "Squat", 6, 2, 112)] + accessories(groupB)),
            "w1s3": SessionRecord(finishedAt: day(4), group: "C", entries: [main("deadlift", "Deadlift", 6, 3, 144), main("bench", "Bench Press", 6, 2, 80)] + accessories(groupC)),
            "w2s1": SessionRecord(finishedAt: day(7), group: "A", entries: [main("squat", "Squat", 6, 4, 112), main("deadlift", "Deadlift", 6, 2, 144)] + accessories(groupA)),
        ]
        cycle.logs = Dictionary(uniqueKeysWithValues: (0..<4).flatMap { i in
            [("w2s2:bench:\(i)", LoggedSet(w: 80, r: 4, done: true)), ("w2s2:squat:\(i)", LoggedSet(w: 112, r: 2, done: true))]
        })
        cycle.active = ActiveSession(key: "w2s2", startedAt: now.addingTimeInterval(-20 * 60).ISO8601Format())

        var catalog = defaultCatalog
        for index in catalog.indices where ["nordic-curls", "reverse-nordic-curls", "tuck-ups", "v-ups"].contains(catalog[index].id) {
            catalog[index].bodyweight = true
        }
        return TrainingData(
            version: currentVersion,
            catalog: catalog,
            groups: [TrainingProgram.russianMasters.id: ["A": groupA, "B": groupB, "C": groupC]],
            cycles: [cycle]
        )
    }
}
