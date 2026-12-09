import SwiftUI
import WidgetKit

/// A home screen widget that shows a card with static text.
struct CardWidget: Widget {
    static let kind = "CardWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: CardProvider()) { entry in
            CardWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Card")
        .description("A card with a short text.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct CardEntry: TimelineEntry {
    let date: Date
    let title: String
    let message: String

    static let placeholder = CardEntry(
        date: .now,
        title: "Universal-01",
        message: "Hello from your home screen."
    )
}

/// The content never changes, so there is a single entry and no refresh.
struct CardProvider: TimelineProvider {
    func placeholder(in context: Context) -> CardEntry {
        .placeholder
    }

    func getSnapshot(in context: Context, completion: @escaping (CardEntry) -> Void) {
        completion(.placeholder)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CardEntry>) -> Void) {
        completion(Timeline(entries: [.placeholder], policy: .never))
    }
}

struct CardWidgetView: View {
    let entry: CardEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "note.text")
                .font(.title2)
                .foregroundStyle(.tint)
            Spacer(minLength: 0)
            Text(entry.title)
                .font(.headline)
                .lineLimit(1)
            Text(entry.message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

#Preview(as: .systemSmall) {
    CardWidget()
} timeline: {
    CardEntry.placeholder
}

#Preview(as: .systemMedium) {
    CardWidget()
} timeline: {
    CardEntry.placeholder
}
