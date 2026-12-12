import Foundation

/// A main lift as a session plans it: which slot, sets × reps at a percentage of the lift's number.
struct PlannedLift: Equatable, Hashable, Sendable {
    /// One set of a lift whose sets differ (5/3/1): reps at a percentage, maybe a plus set.
    struct SetSpec: Equatable, Hashable, Sendable {
        var reps: Int
        var pct: Double
        var plus = false
    }

    /// Index into the cycle's main-lift slots (`Cycle.primaries`).
    var slot: Int
    var sets: Int
    var reps: Int
    /// Percentage of the lift's number; for differing sets, that of the last (top) set.
    var pct: Double
    /// The re-test single, whose result becomes the next cycle's 1RM.
    var retest = false
    /// A fixed weight (kg) added to every set on top of the percentage (Smolov Jr's weekly steps).
    var add: Double = 0
    /// One entry per set, when the sets differ.
    var setPlan: [SetSpec]?
}

/// A session of a program: its place in the plan, its accessory group and its main lifts.
struct SessionPlan: Equatable, Hashable, Sendable, Identifiable {
    var week: Int
    var session: Int
    /// "w2s3"; "u1", "u2", … for extra sessions.
    var key: String
    /// The accessory work group; nil for extra sessions.
    var group: String?
    var lifts: [PlannedLift]
    /// An extra session outside the program.
    var unplanned = false

    var id: String { key }

    /// "Session 1.2" = week 1, session 2; "Extra Session" outside the program.
    var name: String { unplanned ? "Extra Session" : "Session \(week).\(session)" }

    static func key(week: Int, session: Int) -> String { "w\(week)s\(session)" }

    static func isUnplannedKey(_ key: String) -> Bool {
        key.count > 1 && key.first == "u" && key.dropFirst().allSatisfy(\.isNumber)
    }

    /// The plan of an extra session: no main lifts and no group.
    static func unplanned(key: String) -> SessionPlan {
        SessionPlan(week: 0, session: 0, key: key, group: nil, lifts: [], unplanned: true)
    }
}

/// A choice offered when a cycle of a program is started.
enum ProgramOption: Hashable, Sendable {
    /// Training days per week, one of these values.
    case days([Int])
    /// 5/3/1: base the weights on 90% of the 1RM or on the 1RM.
    case trainingMax
    /// Smolov Jr: the weight added each week, typed in.
    case weeklyIncrease
    /// Smolov Jr: a fourth week with a re-test.
    case testWeek
}

/*
 * A training program, as data: weeks of sessions, each with its accessory group and main lifts.
 * The options chosen at the start of a cycle (training days, …) pick a variant of it. Everything
 * else reads the plan only through the variant, so nothing assumes a number of weeks, sessions
 * or lifts.
 */
struct TrainingProgram: Identifiable, Sendable {
    /// A session as a program defines it, before it is numbered.
    struct SessionTemplate: Sendable {
        var group: String
        var lifts: [PlannedLift]
    }

    var id: String
    var name: String
    /// What the setup screen says about the plan; {weeks} and {perWeek} are filled in.
    var intro: String
    var description: [String]
    /// Catalog ids of the main-lift slots a new cycle starts with.
    var defaultLifts: [String]
    var options: [ProgramOption]
    var defaults: CycleOptions
    /// Hints under the options, by option.
    var hints: [ProgramOption: String] = [:]
    /// What the next cycle adds per main-lift slot (kg), for programs without a re-test.
    var increase: @Sendable (CycleOptions) -> [Double]? = { _ in nil }
    /// The share of the entered number the percentages apply to (5/3/1: 0.9 for the training max).
    var maxFactor: @Sendable (CycleOptions) -> Double = { _ in 1 }
    var build: @Sendable (CycleOptions) -> [[SessionTemplate]]

    /// Whether the program works from a training max, shown next to each 1RM.
    var usesTrainingMax: Bool { options.contains(.trainingMax) }

    /// The options a cycle uses: the program's defaults, overridden by the chosen ones.
    func resolved(_ chosen: CycleOptions?) -> CycleOptions {
        var all = defaults
        guard let chosen else { return all }
        if all.days != nil, let days = chosen.days { all.days = days }
        if all.trainingMax != nil, let trainingMax = chosen.trainingMax { all.trainingMax = trainingMax }
        if all.increase != nil, let increase = chosen.increase { all.increase = increase }
        if all.test != nil, let test = chosen.test { all.test = test }
        return all
    }

    /// The plan for a combination of options.
    func variant(_ chosen: CycleOptions? = nil) -> ProgramVariant {
        let options = resolved(chosen)
        let weeks = build(options).enumerated().map { w, sessions in
            sessions.enumerated().map { i, s in
                SessionPlan(week: w + 1, session: i + 1, key: SessionPlan.key(week: w + 1, session: i + 1), group: s.group, lifts: s.lifts)
            }
        }
        return ProgramVariant(program: self, chosen: options, weeks: weeks, increase: increase(options), maxFactor: maxFactor(options))
    }

    /// Every combination of the options with a fixed set of values (a typed increase is not enumerated).
    var allVariants: [ProgramVariant] {
        var combos = [defaults]
        for option in options {
            switch option {
            case .days(let values):
                combos = combos.flatMap { c in values.map { var c = c; c.days = $0; return c } }
            case .trainingMax:
                combos = combos.flatMap { c in [true, false].map { var c = c; c.trainingMax = $0; return c } }
            case .testWeek:
                combos = combos.flatMap { c in [true, false].map { var c = c; c.test = $0; return c } }
            case .weeklyIncrease:
                break
            }
        }
        return combos.map { variant($0) }
    }

    /// What the program looks like at a glance, over all its options:
    /// ["16 sessions (4 to 6 weeks)", "4 main lifts"].
    var facts: [String] {
        let variants = allVariants
        let sessions = variants.map(\.sessions.count)
        let weeks = variants.map(\.weekCount)
        let (sMin, sMax) = (sessions.min() ?? 0, sessions.max() ?? 0)
        let (wMin, wMax) = (weeks.min() ?? 0, weeks.max() ?? 0)
        let sessionText = sMin == sMax ? "\(sMin)" : "\(sMin) to \(sMax)"
        let weekText = wMin == wMax ? (wMin == 1 ? "1 week" : "\(wMin) weeks") : "\(wMin) to \(wMax) weeks"
        let lifts = defaultLifts.count
        return [
            "\(sessionText) \(sMax == 1 ? "session" : "sessions") (\(weekText))",
            "\(lifts) main \(lifts == 1 ? "lift" : "lifts")",
        ]
    }
}

/// A program with its options chosen: the numbered weeks and sessions.
struct ProgramVariant: Sendable {
    var program: TrainingProgram
    var chosen: CycleOptions
    var weeks: [[SessionPlan]]
    /// What the next cycle adds per main-lift slot (kg); nil for programs with a re-test.
    var increase: [Double]?
    var maxFactor: Double

    var id: String { program.id }
    var name: String { program.name }
    var weekCount: Int { weeks.count }
    var sessions: [SessionPlan] { weeks.flatMap { $0 } }

    /// The accessory groups the sessions use, in order of first use.
    var groups: [String] {
        var seen: [String] = []
        for case let group? in sessions.map(\.group) where !seen.contains(group) {
            seen.append(group)
        }
        return seen
    }

    /// Sessions per week: "3", or "2–4" when the weeks differ. A shorter last week doesn't count.
    var sessionsPerWeekText: String {
        var counts = weeks.map(\.count)
        if counts.count > 1, let last = counts.last, let most = counts.max(), last < most {
            counts.removeLast()
        }
        let (low, high) = (counts.min() ?? 0, counts.max() ?? 0)
        return low == high ? "\(low)" : "\(low)–\(high)"
    }

    /// The setup screen's intro, with the numbers filled in.
    var intro: String {
        program.intro
            .replacingOccurrences(of: "{weeks}", with: "\(weekCount)")
            .replacingOccurrences(of: "{perWeek}", with: sessionsPerWeekText)
    }

    /// The session with the re-test of a main-lift slot, and that planned lift.
    func retest(slot: Int) -> (plan: SessionPlan, lift: PlannedLift)? {
        for plan in sessions {
            if let lift = plan.lifts.first(where: { $0.slot == slot && $0.retest }) {
                return (plan, lift)
            }
        }
        return nil
    }

    /// The session plan for a key, including extra sessions.
    func plan(for key: String) -> SessionPlan? {
        if SessionPlan.isUnplannedKey(key) { return .unplanned(key: key) }
        return sessions.first { $0.key == key }
    }
}

// MARK: - The programs

extension TrainingProgram {
    static let all: [TrainingProgram] = [russianMasters, russianSquat, wendler531, smolovJr]
    static let defaultProgram = russianMasters

    /// The program of an id; unknown or missing ids (cycles from before programs) get the default one.
    static func byID(_ id: String?) -> TrainingProgram {
        all.first { $0.id == id } ?? defaultProgram
    }

    // Russian Masters Program and Russian Squat Program: variant 2 builds from volume to
    // intensity and ends with a re-test; variant 1 is the same every week.
    private static let v1 = (sets: 6, reps: 2, pct: 80.0)
    private static let v2: [(sets: Int, reps: Int, pct: Double)] = [
        (6, 3, 80), (6, 4, 80), (6, 5, 80), (6, 6, 80), (5, 5, 85), (4, 4, 90), (3, 3, 95), (2, 2, 100),
        (1, 1, 105), // re-test
    ]

    /// Three sessions a week; each has one slot on variant 2 and another on variant 1, plus a group.
    static let russianMasters = TrainingProgram(
        id: "russian-masters",
        name: "Russian Masters Program",
        intro: "{weeks} weeks, {perWeek} sessions a week. Your 1RMs stay fixed for the whole cycle and are re-tested in week {weeks}.",
        description: [
            "A 9-week strength cycle for squat, bench press and deadlift. In each session one lift builds from volume to intensity while another stays at a steady 6×2 at 80%, and week 9 ends with a single at 105% that sets your new 1RM. Made for lifters with some experience who can train three times a week and want to push all three lifts together.",
        ],
        defaultLifts: ["squat", "bench", "deadlift"],
        options: [],
        defaults: CycleOptions(),
        build: { _ in
            let rotation = [(v2: 0, v1: 2, group: "A"), (v2: 1, v1: 0, group: "B"), (v2: 2, v1: 1, group: "C")]
            return v2.enumerated().map { w, step in
                rotation.map { r in
                    SessionTemplate(group: r.group, lifts: [
                        PlannedLift(slot: r.v2, sets: step.sets, reps: step.reps, pct: step.pct, retest: w == v2.count - 1),
                        PlannedLift(slot: r.v1, sets: v1.sets, reps: v1.reps, pct: v1.pct),
                    ])
                }
            }
        }
    )

    /// One lift, 18 sessions alternating 6×2 @ 80% (group A) and the steps of variant 2 (group B),
    /// on 2 or 3 days a week; the sessions just continue across the weeks.
    static let russianSquat = TrainingProgram(
        id: "russian-squat-1",
        name: "Russian Squat Program",
        intro: "{weeks} weeks, {perWeek} sessions a week. Your 1RMs stay fixed for the whole cycle and are re-tested in week {weeks}.",
        description: [
            "A block of 18 sessions spanning 6 or 9 weeks, focused on a single lift, usually back squats, and accessory work.",
            "It alternates between two types of sessions: one repeats the same 6×2 @ 80% each time, while the other session builds from volume to intensity, ending with a 1×1 @ 105%. A good fit when you want to specialize in one lift. This program can be completed doing two or three sessions a week, depending on other training and personal volume tolerance.",
        ],
        defaultLifts: ["squat"],
        options: [.days([2, 3])],
        defaults: CycleOptions(days: 2),
        build: { options in
            let all = v2.enumerated().flatMap { w, step in
                [
                    SessionTemplate(group: "A", lifts: [PlannedLift(slot: 0, sets: v1.sets, reps: v1.reps, pct: v1.pct)]),
                    SessionTemplate(group: "B", lifts: [PlannedLift(slot: 0, sets: step.sets, reps: step.reps, pct: step.pct, retest: w == v2.count - 1)]),
                ]
            }
            return chunked(all, by: options.days ?? 2)
        }
    )

    // 5/3/1: 5s, 3s, 5/3/1 and deload; the last set of the three working weeks is a plus set
    private static let schemes531: [[PlannedLift.SetSpec]] = [
        [.init(reps: 5, pct: 65), .init(reps: 5, pct: 75), .init(reps: 5, pct: 85, plus: true)],
        [.init(reps: 3, pct: 70), .init(reps: 3, pct: 80), .init(reps: 3, pct: 90, plus: true)],
        [.init(reps: 5, pct: 75), .init(reps: 3, pct: 85), .init(reps: 1, pct: 95, plus: true)],
        [.init(reps: 5, pct: 40), .init(reps: 5, pct: 50), .init(reps: 5, pct: 60)],
    ]

    /// Four lifts, each once per 4-week block (overhead press, deadlift, bench, squat), each with
    /// its own group (A to D). The percentages are of the training max, 90% of the 1RM by default.
    static let wendler531 = TrainingProgram(
        id: "wendler-531",
        name: "5/3/1",
        intro: "{weeks} weeks, {perWeek} sessions a week. Your numbers stay fixed for the cycle; at the end, the app suggests the usual increases for the next one.",
        description: [
            "A 4-week program made popular by Jim Wendler. You'll train 3 or 4 sessions a week while focusing on four main lifts (usually squat, bench press, overhead press and deadlift). Each block puts an emphasis on one lift per session, increasing load while decreasing volume each week before finishing in a deload week. Slow but steady progress.",
        ],
        defaultLifts: ["overhead-press", "deadlift", "bench", "squat"],
        options: [.days([4, 3]), .trainingMax],
        defaults: CycleOptions(days: 4, trainingMax: true),
        hints: [
            .trainingMax: "Wendler recommends basing the weights on 90% of your real 1RM instead of the 1RM itself, which keeps the work submaximal and leaves room to progress for many cycles.",
        ],
        increase: { _ in [2.5, 5, 2.5, 5] },
        maxFactor: { $0.trainingMax == false ? 1 : 0.9 },
        build: { options in
            let factor = options.trainingMax == false ? 1.0 : 0.9
            let all = schemes531.indices.flatMap { week in
                (0..<4).map { slot in
                    let setPlan = schemes531[week].map { s in
                        PlannedLift.SetSpec(reps: s.reps, pct: (s.pct * factor * 100).rounded() / 100, plus: s.plus)
                    }
                    let top = setPlan[setPlan.count - 1]
                    return SessionTemplate(group: ["A", "B", "C", "D"][slot], lifts: [
                        PlannedLift(slot: slot, sets: setPlan.count, reps: top.reps, pct: top.pct, setPlan: setPlan),
                    ])
                }
            }
            return chunked(all, by: options.days ?? 4)
        }
    )

    /// Smolov Jr: one lift, four sessions a week for three weeks; weeks 2 and 3 add a fixed weight,
    /// and an optional fourth week re-tests with a single at 100%.
    static let smolovJr = TrainingProgram(
        id: "smolov-jr",
        name: "Smolov Jr",
        intro: "{weeks} weeks, {perWeek} sessions a week. Your 1RM stays fixed for the whole cycle; weeks 2 and 3 add weight.",
        description: [
            "A short block for a single lift, usually the bench press, and a shorter version of Smolov's squat program. You train four times a week with the same sets and reps every week: 6×6 at 70%, 7×5 at 75%, 8×4 at 80% and 10×3 at 85% of your 1RM. Weeks 2 and 3 add a fixed weight to every set. An optional fourth week tests a new 1RM with a single.",
            "Very demanding: four heavy days a week leave little room for other work on that lift. It suits lifters with some experience who want to push one lift for a few weeks.",
        ],
        defaultLifts: ["bench"],
        options: [.weeklyIncrease, .testWeek],
        defaults: CycleOptions(increase: 2.5, test: true),
        hints: [
            .weeklyIncrease: "Week 2 adds this to every set, week 3 adds twice that. Recommended: 2.5–5 kg for the bench press, 5–7.5 kg for the squat.",
            .testWeek: "A fourth week with a single at 100% of your 1RM. The result becomes your new 1RM. Without it, the next cycle suggests an increase.",
        ],
        increase: { $0.test == false ? [5] : nil },
        build: { options in
            let step = options.increase ?? 0
            let sessions = [(6, 6, 70.0), (7, 5, 75.0), (8, 4, 80.0), (10, 3, 85.0)]
            var weeks = [0, step, 2 * step].map { add in
                sessions.map { s in
                    SessionTemplate(group: "A", lifts: [PlannedLift(slot: 0, sets: s.0, reps: s.1, pct: s.2, add: add)])
                }
            }
            if options.test != false {
                weeks.append([SessionTemplate(group: "A", lifts: [PlannedLift(slot: 0, sets: 1, reps: 1, pct: 100, retest: true)])])
            }
            return weeks
        }
    )

    private static func chunked<T>(_ items: [T], by size: Int) -> [[T]] {
        let size = max(1, size)
        return stride(from: 0, to: items.count, by: size).map { Array(items[$0..<min($0 + size, items.count)]) }
    }
}
