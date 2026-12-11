import SwiftUI
import WidgetKit

/// A home screen widget with a GitHub account's contribution streak,
/// loaded from the public contribution calendar, so no token is needed.
struct GitHubStreakWidget: Widget {
    static let kind = "GitHubStreakWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Self.kind, intent: GitHubStreakIntent.self, provider: GitHubStreakProvider()) { entry in
            GitHubStreakWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("GitHub Streak")
        .description("Your current and longest contribution streak, with the contribution grid.")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge,
            .accessoryCircular, .accessoryRectangular, .accessoryInline,
        ])
    }
}

#Preview(as: .systemSmall) {
    GitHubStreakWidget()
} timeline: {
    GitHubStreakEntry.placeholder
}

#Preview(as: .systemMedium) {
    GitHubStreakWidget()
} timeline: {
    GitHubStreakEntry.placeholder
}

#Preview(as: .accessoryRectangular) {
    GitHubStreakWidget()
} timeline: {
    GitHubStreakEntry.placeholder
}

#Preview(as: .accessoryCircular) {
    GitHubStreakWidget()
} timeline: {
    GitHubStreakEntry.placeholder
}

#Preview(as: .systemLarge) {
    GitHubStreakWidget()
} timeline: {
    GitHubStreakEntry.placeholder
    GitHubStreakEntry(date: .now, login: "mrnh", state: .failed("Couldn't reach GitHub."))
}
