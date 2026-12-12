import Foundation
import Testing
@testable import Universal

private let now = Date(timeIntervalSince1970: 1_796_000_000)

private func entry(_ kind: RecordEntry.Kind = .main, sets: [LoggedSet], prescription: RecordEntry.Prescription? = .init(sets: 3, reps: 5, weight: 100), added: Bool? = nil) -> RecordEntry {
    RecordEntry(kind: kind, exerciseId: "squat", name: "Squat", added: added, prescription: prescription, sets: sets, rest: nil)
}

private func set(_ w: Double, _ r: Int, _ done: Bool = true) -> LoggedSet { LoggedSet(w: w, r: r, done: done) }

struct TrainingHistoryTests {
    @Test func asPrescribed() {
        #expect(entry(sets: [set(100, 5), set(100, 5), set(100, 5)]).isAsPrescribed)
        #expect(entry(sets: [set(102.5, 6), set(100, 5), set(100, 5)]).isAsPrescribed, "more is fine")
        #expect(!entry(sets: [set(100, 4), set(100, 5), set(100, 5)]).isAsPrescribed, "fewer reps")
        #expect(!entry(sets: [set(100, 5), set(100, 5)]).isAsPrescribed, "fewer sets")
        #expect(!entry(sets: [set(100, 5), set(100, 5), set(100, 5, false)]).isAsPrescribed, "a set not ticked")
        #expect(entry(.secondary, sets: [set(20, 3), set(20, 3), set(20, 3)]).isAsPrescribed, "accessory work: ticking is enough")
        let perSet = RecordEntry.Prescription(sets: 3, reps: 5, weight: 46, perSet: [PlannedSet(w: 36, r: 5), PlannedSet(w: 41, r: 5), PlannedSet(w: 46, r: 5, plus: true)])
        #expect(entry(sets: [set(36, 5), set(41, 5), set(46, 8)], prescription: perSet).isAsPrescribed)
        #expect(!entry(sets: [set(36, 5), set(40, 5), set(46, 8)], prescription: perSet).isAsPrescribed)
        #expect(entry(sets: [set(100, 5, false)]).isNotDone)
    }

    @Test func historyRows() {
        let record = SessionRecord(finishedAt: "2026-12-01", group: "B", entries: [
            entry(sets: [set(100, 5), set(100, 5), set(100, 5)]),
            entry(.secondary, sets: [set(20, 3)], prescription: nil),
            entry(.secondary, sets: [set(20, 3, false)], prescription: nil),
            entry(.secondary, sets: [], prescription: nil, added: true),
        ])
        #expect(record.rows.map(\.id) == ["m-squat", "group", "a-squat"])
        #expect(record.rows.map(\.status) == [.asPrescribed, .otherwise, .notDone])
        #expect(record.rows[1].name == "Accessory work B")
    }

    @Test func finishedWorkoutsNewestFirst() {
        var data = TrainingData.sample(now: now)
        data.startCycle(Cycle(program: "smolov-jr", options: nil, startDate: "2026-12-14", primaries: ["bench"], oneRM: ["bench": 100]), today: "2026-12-12")
        let workouts = data.finishedWorkouts
        #expect(workouts.map(\.plan.key) == ["w2s2", "w2s1", "w1s3", "w1s2", "w1s1"])
        #expect(workouts.allSatisfy { $0.cycleIndex == 0 })
        #expect(data.exercisesWithHistory.first?.id == "bench", "the current cycle's main lifts first")
        #expect(data.exercisesWithHistory.map(\.id).contains("dips"))
    }

    @Test func personalBests() {
        let plan = SessionPlan.unplanned(key: "u1")
        let history = [
            ExerciseHistoryEntry(cycleIndex: 0, order: 0, plan: plan, kind: .main, date: "2026-11-01", sets: [set(100, 5), set(110, 3)]),
            ExerciseHistoryEntry(cycleIndex: 0, order: 1, plan: plan, kind: .main, date: "2026-11-08", sets: [set(110, 3), set(120, 1), set(100, 7)]),
        ]
        let best = ExerciseStats.bestByReps(history)
        #expect(best[0] == PersonalBest(weight: 120, date: "2026-11-08"))
        #expect(best[1] == nil)
        #expect(best[2] == PersonalBest(weight: 110, date: "2026-11-01"), "a repeat keeps the first date")
        #expect(best[4] == PersonalBest(weight: 100, date: "2026-11-01"))
    }

    @Test func progressPoints() {
        let plan = SessionPlan.unplanned(key: "u1")
        let history = [
            ExerciseHistoryEntry(cycleIndex: 0, order: 0, plan: plan, kind: .main, date: "2026-11-01", sets: [set(100, 5), set(110, 3)]),
            // The same session as accessory work: counts together
            ExerciseHistoryEntry(cycleIndex: 0, order: 0, plan: plan, kind: .secondary, date: "2026-11-01", sets: [set(60, 12)]),
            ExerciseHistoryEntry(cycleIndex: 0, order: 1, plan: plan, kind: .main, date: "2026-11-08", sets: [set(115, 2)]),
        ]
        #expect(ExerciseStats.progress(history, metric: .weight).map(\.value) == [110, 115])
        #expect(ExerciseStats.progress(history, metric: .reps).map(\.value) == [12, 2])
        #expect(ExerciseStats.progress(history, metric: .volume).map(\.value) == [720, 230])
    }

    @Test func groupedSets() {
        let groups = ExerciseStats.groupSets([set(80, 4), set(80, 4), set(80, 3), set(80, 3, false)])
        #expect(groups.map(\.count) == [2, 1, 1])
    }

    @Test func correctingAWorkoutFixesAnOldRetestFirst() throws {
        var data = TrainingData.sample(now: now)
        data.cycles[0].finished["w9s1"] = SessionRecord(entries: [
            RecordEntry(kind: .main, exerciseId: "squat", name: "Squat", retest: true, prescription: nil, sets: [set(147, 1)], rest: nil),
        ])
        data.updateRecord(cycle: 0, key: "w9s1") { $0.entries[0].sets[0].w = 200 }
        let retest = try #require(data.cycles[0].finished["w9s1"]?.entries.first)
        #expect(retest.hasResult && retest.result == 147, "the 1RM stays what it was when finished")
        #expect(retest.sets[0].w == 200)
        #expect(data.currentCycle?.retestResults()["squat"] == .some(147))
    }

    @Test func editingAndDeletingExercises() {
        var data = TrainingData.sample(now: now)
        data.editExercise("dips", name: "Ring Dips", bodyweight: true)
        #expect(data.exerciseName("dips") == "Ring Dips" && data.isBodyweight("dips"))
        #expect(data.deleteBlocker("squat") != nil, "a main lift")
        #expect(data.deleteBlocker("dips")?.contains("group B") == true)
        #expect(data.deleteBlocker("tuck-ups") == nil)
        data.deleteExercise("dips")
        #expect(data.exercise("dips") == nil)
        #expect(data.groups["russian-masters"]?["B"]?.map(\.id) == ["seal-rows"])
        #expect(data.cycles[0].finished["w1s2"]?.entries.contains { $0.exerciseId == "dips" } == true, "finished workouts keep it")
    }
}
