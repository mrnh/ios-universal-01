import AppIntents
import WidgetKit

/// What someone can change with Edit Widget: whose contributions it shows.
struct GitHubStreakIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "GitHub Streak"
    static let description = IntentDescription("Shows the contribution streak of a GitHub account.")

    @Parameter(title: "GitHub Username", default: "mrnh")
    var username: String

    init() {}

    init(username: String) {
        self.username = username
    }

    /// The login to load, cleaned up, or the default one when the field is empty.
    var login: String {
        let login = GitHubContributionsClient.normalizedLogin(username)
        return login.isEmpty ? GitHubContributionsClient.defaultLogin : login
    }
}
