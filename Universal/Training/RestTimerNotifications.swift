import Foundation
import OSLog
@preconcurrency import UserNotifications

/// The rest timer's signals while the app is in the background or the phone is locked: a local
/// notification with sound each time a set's rest is over, and when the whole timer has run out.
/// In the app the same moments only play the sound (no banner); the screen shows the countdown.
@MainActor
final class RestTimerNotifications: NSObject, UNUserNotificationCenterDelegate {
    static let shared = RestTimerNotifications()

    private let center = UNUserNotificationCenter.current()
    nonisolated private static let prefix = "rest-timer."
    /// What is scheduled now, so unchanged timers are not scheduled again on every change.
    private var scheduled: String?

    /// Sets this object as the notification delegate; call once at launch.
    func activate() {
        center.delegate = self
    }

    /// Schedules the notifications of the running rest timer, or removes them when none runs.
    func update(data: TrainingData?, now: Date = .now) {
        let moments = Self.moments(data: data, now: now)
        let signature = moments.map { "\($0.date.timeIntervalSince1970):\($0.title)" }.joined(separator: "|")
        guard signature != scheduled else { return }
        scheduled = signature

        center.removePendingNotificationRequests(withIdentifiers: (0..<maxAccessorySets + 1).map { "\(Self.prefix)\($0)" })
        guard !moments.isEmpty else { return }
        Task {
            let settings = await center.notificationSettings()
            if settings.authorizationStatus == .notDetermined {
                _ = try? await center.requestAuthorization(options: [.alert, .sound])
            }
            for (index, moment) in moments.enumerated() {
                let content = UNMutableNotificationContent()
                content.title = moment.title
                content.body = moment.body
                content.sound = .default
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, moment.date.timeIntervalSinceNow), repeats: false)
                do {
                    try await center.add(UNNotificationRequest(identifier: "\(Self.prefix)\(index)", content: content, trigger: trigger))
                } catch {
                    Logger.training.error("Rest notification could not be scheduled: \(error)")
                }
            }
        }
    }

    /// The moments still ahead at which the running timer's rests end.
    nonisolated static func moments(data: TrainingData?, now: Date) -> [(date: Date, title: String, body: String)] {
        guard let data, let cycle = data.currentCycle, let timer = cycle.timer, timer.pausedAt == nil,
              let started = TrainingTime.date(timer.startedAt), let plan = cycle.activePlan,
              let card = data.cards(cycle, plan).first(where: { $0.cardKey == timer.card })
        else { return [] }
        let sets = max(1, card.sets.count)
        let rest = max(1, card.rest)
        return (1...sets).compactMap { set in
            let date = started.addingTimeInterval(Double(set * rest))
            guard date > now else { return nil }
            if set == sets {
                return (date, "Rest timer done", card.name)
            }
            return (date, "Rest over", "\(card.name): time for set \(set + 1)")
        }
    }

    // While the app is open, only the sound plays
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        notification.request.identifier.hasPrefix(Self.prefix) ? [.sound] : [.banner, .sound]
    }
}
