import Foundation
import Testing
@testable import Universal

private let now = Date(timeIntervalSince1970: 1_796_000_000)

struct TrainingSettingsTests {
    private func fresh() -> TrainingData {
        .initial(Cycle(program: TrainingProgram.russianMasters.id, options: nil, startDate: "2026-12-14",
                       primaries: ["squat", "bench", "deadlift"], oneRM: ["squat": 140, "bench": 100, "deadlift": 180]))
    }

    @Test func abortingFinishesTheOpenSession() throws {
        var data = TrainingData.sample(now: now)
        data.abortCycle(now: now)
        let cycle = try #require(data.currentCycle)
        #expect(cycle.isAborted && cycle.abortedAt == TrainingDay.today(now))
        #expect(cycle.active == nil && cycle.timer == nil)
        #expect(cycle.finished["w2s2"] != nil)
    }

    @Test func mainLiftsChangeOnlyBeforeTheStart() {
        var data = fresh()
        #expect(data.setMainLifts([MainLiftRow(id: nil, oneRM: nil)]) == "Pick at least one main lift.")
        #expect(data.setMainLifts([MainLiftRow(id: "squat", oneRM: 150), MainLiftRow(id: nil, oneRM: nil), MainLiftRow(id: "deadlift", oneRM: nil)]) == "Enter a 1RM for each main lift.")
        #expect(data.setMainLifts([MainLiftRow(id: "squat", oneRM: 150), MainLiftRow(id: nil, oneRM: nil)]) == nil)
        #expect(data.currentCycle?.primaries == ["squat", nil])
        #expect(data.currentCycle?.oneRM == ["squat": 150])

        data.setStartDate("2026-12-21")
        #expect(data.currentCycle?.startDate == "2026-12-21")

        var started = TrainingData.sample(now: now)
        #expect(started.setMainLifts([MainLiftRow(id: "squat", oneRM: 150)]) != nil)
        let start = started.currentCycle?.startDate
        started.setStartDate("2020-01-01")
        #expect(started.currentCycle?.startDate == start)
    }

    @Test func accessoryGroups() throws {
        var data = fresh()
        #expect(data.groups[TrainingProgram.russianMasters.id]?.keys.sorted() == ["A", "B", "C"])
        data.addToGroup("A", exercise: "dips")
        data.addToGroup("A", exercise: "pullups")
        data.addToGroup("A", exercise: "dips")
        #expect(data.groups[TrainingProgram.russianMasters.id]?["A"]?.map(\.id) == ["dips", "pullups"], "each exercise once")
        #expect(data.groups[TrainingProgram.russianMasters.id]?["A"]?.first == GroupEntry(id: "dips", sets: 3, reps: 10, weight: 0, rest: 120))
        data.updateGroup("A") { $0.move(fromOffsets: [1], toOffset: 0) }
        #expect(data.groups[TrainingProgram.russianMasters.id]?["A"]?.map(\.id) == ["pullups", "dips"])
        data.updateGroup("A") { $0.remove(atOffsets: [0]) }
        #expect(data.groups[TrainingProgram.russianMasters.id]?["A"]?.map(\.id) == ["dips"])

        // The sessions of group A now plan the dips
        let cycle = try #require(data.currentCycle)
        let plan = try #require(cycle.variant.plan(for: "w1s1"))
        #expect(data.cards(cycle, plan).map(\.exerciseId) == ["squat", "deadlift", "dips"])
    }

    @Test func addingExercises() {
        var data = fresh()
        let id = data.addExercise(name: "  Face Pulls ", bodyweight: false)
        #expect(data.exercise(id) == CatalogExercise(id: id, name: "Face Pulls", bodyweight: nil))
        let plank = data.addExercise(name: "Plank", bodyweight: true)
        #expect(data.isBodyweight(plank))
    }
}
