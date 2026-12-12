import Foundation

/*
 * The training data, in the same shape as the backup files of the Training Cycle web app
 * (data version 10), so a backup from there can be imported as it is and exported again.
 *
 * Keys used inside a cycle:
 * - session key: "w2s3" (week 2, session 3) for planned sessions, "u1", "u2", … for extra ones
 * - card key: "w2s3:squat" for a main lift, "w2s3:+dips" for accessory work ("+" keeps a main lift
 *   that is also accessory work in the same session apart)
 * - set key: card key plus the set's index, "w2s3:squat:0"
 */
struct TrainingData: Codable, Equatable, Sendable {
    /// The data version of the web app this shape matches.
    static let currentVersion = 10

    var version: Int
    var catalog: [CatalogExercise]
    /// Accessory work per program and group: groups["russian-masters"]["A"] = ordered entries.
    var groups: [String: [String: [GroupEntry]]]
    var cycles: [Cycle]

    /// The cycle in use: always the last one.
    var currentCycle: Cycle? { cycles.last }
}

/// An exercise of the catalog. Main lifts are ordinary entries.
struct CatalogExercise: Codable, Equatable, Hashable, Sendable, Identifiable {
    var id: String
    var name: String
    /// Bodyweight only: no weight is shown or asked for.
    var bodyweight: Bool?

    var isBodyweight: Bool { bodyweight ?? false }
}

/// An accessory exercise of a group (or one added to a single session), with its prescription.
/// A weight of 0 means bodyweight.
struct GroupEntry: Codable, Equatable, Hashable, Sendable {
    var id: String
    var sets: Int
    var reps: Int
    var weight: Double
    /// Rest between sets, in seconds.
    var rest: Int
}

/// A logged set: weight, reps and whether it was ticked. Weight or reps can be missing.
struct LoggedSet: Codable, Equatable, Hashable, Sendable {
    var w: Double?
    var r: Int?
    var done: Bool?

    var isDone: Bool { done ?? false }
}

/// The one open session of a cycle.
struct ActiveSession: Codable, Equatable, Sendable {
    var key: String
    /// ISO 8601 date and time.
    var startedAt: String
    /// Card key of the exercise in focus.
    var current: String?
}

/// The one running rest timer of a cycle.
struct RestTimerState: Codable, Equatable, Sendable {
    /// Card key.
    var card: String
    /// ISO 8601 date and time; moved later by the time spent paused and by extra rest.
    var startedAt: String
    /// When the timer was paused; nil while it runs.
    var pausedAt: String?
}

/// The options a cycle was started with. Which ones apply depends on the program.
struct CycleOptions: Codable, Equatable, Hashable, Sendable {
    /// Training days per week (Russian Squat Program, 5/3/1).
    var days: Int?
    /// 5/3/1: the weights are based on 90% of the 1RM (true) or the 1RM itself.
    var trainingMax: Bool?
    /// Smolov Jr: the weight added in week 2 (twice that in week 3), in kg.
    var increase: Double?
    /// Smolov Jr: with a fourth week that re-tests the 1RM.
    var test: Bool?

    init(days: Int? = nil, trainingMax: Bool? = nil, increase: Double? = nil, test: Bool? = nil) {
        self.days = days
        self.trainingMax = trainingMax
        self.increase = increase
        self.test = test
    }

    private enum CodingKeys: String, CodingKey {
        case days, trainingMax, increase, test, tmInput
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        days = try c.decodeIfPresent(Int.self, forKey: .days)
        trainingMax = try c.decodeIfPresent(Bool.self, forKey: .trainingMax)
        // Before data version 10, `tmInput` said the number entered was already the training max
        if trainingMax == nil, let tmInput = try c.decodeIfPresent(Bool.self, forKey: .tmInput) {
            trainingMax = !tmInput
        }
        test = try c.decodeIfPresent(Bool.self, forKey: .test)
        if c.contains(.increase) {
            if try c.decodeNil(forKey: .increase) {
                increase = 0 // an emptied field adds nothing
            } else if let number = try? c.decode(Double.self, forKey: .increase) {
                increase = number
            } else {
                // The first version of Smolov Jr offered two choices instead of a number
                let choice = try c.decode(String.self, forKey: .increase)
                increase = ["small": 2.5, "standard": 5][choice] ?? Double(choice) ?? 0
            }
        }
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(days, forKey: .days)
        try c.encodeIfPresent(trainingMax, forKey: .trainingMax)
        try c.encodeIfPresent(increase, forKey: .increase)
        try c.encodeIfPresent(test, forKey: .test)
    }
}

/// A training cycle: a program with its options, the main lifts and their numbers, the open
/// session's draft and every finished session.
struct Cycle: Codable, Equatable, Sendable, Identifiable {
    var id: String
    /// Id of the program. Cycles from before programs existed have none: the default program.
    var program: String?
    var options: CycleOptions?
    /// First day, "2026-11-16".
    var startDate: String
    /// Catalog ids of the program's main-lift slots; nil = empty slot.
    var primaries: [String?]
    /// Catalog id -> 1RM in kg, fixed for the cycle.
    var oneRM: [String: Double]
    /// Draft of the open session: set key -> logged set.
    var logs: [String: LoggedSet]
    /// Draft notes: session key or card key -> text.
    var notes: [String: String]
    /// Card key -> number of sets, where changed in the open session.
    var setCounts: [String: Int]
    /// Session key -> permanent record.
    var finished: [String: SessionRecord]
    var active: ActiveSession?
    /// Card key -> rest interval in seconds.
    var rest: [String: Int]?
    var timer: RestTimerState?
    /// Session key -> exercises added during that workout.
    var extras: [String: [GroupEntry]]?
    /// The day the cycle was ended early.
    var abortedAt: String?

    init(
        id: String = UUID().uuidString.lowercased(),
        program: String?,
        options: CycleOptions?,
        startDate: String,
        primaries: [String?],
        oneRM: [String: Double]
    ) {
        self.id = id
        self.program = program
        self.options = options
        self.startDate = startDate
        self.primaries = primaries
        self.oneRM = oneRM
        logs = [:]
        notes = [:]
        setCounts = [:]
        finished = [:]
        active = nil
        rest = [:]
        timer = nil
        extras = [:]
        abortedAt = nil
    }

    private enum CodingKeys: String, CodingKey {
        case id, program, options, startDate, primaries, oneRM, logs, notes, setCounts, finished, active, rest, timer, extras, abortedAt
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        program = try c.decodeIfPresent(String.self, forKey: .program)
        options = try c.decodeIfPresent(CycleOptions.self, forKey: .options)
        startDate = try c.decode(String.self, forKey: .startDate)
        primaries = try c.decode([String?].self, forKey: .primaries)
        oneRM = try c.decode([String: Double].self, forKey: .oneRM)
        logs = try c.decodeIfPresent([String: LoggedSet].self, forKey: .logs) ?? [:]
        notes = try c.decodeIfPresent([String: String].self, forKey: .notes) ?? [:]
        setCounts = try c.decodeIfPresent([String: Int].self, forKey: .setCounts) ?? [:]
        finished = try c.decodeIfPresent([String: SessionRecord].self, forKey: .finished) ?? [:]
        active = try c.decodeIfPresent(ActiveSession.self, forKey: .active)
        rest = try c.decodeIfPresent([String: Int].self, forKey: .rest)
        timer = try c.decodeIfPresent(RestTimerState.self, forKey: .timer)
        extras = try c.decodeIfPresent([String: [GroupEntry]].self, forKey: .extras)
        abortedAt = try c.decodeIfPresent(String.self, forKey: .abortedAt)
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encodeIfPresent(program, forKey: .program)
        try c.encodeIfPresent(options, forKey: .options)
        try c.encode(startDate, forKey: .startDate)
        try c.encode(primaries, forKey: .primaries)
        try c.encode(oneRM, forKey: .oneRM)
        try c.encode(logs, forKey: .logs)
        try c.encode(notes, forKey: .notes)
        try c.encode(setCounts, forKey: .setCounts)
        try c.encode(finished, forKey: .finished)
        // The web app stores no open session and no timer as null
        try c.encode(active, forKey: .active)
        try c.encodeIfPresent(rest, forKey: .rest)
        try c.encode(timer, forKey: .timer)
        try c.encodeIfPresent(extras, forKey: .extras)
        try c.encodeIfPresent(abortedAt, forKey: .abortedAt)
    }
}

/// The permanent record of a finished session. Later changes to groups or names don't touch it.
struct SessionRecord: Codable, Equatable, Sendable {
    /// The day it was finished; nil if unknown.
    var finishedAt: String?
    var group: String?
    var note: String?
    var entries: [RecordEntry]
}

/// One exercise of a finished session.
struct RecordEntry: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case main, secondary
    }

    /// What was planned: sets × reps @ weight, plus every set when they differ (5/3/1).
    struct Prescription: Codable, Equatable, Sendable {
        var sets: Int
        var reps: Int
        var weight: Double
        var perSet: [PlannedSet]?
    }

    var kind: Kind
    var exerciseId: String
    var name: String
    /// Main lifts: the planned percentage.
    var pct: Double?
    /// Main lifts: the re-test single.
    var retest: Bool?
    /// Re-test: the new 1RM, fixed when the session was finished (nil = not ticked). Only
    /// meaningful when `hasResult`; records from before the web app's 0.20.0 have none.
    var result: Double?
    var hasResult: Bool
    /// Accessory work added during the workout rather than from the group.
    var added: Bool?
    var prescription: Prescription?
    var sets: [LoggedSet]
    var rest: Int?
    var note: String?

    init(
        kind: Kind, exerciseId: String, name: String, pct: Double? = nil, retest: Bool? = nil,
        result: Double? = nil, hasResult: Bool = false, added: Bool? = nil,
        prescription: Prescription?, sets: [LoggedSet], rest: Int?, note: String? = nil
    ) {
        self.kind = kind
        self.exerciseId = exerciseId
        self.name = name
        self.pct = pct
        self.retest = retest
        self.result = result
        self.hasResult = hasResult
        self.added = added
        self.prescription = prescription
        self.sets = sets
        self.rest = rest
        self.note = note
    }

    private enum CodingKeys: String, CodingKey {
        case kind, exerciseId, name, pct, retest, result, added, prescription, sets, rest, note
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(Kind.self, forKey: .kind)
        exerciseId = try c.decode(String.self, forKey: .exerciseId)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? exerciseId
        pct = try c.decodeIfPresent(Double.self, forKey: .pct)
        retest = try c.decodeIfPresent(Bool.self, forKey: .retest)
        hasResult = c.contains(.result)
        result = try c.decodeIfPresent(Double.self, forKey: .result)
        added = try c.decodeIfPresent(Bool.self, forKey: .added)
        prescription = try c.decodeIfPresent(Prescription.self, forKey: .prescription)
        sets = try c.decodeIfPresent([LoggedSet].self, forKey: .sets) ?? []
        rest = try c.decodeIfPresent(Int.self, forKey: .rest)
        note = try c.decodeIfPresent(String.self, forKey: .note)
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(kind, forKey: .kind)
        try c.encode(exerciseId, forKey: .exerciseId)
        try c.encode(name, forKey: .name)
        try c.encodeIfPresent(pct, forKey: .pct)
        try c.encodeIfPresent(retest, forKey: .retest)
        if hasResult { try c.encode(result, forKey: .result) }
        try c.encodeIfPresent(added, forKey: .added)
        try c.encodeIfPresent(prescription, forKey: .prescription)
        try c.encode(sets, forKey: .sets)
        try c.encodeIfPresent(rest, forKey: .rest)
        try c.encodeIfPresent(note, forKey: .note)
    }
}

/// A planned set of a main lift: weight, reps and whether it is a "plus" set (as many reps as possible).
struct PlannedSet: Codable, Equatable, Hashable, Sendable {
    var w: Double
    var r: Int
    var plus: Bool?

    init(w: Double, r: Int, plus: Bool = false) {
        self.w = w
        self.r = r
        self.plus = plus ? true : nil
    }

    var isPlus: Bool { plus ?? false }
}

extension TrainingData {
    /// The exercises a new app starts with.
    static let defaultCatalog: [CatalogExercise] = [
        CatalogExercise(id: "squat", name: "Squat"),
        CatalogExercise(id: "bench", name: "Bench Press"),
        CatalogExercise(id: "deadlift", name: "Deadlift"),
        CatalogExercise(id: "back-extensions", name: "Back Extensions"),
        CatalogExercise(id: "bulgarian-split-squat", name: "Bulgarian Split Squat"),
        CatalogExercise(id: "dips", name: "Dips"),
        CatalogExercise(id: "nordic-curls", name: "Nordic Curls"),
        CatalogExercise(id: "overhead-press", name: "Overhead Press"),
        CatalogExercise(id: "pullups", name: "Pullups"),
        CatalogExercise(id: "reverse-nordic-curls", name: "Reverse Nordic Curls"),
        CatalogExercise(id: "seal-rows", name: "Seal Rows"),
        CatalogExercise(id: "tuck-ups", name: "Tuck-Ups"),
        CatalogExercise(id: "v-ups", name: "V-Ups"),
    ]

    /// The data of a first start: the default catalog and one new cycle.
    static func initial(_ cycle: Cycle) -> TrainingData {
        let program = TrainingProgram.byID(cycle.program)
        return TrainingData(
            version: currentVersion,
            catalog: defaultCatalog,
            groups: [program.id: Dictionary(uniqueKeysWithValues: program.variant(cycle.options).groups.map { ($0, [GroupEntry]()) })],
            cycles: [cycle]
        )
    }

    func exercise(_ id: String) -> CatalogExercise? {
        catalog.first { $0.id == id }
    }

    /// The name of an exercise; deleted ones get a placeholder.
    func exerciseName(_ id: String) -> String {
        exercise(id)?.name ?? "Deleted exercise"
    }

    func isBodyweight(_ id: String) -> Bool {
        exercise(id)?.isBodyweight ?? false
    }

    /// The accessory work of a group in a program.
    func groupList(program: String, group: String?) -> [GroupEntry] {
        guard let group else { return [] }
        return groups[program]?[group] ?? []
    }
}
