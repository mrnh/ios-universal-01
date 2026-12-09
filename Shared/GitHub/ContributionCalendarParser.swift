import Foundation

/// Reads the contribution calendar out of the HTML GitHub serves at
/// `https://github.com/users/<login>/contributions`.
///
/// Each day is a `<td>` with `data-date`, `data-level` and an `id`, and its count
/// is in a `<tool-tip for="<id>">` such as "3 contributions on May 2nd.".
enum ContributionCalendarParser {
    enum ParseError: Error, Equatable {
        case noDays
    }

    static func parse(_ html: String) throws(ParseError) -> ContributionCalendar {
        let counts = tooltipCounts(in: html)
        var days: [ContributionDay] = []
        for tag in matches(of: #"<td\b[^>]*\bdata-date="[^"]*"[^>]*>"#, in: html) {
            guard let date = attribute("data-date", in: tag), isDate(date) else { continue }
            let level = attribute("data-level", in: tag).flatMap(Int.init) ?? 0
            let count = attribute("id", in: tag).flatMap { counts[$0] } ?? (level > 0 ? 1 : 0)
            days.append(ContributionDay(date: date, count: count, level: min(max(level, 0), 4)))
        }
        guard !days.isEmpty else { throw .noDays }
        return ContributionCalendar(days: days)
    }

    /// The count in each tooltip, keyed by the id of the day it describes.
    private static func tooltipCounts(in html: String) -> [String: Int] {
        var counts: [String: Int] = [:]
        let pattern = #"<tool-tip\b([^>]*)>([^<]*)</tool-tip>"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return counts }
        let range = NSRange(html.startIndex..., in: html)
        for match in regex.matches(in: html, range: range) {
            guard let attributesRange = Range(match.range(at: 1), in: html),
                  let textRange = Range(match.range(at: 2), in: html),
                  let id = attribute("for", in: String(html[attributesRange])) else { continue }
            counts[id] = count(inTooltip: String(html[textRange]))
        }
        return counts
    }

    /// "No contributions on …" is 0, "1,234 contributions on …" is 1234.
    static func count(inTooltip text: String) -> Int {
        let leading = text.trimmingCharacters(in: .whitespaces).prefix { $0.isNumber || $0 == "," }
        return Int(leading.filter(\.isNumber)) ?? 0
    }

    private static func attribute(_ name: String, in tag: String) -> String? {
        let pattern = "\\b" + NSRegularExpression.escapedPattern(for: name) + #"="([^"]*)""#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: tag, range: NSRange(tag.startIndex..., in: tag)),
              let range = Range(match.range(at: 1), in: tag) else { return nil }
        return String(tag[range])
    }

    private static func matches(of pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
            Range($0.range, in: text).map { String(text[$0]) }
        }
    }

    private static func isDate(_ text: String) -> Bool {
        text.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil
    }
}
