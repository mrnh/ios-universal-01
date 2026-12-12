import Foundation

/// Weights: all in kg. Planned weights are always rounded up to the next 0.1 kg.
enum Weight {
    /// Rounds to one decimal: 128.25 -> 128.3.
    static func round1(_ x: Double) -> Double {
        (x * 10).rounded() / 10
    }

    /// Rounds a planned weight up to the next 0.1 kg: 85.62 -> 85.7. A tiny tolerance keeps
    /// float noise (85.60000001) from rounding up a whole step.
    static func roundUp(_ x: Double) -> Double {
        round1((x * 10 - 1e-6).rounded(.up) / 10)
    }

    /// "85", "85.7", "–" for no value. Always with a dot, like the rest of the app's numbers.
    static func text(_ x: Double?) -> String {
        guard let x else { return "–" }
        let r = round1(x)
        if r == r.rounded() { return String(Int(r)) }
        return String(format: "%.1f", r)
    }

    /// "85 kg".
    static func kg(_ x: Double?) -> String {
        "\(text(x)) kg"
    }

    /// Reads a typed weight; accepts a dot or a comma as the decimal separator. nil when empty or not a number.
    static func parse(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty, let value = Double(cleaned), value.isFinite else { return nil }
        return value
    }
}

/// Days as the web app stores them: "2026-11-16", in the device's time zone.
enum TrainingDay {
    private static var calendar: Calendar { Calendar.current }

    /// The local midnight of an ISO day; nil for anything else.
    static func date(_ iso: String) -> Date? {
        let parts = iso.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    static func iso(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func today(_ now: Date = .now) -> String {
        iso(now)
    }

    static func adding(_ days: Int, to iso: String) -> String {
        guard let start = date(iso), let result = calendar.date(byAdding: .day, value: days, to: start) else { return iso }
        return self.iso(result)
    }

    /// "Nov 16, 2026" (in the device's date format).
    static func text(_ iso: String) -> String {
        date(iso)?.formatted(date: .abbreviated, time: .omitted) ?? iso
    }

    /// "Nov 16" (in the device's date format).
    static func shortText(_ iso: String) -> String {
        date(iso)?.formatted(.dateTime.month(.abbreviated).day()) ?? iso
    }
}

extension PlannedSet {
    /// "5+" for a plus set, else "5".
    var repsText: String { isPlus ? "\(r)+" : "\(r)" }
}

/// What a main lift is planned at: sets × reps @ weight, and every set when they differ.
struct Prescription: Equatable, Sendable {
    var sets: Int
    var reps: Int
    var weight: Double
    var perSet: [PlannedSet]?

    /// "6×4 @ 80 kg"; "5 / 5 / 5+ @ 36 / 41 / 46 kg" when the sets differ; without the weight
    /// for bodyweight exercises.
    func text(bodyweight: Bool = false) -> String {
        if let perSet {
            let reps = perSet.map(\.repsText).joined(separator: " / ")
            if bodyweight { return reps }
            return "\(reps) @ \(perSet.map { Weight.text($0.w) }.joined(separator: " / ")) kg"
        }
        if bodyweight { return "\(sets)×\(reps)" }
        return "\(sets)×\(reps) @ \(Weight.kg(weight))"
    }

    var record: RecordEntry.Prescription {
        RecordEntry.Prescription(sets: sets, reps: reps, weight: weight, perSet: perSet)
    }
}

extension GroupEntry {
    /// "3×10 @ 30 kg"; "3×10" for bodyweight (or a weight of 0).
    func text(bodyweight: Bool) -> String {
        Prescription(sets: sets, reps: reps, weight: weight).text(bodyweight: bodyweight || weight == 0)
    }
}
