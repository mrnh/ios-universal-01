import Foundation
import WidgetKit

struct GitHubStreakEntry: TimelineEntry {
    enum State {
        /// Fresh or cached data. `fetchedAt` is when it came from GitHub.
        case loaded(ContributionCalendar, fetchedAt: Date)
        /// Nothing to show yet, with a short reason.
        case failed(String)
    }

    let date: Date
    let login: String
    let state: State

    /// True when the data is from an earlier load because the latest one failed.
    var isStale = false

    static let placeholder = GitHubStreakEntry(
        date: .now,
        login: GitHubContributionsClient.defaultLogin,
        state: .loaded(.sample, fetchedAt: .now)
    )
}

/// Loads the calendar straight from github.com when WidgetKit asks for a timeline.
/// The last good result is kept in the extension's own defaults, so a failed load
/// (no network, GitHub down) still shows recent numbers.
struct GitHubStreakProvider: AppIntentTimelineProvider {
    /// How long until WidgetKit should ask again. iOS may wait longer.
    static let refreshInterval: TimeInterval = 30 * 60
    static let retryInterval: TimeInterval = 15 * 60

    func placeholder(in context: Context) -> GitHubStreakEntry {
        .placeholder
    }

    func snapshot(for configuration: GitHubStreakIntent, in context: Context) async -> GitHubStreakEntry {
        if context.isPreview { return .placeholder }
        return await entry(for: configuration.login)
    }

    func timeline(for configuration: GitHubStreakIntent, in context: Context) async -> Timeline<GitHubStreakEntry> {
        let entry = await entry(for: configuration.login)
        let wait = entry.isStale || entry.isFailure ? Self.retryInterval : Self.refreshInterval
        return Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(wait)))
    }

    private func entry(for login: String) async -> GitHubStreakEntry {
        let cache = ContributionCache()
        do {
            let calendar = try await GitHubContributionsClient().fetchCalendar(for: login)
            cache.store(calendar, for: login)
            return GitHubStreakEntry(date: .now, login: login, state: .loaded(calendar, fetchedAt: .now))
        } catch {
            if let cached = cache.calendar(for: login) {
                return GitHubStreakEntry(
                    date: .now, login: login,
                    state: .loaded(cached.calendar, fetchedAt: cached.fetchedAt),
                    isStale: true
                )
            }
            return GitHubStreakEntry(date: .now, login: login, state: .failed(Self.message(for: error)))
        }
    }

    static func message(for error: Error) -> String {
        switch error as? GitHubContributionsClient.FetchError {
        case .invalidLogin: "That isn't a valid GitHub username."
        case .userNotFound: "No GitHub user with that name."
        case .badResponse, .unreadablePage: "GitHub didn't answer as expected."
        case nil: "Couldn't reach GitHub."
        }
    }
}

private extension GitHubStreakEntry {
    var isFailure: Bool {
        if case .failed = state { return true }
        return false
    }
}

/// The last calendar loaded for each login.
struct ContributionCache {
    struct Item: Codable {
        let calendar: ContributionCalendar
        let fetchedAt: Date
    }

    var defaults: UserDefaults = .standard

    func calendar(for login: String) -> Item? {
        guard let data = defaults.data(forKey: key(login)) else { return nil }
        return try? JSONDecoder().decode(Item.self, from: data)
    }

    func store(_ calendar: ContributionCalendar, for login: String) {
        let item = Item(calendar: calendar, fetchedAt: .now)
        guard let data = try? JSONEncoder().encode(item) else { return }
        defaults.set(data, forKey: key(login))
    }

    private func key(_ login: String) -> String {
        "githubStreak.calendar.\(login.lowercased())"
    }
}

extension ContributionCalendar {
    /// A made-up year of contributions for the widget gallery and placeholders.
    static let sample: ContributionCalendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let today = calendar.startOfDay(for: .now)
        let days = (0..<365).map { offset -> ContributionDay in
            let date = calendar.date(byAdding: .day, value: offset - 364, to: today)!
            // A fixed pattern, so the gallery looks the same every time.
            let seed = (offset * 37 + offset / 7 * 11) % 13
            let count = offset >= 352 ? 2 + seed % 5 : (seed < 5 ? 0 : seed - 4)
            let level = count == 0 ? 0 : min(4, 1 + count / 3)
            return ContributionDay(date: formatter.string(from: date), count: count, level: level)
        }
        return ContributionCalendar(days: days)
    }()
}
