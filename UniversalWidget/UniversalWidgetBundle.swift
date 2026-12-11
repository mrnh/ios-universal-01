import SwiftUI
import WidgetKit

/// Entry point of the widget extension: lists every widget the app offers.
@main
struct UniversalWidgetBundle: WidgetBundle {
    var body: some Widget {
        CardWidget()
        GitHubStreakWidget()
    }
}
