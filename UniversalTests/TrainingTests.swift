import Foundation
import Testing
@testable import Universal

// Ported from the web app's tests (programs, engine, Smolov Jr, current week), with planned
// weights always rounded up to the next 0.1 kg.

private func cycle(
    _ program: TrainingProgram = .russianMasters,
    options: CycleOptions? = nil,
    oneRM: [String: Double],
    primaries: [String?]? = nil,
    start: String = "2026-11-16"
) -> Cycle {
    Cycle(program: program.id, options: options, startDate: start, primaries: primaries ?? program.defaultLifts, oneRM: oneRM)
}

private let rm = cycle(oneRM: ["squat": 200, "bench": 140, "deadlift": 240])

private func w531(_ options: CycleOptions, oneRM: [String: Double] = ["overhead-press": 60, "deadlift": 180, "bench": 100, "squat": 140]) -> Cycle {
    cycle(.wendler531, options: options, oneRM: oneRM)
}

private func retests(_ variant: ProgramVariant) -> [String] {
    variant.sessions.flatMap { s in s.lifts.filter(\.retest).map { "\(s.key):\($0.slot)" } }
}

struct TrainingProgramTests {
    @Test(arguments: TrainingProgram.all.flatMap(\.allVariants).indices)
    func everyVariantIsConsistent(index: Int) {
        let variant = TrainingProgram.all.flatMap(\.allVariants)[index]
        #expect(!variant.sessions.isEmpty)
        #expect(Set(variant.sessions.map(\.key)).count == variant.sessions.count)
        for (w, week) in variant.weeks.enumerated() {
            for (i, session) in week.enumerated() {
                #expect(session.week == w + 1 && session.session == i + 1 && session.key == "w\(w + 1)s\(i + 1)")
            }
        }
        for session in variant.sessions {
            for lift in session.lifts {
                #expect(lift.slot < variant.program.defaultLifts.count)
                for pct in (lift.setPlan?.map(\.pct) ?? [lift.pct]) {
                    #expect(pct > 0 && pct <= 105)
                }
            }
        }
    }

    @Test func russianMasters() {
        let p = TrainingProgram.russianMasters.variant()
        #expect(p.weekCount == 9)
        #expect(p.sessions.count == 27)
        #expect(p.groups == ["A", "B", "C"])
        #expect(retests(p).map { String($0.prefix(4)) } == ["w9s1", "w9s2", "w9s3"])
        #expect(p.weeks[0][0].lifts[1] == PlannedLift(slot: 2, sets: 6, reps: 2, pct: 80))
    }

    @Test func russianSquat() {
        let program = TrainingProgram.russianSquat
        #expect(program.variant(CycleOptions(days: 2)).weekCount == 9)
        #expect(program.variant(CycleOptions(days: 3)).weekCount == 6)
        for days in [2, 3] {
            let v = program.variant(CycleOptions(days: days))
            #expect(v.sessions.count == 18)
            #expect(retests(v) == ["\(v.sessions.last!.key):0"])
        }
        #expect(program.variant().sessions.prefix(4).map(\.group) == ["A", "B", "A", "B"])
    }

    @Test func wendler531() {
        let program = TrainingProgram.wendler531
        #expect(program.variant(CycleOptions(days: 4)).weekCount == 4)
        #expect(program.variant(CycleOptions(days: 3)).weeks.map(\.count) == [3, 3, 3, 3, 3, 1])
        let v = program.variant(CycleOptions(days: 4, trainingMax: false))
        let sets = { (week: Int) in v.weeks[week][0].lifts[0].setPlan! }
        #expect(sets(0).map(\.pct) == [65, 75, 85])
        #expect(sets(2).map(\.reps) == [5, 3, 1])
        #expect((0..<4).map { sets($0).last!.plus } == [true, true, true, false])
        #expect(program.variant(CycleOptions(trainingMax: true)).weeks[0][0].lifts[0].setPlan!.last!.pct == 76.5)
        #expect(program.variant().maxFactor == 0.9)
        #expect(program.variant(CycleOptions(trainingMax: false)).maxFactor == 1)
        #expect(program.variant().weeks[0].map(\.group) == ["A", "B", "C", "D"])
        #expect(retests(program.variant()).isEmpty)
    }

    @Test func smolovJr() {
        let program = TrainingProgram.smolovJr
        #expect(program.variant(CycleOptions(test: false)).sessions.count == 12)
        #expect(program.variant(CycleOptions(test: true)).weekCount == 4)
        #expect(program.allVariants.count == 2)
        #expect(program.facts == ["12 to 13 sessions (3 to 4 weeks)", "1 main lift"])
        #expect(program.variant(CycleOptions(test: true)).sessionsPerWeekText == "4")
    }

    @Test func facts() {
        #expect(TrainingProgram.russianMasters.facts == ["27 sessions (9 weeks)", "3 main lifts"])
        #expect(TrainingProgram.russianSquat.facts == ["18 sessions (6 to 9 weeks)", "1 main lift"])
        #expect(TrainingProgram.wendler531.facts == ["16 sessions (4 to 6 weeks)", "4 main lifts"])
        #expect(TrainingProgram.wendler531.variant(CycleOptions(days: 3)).sessionsPerWeekText == "3")
    }

    @Test func unknownProgramIsTheDefault() {
        #expect(TrainingProgram.byID(nil).id == "russian-masters")
        #expect(TrainingProgram.byID("gone").id == "russian-masters")
    }
}

struct TrainingWeightTests {
    @Test func roundsUpToTenths() {
        #expect(Weight.roundUp(85.62) == 85.7)
        #expect(Weight.roundUp(85.6) == 85.6)
        #expect(Weight.roundUp(85) == 85)
        #expect(Weight.roundUp(143 * 0.8) == 114.4, "no extra step from float noise")
        #expect(Weight.roundUp(0.1 * 3 * 100) == 30)
        #expect(Weight.roundUp(80 * 1.05) == 84)
    }

    @Test func text() {
        #expect(Weight.text(nil) == "–")
        #expect(Weight.text(128.25) == "128.3")
        #expect(Weight.text(54) == "54")
        #expect(Weight.kg(72.5) == "72.5 kg")
    }

    @Test func parse() {
        #expect(Weight.parse("72,5") == 72.5)
        #expect(Weight.parse(" 100 ") == 100)
        #expect(Weight.parse("") == nil)
        #expect(Weight.parse("abc") == nil)
    }
}

struct TrainingPlanTests {
    @Test func russianMastersWeights() {
        let plan = rm.variant.weeks[0][0]
        let squat = plan.lifts[0]
        #expect(rm.plannedSets(squat) == Array(repeating: PlannedSet(w: 160, r: 3), count: 6))
        #expect(rm.prescription(squat) == Prescription(sets: 6, reps: 3, weight: 160))
        #expect(rm.targetWeight(plan.lifts[1]) == 192, "slot 2 = deadlift")
        #expect(rm.goalWeight("squat") == 210)
        #expect(rm.goalWeight("deadlift") == 252)
        let odd = cycle(oneRM: ["squat": 143, "bench": 100, "deadlift": 100])
        #expect(odd.targetWeight(odd.variant.weeks[0][0].lifts[0]) == 114.4)
    }

    @Test func emptySlot() {
        let c = cycle(oneRM: ["squat": 200], primaries: ["squat", nil, nil])
        #expect(c.mainLifts(c.variant.weeks[0][0]).count == 1)
        #expect(c.nextCycleNumbers().keys.sorted() == ["squat"])
    }

    @Test func wendlerWeights() {
        let c = w531(CycleOptions(days: 4, trainingMax: true))
        let lift = c.variant.weeks[0][0].lifts[0] // overhead press, 60 kg; training max 54
        #expect(c.plannedSets(lift) == [PlannedSet(w: 35.1, r: 5), PlannedSet(w: 40.5, r: 5), PlannedSet(w: 45.9, r: 5, plus: true)])
        #expect(c.prescription(lift).text() == "5 / 5 / 5+ @ 35.1 / 40.5 / 45.9 kg")
        let full = w531(CycleOptions(days: 4, trainingMax: false))
        #expect(full.plannedSets(full.variant.weeks[0][0].lifts[0]).map(\.w) == [39, 45, 51])
        #expect(c.goalWeight("squat") == nil)
    }

    @Test func smolovWeights() {
        let sets = { (c: Cycle, week: Int, session: Int) in c.plannedSets(c.variant.weeks[week - 1][session - 1].lifts[0]) }
        let small = cycle(.smolovJr, options: CycleOptions(increase: 2.5, test: true), oneRM: ["bench": 100])
        #expect(sets(small, 1, 1)[0] == PlannedSet(w: 70, r: 6))
        #expect(sets(small, 2, 1)[0].w == 72.5)
        #expect(sets(small, 3, 4)[0].w == 90)
        let standard = cycle(.smolovJr, options: CycleOptions(increase: 5, test: true), oneRM: ["bench": 100])
        #expect(sets(standard, 2, 1)[0].w == 75)
        #expect(sets(standard, 3, 4).count == 10)
        #expect(sets(cycle(.smolovJr, options: CycleOptions(increase: 0, test: true), oneRM: ["bench": 100]), 3, 1)[0].w == 70)
    }

    @Test func smolovNextCycle() {
        let withTest = cycle(.smolovJr, options: CycleOptions(test: true), oneRM: ["bench": 100])
        #expect(withTest.goalWeight("bench") == 100)
        #expect(withTest.suggestedIncrease("bench") == nil)
        #expect(withTest.nextCycleNumbers()["bench"] == Cycle.NextNumber(value: 100, increase: nil, result: false))
        let without = cycle(.smolovJr, options: CycleOptions(test: false), oneRM: ["bench": 100])
        #expect(without.goalWeight("bench") == nil)
        #expect(without.nextCycleNumbers()["bench"] == Cycle.NextNumber(value: 105, increase: 5, result: false))
    }

    @Test func wendlerNextCycle() {
        let tm = w531(CycleOptions(trainingMax: true))
        #expect(tm.suggestedIncrease("overhead-press") == 2.8)
        #expect(tm.suggestedIncrease("squat") == 5.6)
        let n = w531(CycleOptions(trainingMax: false)).nextCycleNumbers()
        #expect(n["squat"] == Cycle.NextNumber(value: 145, increase: 5, result: false))
        #expect(n["overhead-press"]?.value == 62.5)
    }

    @Test func retestResults() {
        var c = rm
        #expect(c.nextCycleNumbers()["squat"] == Cycle.NextNumber(value: 200, increase: nil, result: false))
        let record = { (id: String, w: Double, done: Bool) in
            SessionRecord(entries: [RecordEntry(kind: .main, exerciseId: id, name: id, retest: true, prescription: nil, sets: [LoggedSet(w: w, r: 1, done: done)], rest: nil)])
        }
        c.finished["w9s1"] = record("squat", 210, true)
        c.finished["w9s2"] = record("bench", 147, false)
        #expect(c.nextCycleNumbers()["squat"] == Cycle.NextNumber(value: 210, increase: nil, result: true))
        #expect(c.nextCycleNumbers()["bench"] == Cycle.NextNumber(value: 140, increase: nil, result: false))
        // A stored result wins over the sets
        c.finished["w9s1"]?.entries[0].result = 207.5
        c.finished["w9s1"]?.entries[0].hasResult = true
        #expect(c.nextCycleNumbers()["squat"]?.value == 207.5)
    }

    @Test func dates() {
        #expect(rm.endDate == "2027-01-17")
        #expect(w531(CycleOptions(days: 4)).endDate == "2026-12-13")
        #expect(w531(CycleOptions(days: 3)).endDate == "2026-12-27")
        #expect(rm.weekStart(2) == "2026-11-23")
        #expect(rm.weekEnd(2) == "2026-11-29")
    }

    @Test func startedCompleteAndCurrentWeek() {
        var c = rm
        #expect(!c.hasStarted)
        #expect(c.currentWeek == 1)
        c.active = ActiveSession(key: "w1s1", startedAt: "2026-11-16T10:00:00Z")
        #expect(c.hasStarted)
        c.active = nil
        for plan in c.variant.weeks[0] {
            c.finished[plan.key] = SessionRecord(entries: [])
        }
        #expect(c.currentWeek == 2)
        #expect(c.nextSession?.key == "w2s1")
        #expect(!c.isComplete)
        for plan in c.variant.sessions {
            c.finished[plan.key] = SessionRecord(entries: [])
        }
        #expect(c.currentWeek == 9)
        #expect(c.isComplete)
        #expect(c.progress.done == 27 && c.progress.total == 27)
    }

    @Test func mainLiftRows() {
        #expect(MainLiftRow.error([MainLiftRow(id: nil, oneRM: nil)]) == "Pick at least one main lift.")
        #expect(MainLiftRow.error([MainLiftRow(id: "squat", oneRM: nil)]) == "Enter a 1RM for each main lift.")
        #expect(MainLiftRow.error([MainLiftRow(id: "squat", oneRM: 100), MainLiftRow(id: nil, oneRM: nil)]) == nil)
    }
}

struct TrainingSessionTests {
    @Test func startingANewCycleFinishesTheOpenSession() throws {
        var data = TrainingData.sample(now: Date(timeIntervalSince1970: 1_796_000_000))
        let next = cycle(.smolovJr, options: CycleOptions(increase: 2.5, test: true), oneRM: ["bench": 105], start: "2026-12-14")
        data.startCycle(next, today: "2026-12-12")

        #expect(data.cycles.count == 2)
        let old = data.cycles[0]
        #expect(old.active == nil)
        #expect(old.logs.isEmpty)
        let record = try #require(old.finished["w2s2"])
        #expect(record.finishedAt == "2026-12-12")
        #expect(record.group == "B")
        let bench = try #require(record.entries.first { $0.exerciseId == "bench" })
        #expect(bench.kind == .main)
        #expect(bench.sets.count == 6)
        #expect(bench.sets.filter(\.isDone).count == 4)
        #expect(bench.sets[5] == LoggedSet(w: 80, r: 4, done: false), "untouched sets stand for the prescription")
        #expect(record.entries.filter { $0.kind == .secondary }.map(\.exerciseId) == ["dips", "seal-rows"])
        #expect(data.groups["smolov-jr"] == ["A": []], "the new program gets its group")
        #expect(data.currentCycle?.id == next.id)
    }

    @Test func heaviestWeight() {
        let data = TrainingData.sample()
        #expect(data.heaviestWeight("deadlift") == 144)
        #expect(data.heaviestWeight("tuck-ups") == nil)
    }
}

struct TrainingBackupTests {
    /// A backup as the web app writes it, with the odd cases it can contain.
    private static let backup = """
    {
      "version": 10, "rounding": 2.5, "roundingMode": "up", "dateFormat": "dmy", "language": "en-US",
      "catalog": [{"id": "squat", "name": "Squat"}, {"id": "bench", "name": "Bench Press"}, {"id": "deadlift", "name": "Deadlift"},
                  {"id": "v-ups", "name": "V-Ups", "bodyweight": true}],
      "groups": {"russian-masters": {"A": [{"id": "v-ups", "sets": 4, "reps": 15, "weight": 0, "rest": 90}], "B": [], "C": []}},
      "cycles": [
        {"id": "c1", "startDate": "2026-10-12", "primaries": ["squat", "bench", "deadlift"], "oneRM": {"squat": 107, "bench": 81.5, "deadlift": 150},
         "logs": {}, "notes": {}, "setCounts": {}, "active": null, "rest": {}, "timer": null,
         "finished": {"w1s1": {"finishedAt": "2026-10-12", "group": "A", "entries": [
           {"kind": "main", "exerciseId": "squat", "name": "Squat", "pct": 80, "retest": false,
            "prescription": {"sets": 6, "reps": 3, "weight": 87.5}, "sets": [{"w": 87.5, "r": 3, "done": true}], "rest": 120, "note": "Good"},
           {"kind": "secondary", "exerciseId": "v-ups", "name": "V-Ups", "added": true, "sets": [{"w": null, "r": 15, "done": true}], "rest": 90}]},
           "w9s1": {"finishedAt": null, "group": "A", "entries": [
           {"kind": "main", "exerciseId": "squat", "name": "Squat", "pct": 105, "retest": true, "result": null,
            "prescription": {"sets": 1, "reps": 1, "weight": 112.5}, "sets": [{"w": 112.5, "r": 1, "done": true}], "rest": 180}]}}},
        {"id": "c2", "program": "smolov-jr", "options": {"increase": "small", "test": true}, "startDate": "2026-11-23",
         "primaries": ["bench"], "oneRM": {"bench": 85}, "logs": {"w1s1:bench:0": {"w": 59.5, "r": 6, "done": true}},
         "notes": {"w1s1": "Tired"}, "setCounts": {"w1s1:bench": 7}, "finished": {},
         "active": {"key": "w1s1", "startedAt": "2026-12-08T15:14:19.104Z", "current": "w1s1:bench"},
         "rest": {"w1s1:bench": 150}, "timer": {"card": "w1s1:bench", "startedAt": "2026-12-08T15:48:16.046Z"}, "extras": {}}
      ]
    }
    """

    @Test func readsAWebAppBackup() throws {
        let data = try TrainingData.decodeBackup(Data(Self.backup.utf8))
        #expect(data.catalog.count == 4)
        #expect(data.isBodyweight("v-ups"))
        #expect(data.cycles.count == 2)
        let first = data.cycles[0]
        #expect(first.program == nil && first.variant.id == "russian-masters")
        #expect(first.oneRM["bench"] == 81.5)
        let retest = try #require(first.finished["w9s1"]?.entries.first)
        #expect(retest.hasResult && retest.result == nil, "a stored null result means not ticked")
        #expect(first.retestResults()["squat"] == .some(nil))
        #expect(first.finished["w1s1"]?.entries[1].sets[0].w == nil)
        let second = try #require(data.currentCycle)
        #expect(second.options?.increase == 2.5, "the first version's 'small' increase")
        #expect(second.activePlan?.key == "w1s1")
        #expect(second.active?.current == "w1s1:bench")
        #expect(second.setCounts["w1s1:bench"] == 7)
    }

    @Test func writesWhatItReads() throws {
        let data = try TrainingData.decodeBackup(Data(Self.backup.utf8))
        let again = try TrainingData.decodeBackup(data.encodedBackup())
        #expect(again == data)
        let json = String(decoding: try data.encodedBackup(), as: UTF8.self)
        #expect(json.contains("\"result\" : null"), "a stored null result stays null")
        #expect(json.contains("\"active\" : null"))
    }

    @Test func readsOlderOptions() throws {
        let decode = { (json: String) in try JSONDecoder().decode(CycleOptions.self, from: Data(json.utf8)) }
        #expect(try decode(#"{"increase": null, "test": false}"#) == CycleOptions(increase: 0, test: false))
        #expect(try decode(#"{"increase": "standard"}"#) == CycleOptions(increase: 5))
        #expect(try decode(#"{"days": 3, "tmInput": true}"#) == CycleOptions(days: 3, trainingMax: false))
    }

    @Test func rejectsOtherFiles() {
        #expect(throws: TrainingBackupError.notABackup) { try TrainingData.decodeBackup(Data("hello".utf8)) }
        #expect(throws: TrainingBackupError.notABackup) { try TrainingData.decodeBackup(Data(#"{"title": "note"}"#.utf8)) }
        #expect(throws: TrainingBackupError.unsupportedVersion(9)) {
            try TrainingData.decodeBackup(Data(#"{"version": 9, "catalog": [], "groups": {}, "cycles": []}"#.utf8))
        }
        #expect(throws: TrainingBackupError.notABackup) {
            try TrainingData.decodeBackup(Data(#"{"version": 10, "catalog": [], "groups": {}, "cycles": []}"#.utf8))
        }
    }

    @Test func backupFileName() {
        var calendar = Calendar.current
        calendar.timeZone = .current
        let date = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 17, minute: 11))!
        #expect(TrainingData.backupFileName(date) == "20261130_1711_training-data.json")
    }
}

@MainActor
struct TrainingStoreTests {
    @Test func savesAndLoads() throws {
        let url = URL.temporaryDirectory.appending(path: "training-\(UUID().uuidString)/data.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let store = TrainingStore(fileURL: url)
        #expect(store.data == nil)
        store.start(cycle(oneRM: ["squat": 100, "bench": 80, "deadlift": 120]))
        #expect(store.data?.groups["russian-masters"]?.keys.sorted() == ["A", "B", "C"])
        #expect(store.data?.catalog.count == TrainingData.defaultCatalog.count)

        let reloaded = TrainingStore(fileURL: url)
        #expect(reloaded.data == store.data)

        reloaded.start(cycle(.wendler531, options: CycleOptions(days: 3, trainingMax: true), oneRM: ["squat": 140]))
        #expect(TrainingStore(fileURL: url).data?.cycles.count == 2)
    }

    @Test func keepsAnUnreadableFile() throws {
        let directory = URL.temporaryDirectory.appending(path: "training-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: "data.json")
        try Data("broken".utf8).write(to: url)

        let store = TrainingStore(fileURL: url)
        #expect(store.data == nil)
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false))
        #expect(files.contains { $0.hasPrefix("data.unreadable-") })
    }

    @Test func importReplacesEverything() throws {
        let store = TrainingStore(fileURL: nil, data: .sample())
        let backup = try TrainingData.sample().encodedBackup()
        try store.importBackup(backup)
        #expect(store.data?.cycles.count == 1)
        #expect(throws: TrainingBackupError.notABackup) { try store.importBackup(Data("x".utf8)) }
        #expect(store.data != nil, "a failed import changes nothing")
    }
}
