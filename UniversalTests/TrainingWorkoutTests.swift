import Foundation
import Testing
@testable import Universal

/// The sample cycle (Session 2.2 open, bench and squat 4 of 6 sets ticked) at a fixed moment.
private let now = Date(timeIntervalSince1970: 1_796_000_000)
private func sample() -> TrainingData { TrainingData.sample(now: now) }
private func plan(_ data: TrainingData, _ key: String) -> SessionPlan { data.currentCycle!.variant.plan(for: key)! }

struct TrainingWorkoutTests {
    @Test func startingASessionFinishesTheOpenOne() throws {
        var data = sample()
        data.startSession(plan(data, "w2s3"), now: now)
        let cycle = try #require(data.currentCycle)
        #expect(cycle.active?.key == "w2s3")
        #expect(cycle.finished["w2s2"]?.finishedAt == TrainingDay.today(now))
        #expect(cycle.logs.isEmpty)
    }

    @Test func extraSessionKeys() {
        var data = sample()
        #expect(data.currentCycle?.nextUnplannedKey == "u1")
        data.finishSession(plan(data, "w2s2"), on: "2026-12-01")
        data.startSession(.unplanned(key: "u1"), now: now)
        #expect(data.currentCycle?.activePlan?.unplanned == true)
        data.finishSession(.unplanned(key: "u1"), on: "2026-12-02")
        #expect(data.currentCycle?.nextUnplannedKey == "u2")
        #expect(data.currentCycle?.finishedSessions.last?.order == 1001)
        #expect(data.currentCycle?.progress.done == 5, "extra sessions don't count towards the cycle")
    }

    @Test func unfinishedBefore() {
        let data = sample()
        let cycle = data.currentCycle!
        #expect(cycle.unfinishedBefore(plan(data, "w2s3")).isEmpty, "2.2 is open, not skipped")
        #expect(cycle.unfinishedBefore(plan(data, "w3s1")).map(\.key) == ["w2s3"])
    }

    @Test func cardsOfTheOpenSession() throws {
        let data = sample()
        let cards = data.cards(data.currentCycle!, plan(data, "w2s2"))
        #expect(cards.map(\.cardKey) == ["w2s2:bench", "w2s2:squat", "w2s2:+dips", "w2s2:+seal-rows"])
        let bench = cards[0]
        #expect(bench.isMain && bench.sets.count == 6)
        #expect(bench.sets.filter(\.isDone).count == 4)
        #expect(bench.nextSet == 4)
        #expect(bench.shown(5) == LoggedSet(w: 80, r: 4, done: false), "an empty set shows its plan")
        let dips = cards[2]
        #expect(dips.bodyweight == false && dips.prescription?.weight == 0)
        #expect(dips.rest == 90)
        #expect(dips.lastTime?.plan.key == "w1s2")
        #expect(SetText.summary(try #require(dips.lastTime).sets) == "3×10 reps")
    }

    @Test func loggingSets() throws {
        var data = sample()
        let p = plan(data, "w2s2")
        let bench = data.cards(data.currentCycle!, p)[0]
        data.updateCurrentCycle { $0.toggleSet("w2s2:bench:4", shown: bench.shown(4)) }
        #expect(data.currentCycle?.logs["w2s2:bench:4"] == LoggedSet(w: 80, r: 4, done: true))
        data.updateCurrentCycle { $0.toggleSet("w2s2:bench:4", shown: bench.shown(4)) }
        #expect(data.currentCycle?.logs["w2s2:bench:4"]?.isDone == false)

        // The sets dialog: 3 sets left, the third with other values; ticks stay
        let rows = [LoggedSet(w: 80, r: 4), LoggedSet(w: nil, r: nil), LoggedSet(w: 82.5, r: 3)]
        data.updateCurrentCycle { $0.saveSets(sessionKey: "w2s2", entry: "bench", rows: rows, previousCount: 6) }
        let cycle = try #require(data.currentCycle)
        #expect(cycle.setCounts["w2s2:bench"] == 3)
        #expect(cycle.logs["w2s2:bench:3"] == nil)
        #expect(cycle.logs["w2s2:bench:2"] == LoggedSet(w: 82.5, r: 3, done: true))
        let card = data.cards(cycle, p)[0]
        #expect(card.sets.count == 3)
        #expect(card.deviates(2) && !card.deviates(0))
        #expect(card.belowPlan(2), "3 reps where 4 were planned")
    }

    @Test func untickedSetsForTheFinishDialog() {
        let data = sample()
        let unticked = data.currentCycle!.untickedSets(plan(data, "w2s2"))
        #expect(unticked == [UntickedSets(exerciseId: "bench", missing: 2, total: 6), UntickedSets(exerciseId: "squat", missing: 2, total: 6)])
    }

    @Test func notesAndRest() {
        var data = sample()
        data.updateCurrentCycle {
            $0.setNote("w2s2", "Felt good")
            $0.setNote("w2s2:bench", "  ")
            $0.setRest(card: "w2s2:+dips", seconds: 45)
        }
        #expect(data.currentCycle?.notes["w2s2"] == "Felt good")
        #expect(data.currentCycle?.notes["w2s2:bench"] == nil, "a blank note is removed")
        #expect(data.cards(data.currentCycle!, plan(data, "w2s2"))[2].rest == 45)
        data.finishSession(plan(data, "w2s2"), on: "2026-12-12")
        let record = data.currentCycle?.finished["w2s2"]
        #expect(record?.note == "Felt good")
        #expect(record?.entries.first { $0.exerciseId == "dips" }?.rest == 45)
    }

    @Test func addingAndRemovingAnExercise() {
        var data = sample()
        let p = plan(data, "w2s2")
        data.updateCurrentCycle {
            $0.addExtra(p, GroupEntry(id: "pullups", sets: 3, reps: 8, weight: 0, rest: 120))
            $0.logs["w2s2:+pullups:0"] = LoggedSet(w: 0, r: 8, done: true)
            $0.notes["w2s2:+pullups"] = "Strict"
            $0.startTimer(card: "w2s2:+pullups", now: now)
        }
        let cards = data.cards(data.currentCycle!, p)
        #expect(cards.last?.cardKey == "w2s2:+pullups")
        #expect(cards.last?.isExtra == true)
        data.updateCurrentCycle { $0.removeExtra(p, "pullups") }
        let cycle = data.currentCycle!
        #expect(data.cards(cycle, p).count == 4)
        #expect(cycle.logs["w2s2:+pullups:0"] == nil && cycle.notes["w2s2:+pullups"] == nil && cycle.timer == nil)
    }

    @Test func cancellingThrowsTheDraftAway() {
        var data = sample()
        data.updateCurrentCycle { $0.setNote("w2s2", "x") }
        data.cancelSession(plan(data, "w2s2"))
        let cycle = data.currentCycle!
        #expect(cycle.active == nil && cycle.logs.isEmpty && cycle.notes.isEmpty)
        #expect(cycle.finished["w2s2"] == nil)
    }

    @Test func finishedRecordKeepsTheRetestResult() throws {
        var data = sample()
        let retest = try #require(data.currentCycle?.variant.plan(for: "w9s1"))
        data.startSession(retest, now: now)
        let squat = data.cards(data.currentCycle!, retest)[0]
        #expect(squat.isRetest && squat.shown(0).w == 147)
        data.updateCurrentCycle { $0.toggleSet("w9s1:squat:0", shown: LoggedSet(w: 150, r: 1)) }
        data.finishSession(retest, on: "2026-12-20")
        #expect(data.currentCycle?.retestResults()["squat"] == .some(150))
    }
}

struct RestTimerTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func reading(_ timer: RestTimerState?, at seconds: Double) -> RestTimerReading {
        RestTimerReading(timer: timer, card: "w1s1:squat", rest: 60, sets: 3, now: start.addingTimeInterval(seconds))
    }

    @Test func runsForRestTimesSets() {
        var cycle = Cycle(program: nil, options: nil, startDate: "2026-11-16", primaries: [], oneRM: [:])
        #expect(reading(cycle.timer, at: 0).elapsed == nil)
        cycle.startTimer(card: "w1s1:squat", now: start)
        let r = reading(cycle.timer, at: 70)
        #expect(r.index == 1 && r.left == 50 && r.totalLeft == 110)
        #expect(r.fill(0) == 1 && abs(r.fill(1) - 10.0 / 60) < 0.001 && r.fill(2) == 0)
        #expect(reading(cycle.timer, at: 180).isDone)
        #expect(RestTimerReading(timer: cycle.timer, card: "other", rest: 60, sets: 3, now: start).elapsed == nil)
    }

    @Test func pauseResumeAndMoreRest() throws {
        var cycle = Cycle(program: nil, options: nil, startDate: "2026-11-16", primaries: [], oneRM: [:])
        cycle.startTimer(card: "w1s1:squat", now: start)
        cycle.pauseTimer(now: start.addingTimeInterval(30))
        #expect(reading(cycle.timer, at: 100).elapsed == 30, "a paused timer stands still")
        cycle.resumeTimer(now: start.addingTimeInterval(50))
        #expect(reading(cycle.timer, at: 60).elapsed == 40)
        cycle.addRest(15, now: start.addingTimeInterval(60))
        #expect(reading(cycle.timer, at: 60).elapsed == 25)
        cycle.addRest(60, now: start.addingTimeInterval(60))
        #expect(reading(cycle.timer, at: 60).elapsed == 0, "never before its start")
        cycle.resetTimer()
        #expect(cycle.timer == nil)
    }

    @Test func alerts() {
        #expect(RestTimerReading.alert(before: 56.5, after: 57.2, rest: 60, sets: 3) == .tick)
        #expect(RestTimerReading.alert(before: 59.8, after: 60.1, rest: 60, sets: 3) == .set)
        #expect(RestTimerReading.alert(before: 179.9, after: 180.1, rest: 60, sets: 3) == .end)
        #expect(RestTimerReading.alert(before: 176.5, after: 177.2, rest: 60, sets: 3) == nil, "no countdown before the end")
        #expect(RestTimerReading.alert(before: 50, after: 61, rest: 60, sets: 3) == nil, "a jump is no alert")
    }

    @Test func notificationMoments() {
        var data = sample()
        data.updateCurrentCycle { $0.startTimer(card: "w2s2:+dips", now: now) }
        let moments = RestTimerNotifications.moments(data: data, now: now.addingTimeInterval(100))
        #expect(moments.map(\.date) == [now.addingTimeInterval(180), now.addingTimeInterval(270)])
        #expect(moments.last?.title == "Rest timer done")
        data.updateCurrentCycle { $0.pauseTimer(now: now) }
        #expect(RestTimerNotifications.moments(data: data, now: now).isEmpty)
    }
}

struct TrainingTextTests {
    @Test func summaries() {
        let set = { (w: Double, r: Int) in LoggedSet(w: w, r: r, done: true) }
        #expect(SetText.summary([set(0, 10), set(0, 10), set(0, 10)]) == "3×10 reps")
        #expect(SetText.summary([set(0, 10), set(0, 9), set(0, 7)]) == "10-9-7 reps")
        #expect(SetText.summary([set(80, 5), set(85, 3), set(85, 3)]) == "5 @ 80 kg, 2×3 @ 85 kg")
        #expect(SetText.set(LoggedSet(w: 82.5, r: 3)) == "3 @ 82.5 kg")
        #expect(SetText.set(LoggedSet(w: 0, r: 12)) == "12 reps")
        #expect(SetText.minSec(125) == "2:05")
    }

    @Test func moments() throws {
        let date = try #require(TrainingTime.date("2026-12-08T15:14:19.104Z"))
        #expect(abs(date.timeIntervalSince1970 - 1_796_742_859.104) < 0.001)
        #expect(TrainingTime.string(date) == "2026-12-08T15:14:19.104Z")
        #expect(TrainingTime.date("2026-12-08T15:14:19Z") != nil)
    }
}
