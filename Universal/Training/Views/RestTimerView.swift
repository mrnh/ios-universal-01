import SwiftUI

/// The rest timer of the exercise in focus: a bar with a segment per set, the rest left in large
/// digits, and Start / Pause / Resume / Reset, "+15s" and "Next Exercise". It runs for rest × sets
/// from the start; ticking sets doesn't change it. Haptics mark the last 3 seconds of each rest and its end.
struct RestTimerView: View {
    let card: ExerciseCard
    let timer: RestTimerState?
    let onAction: (RestTimerAction) -> Void
    let onNext: (() -> Void)?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            RestTimerContent(
                reading: RestTimerReading(timer: timer, card: card.cardKey, rest: card.rest, sets: card.sets.count, now: context.date),
                canNext: onNext != nil,
                allDone: card.allDone,
                onAction: onAction,
                onNext: onNext
            )
        }
    }
}

private struct RestTimerContent: View {
    let reading: RestTimerReading
    let canNext: Bool
    let allDone: Bool
    let onAction: (RestTimerAction) -> Void
    let onNext: (() -> Void)?

    @State private var lastElapsed: Double?
    @State private var alert = AlertEvent()

    struct AlertEvent: Equatable {
        var count = 0
        var kind: RestAlert?
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 3) {
                ForEach(0..<reading.sets, id: \.self) { set in
                    let fill = reading.fill(set)
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.secondary.opacity(0.2))
                            Capsule()
                                .fill(fill >= 1 ? Color.green : Color.accentColor)
                                .frame(width: proxy.size.width * fill)
                        }
                    }
                    .frame(height: 6)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Rest timer")
            .accessibilityValue(reading.elapsed == nil ? "Not started" : reading.isDone ? "Done" : "\(reading.left) seconds left")

            HStack(spacing: 12) {
                if reading.isRunning {
                    Text(SetText.minSec(reading.left))
                        .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(reading.paused ? Color.secondary : restColor(reading.left))
                        .contentTransition(.numericText(countsDown: true))
                        .accessibilityIdentifier("training.timer.left")
                } else {
                    Text(reading.isDone ? "Done · \(SetText.minSec(reading.total))" : "\(SetText.minSec(reading.rest)) × \(reading.sets) · \(SetText.minSec(reading.total))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
                controls
            }
            if reading.isRunning {
                Text("\(SetText.minSec(reading.totalLeft)) total")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            if canNext, allDone || reading.isDone {
                Button("Next Exercise", systemImage: "arrow.down") { onNext?() }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("training.timer.next")
            }
        }
        .buttonStyle(.borderless)
        .onChange(of: reading.elapsed) { old, new in
            guard let old, let new, !reading.paused,
                  let kind = RestTimerReading.alert(before: old, after: new, rest: reading.rest, sets: reading.sets)
            else { return }
            alert = AlertEvent(count: alert.count + 1, kind: kind)
        }
        .sensoryFeedback(trigger: alert) { _, event in
            switch event.kind {
            case .tick: .impact(weight: .light)
            case .set: .success
            case .end: .warning
            case nil: nil
            }
        }
    }

    @ViewBuilder
    private var controls: some View {
        if reading.elapsed == nil {
            Button("Start", systemImage: "play.fill") { onAction(.start) }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(.white) // in a list row the icon would take the tint and vanish
                .accessibilityIdentifier("training.timer.start")
        } else if reading.isDone {
            Button("Restart", systemImage: "arrow.clockwise") { onAction(.start) }
                .buttonStyle(.bordered)
        } else if reading.paused {
            Button("Reset", systemImage: "arrow.counterclockwise") { onAction(.reset) }
                .labelStyle(.iconOnly)
                .buttonStyle(.bordered)
                .accessibilityIdentifier("training.timer.reset")
            Button("Resume", systemImage: "play.fill") { onAction(.resume) }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(.white) // in a list row the icon would take the tint and vanish
                .accessibilityIdentifier("training.timer.resume")
        } else {
            Button("+15s") { onAction(.addRest) }
                .buttonStyle(.bordered)
                .accessibilityLabel("15 seconds more rest")
            Button("Pause", systemImage: "pause.fill") { onAction(.pause) }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("training.timer.pause")
        }
    }
}
