//
//  MetraTimerIntents.swift
//  Metra
//
//  App-side implementations for Live Activity and widget button intents.
//

import ActivityKit
import AppIntents
import Foundation
import UserNotifications
import WidgetKit

struct ToggleTimerIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Pause or Resume Timer"
    static var openAppWhenRun = false

    @Parameter(title: "Timer ID")
    var timerID: String

    init() {}

    init(timerID: String) {
        self.timerID = timerID
    }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: timerID) else { return .result() }
        let snapshot = await MainActor.run {
            AppIntentTimerStorage.updateTimer(id: id, mutate: { timer in
                if timer.mode == TimerMode.running.rawValue {
                    timer.remainingSeconds = timer.activeRemainingSeconds
                    timer.endAt = nil
                    timer.mode = TimerMode.paused.rawValue
                } else if timer.mode == TimerMode.paused.rawValue, timer.remainingSeconds > 0 {
                    timer.endAt = Date().addingTimeInterval(Double(timer.remainingSeconds))
                    timer.mode = TimerMode.running.rawValue
                } else if timer.mode == TimerMode.done.rawValue {
                    timer.remainingSeconds = timer.totalSeconds
                    timer.endAt = Date().addingTimeInterval(Double(timer.totalSeconds))
                    timer.mode = TimerMode.running.rawValue
                }
            })
        }
        guard let snapshot else { return .result() }
        WidgetCenter.shared.reloadTimelines(ofKind: "MetraTimerWidget")
        await AppIntentActivityUpdater.update(snapshot)
        return .result()
    }
}

struct ResetTimerIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Reset Timer"
    static var openAppWhenRun = false

    @Parameter(title: "Timer ID")
    var timerID: String

    init() {}

    init(timerID: String) {
        self.timerID = timerID
    }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: timerID) else { return .result() }
        let snapshot = await MainActor.run {
            AppIntentTimerStorage.updateTimer(id: id, mutate: { timer in
                timer.remainingSeconds = timer.totalSeconds
                timer.endAt = nil
                timer.mode = TimerMode.set.rawValue
            })
        }
        guard let snapshot else { return .result() }
        await AppIntentActivityUpdater.end(snapshot)
        return .result()
    }
}

private enum AppIntentTimerStorage {
    private static let appSaveKey = "metra.timers"

    static func updateTimer(id: UUID, mutate: (inout SharedTimerSnapshot) -> Void) -> SharedTimerSnapshot? {
        var snapshots = SharedTimerStorage.load()
        guard let index = snapshots.firstIndex(where: { $0.id == id }) else { return nil }
        mutate(&snapshots[index])
        snapshots[index].updatedAt = Date()
        save(snapshots)
        syncNotification(for: snapshots[index])
        return snapshots[index]
    }

    private static func save(_ snapshots: [SharedTimerSnapshot]) {
        guard let data = try? JSONEncoder().encode(snapshots) else { return }
        SharedTimerStorage.defaults?.set(data, forKey: "metra.shared.timers")
        saveAppTimers(from: snapshots)
    }

    private static func saveAppTimers(from snapshots: [SharedTimerSnapshot]) {
        guard let data = UserDefaults.standard.data(forKey: appSaveKey),
              var timers = try? JSONDecoder().decode([PomodoroTimer].self, from: data) else {
            return
        }

        for snapshot in snapshots {
            guard let index = timers.firstIndex(where: { $0.id == snapshot.id }),
                  let mode = TimerMode(rawValue: snapshot.mode) else { continue }
            timers[index].name = snapshot.name
            timers[index].mode = mode
            timers[index].totalSeconds = snapshot.totalSeconds
            timers[index].remainingSeconds = snapshot.remainingSeconds
            timers[index].endAt = snapshot.endAt
        }

        if let encoded = try? JSONEncoder().encode(timers) {
            UserDefaults.standard.set(encoded, forKey: appSaveKey)
        }
    }

    private static func syncNotification(for snapshot: SharedTimerSnapshot) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [snapshot.id.uuidString])

        guard snapshot.mode == TimerMode.running.rawValue, let endAt = snapshot.endAt else { return }
        let content = UNMutableNotificationContent()
        content.title = snapshot.name
        content.body = "Time's up."
        content.sound = .default

        let interval = max(1, endAt.timeIntervalSinceNow)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: snapshot.id.uuidString, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }
}

private enum AppIntentActivityUpdater {
    static func content(for snapshot: SharedTimerSnapshot) -> ActivityContent<MetraLiveActivityAttributes.ContentState> {
        ActivityContent(
            state: .init(
                name: snapshot.name,
                mode: snapshot.mode,
                totalSeconds: snapshot.totalSeconds,
                remainingSeconds: snapshot.activeRemainingSeconds,
                endAt: snapshot.endAt,
                updatedAt: Date()
            ),
            staleDate: nil
        )
    }

    static func update(_ snapshot: SharedTimerSnapshot) async {
        guard let activity = Activity<MetraLiveActivityAttributes>.activities.first(where: { $0.attributes.timerID == snapshot.id.uuidString }) else { return }
        await activity.update(content(for: snapshot))
    }

    static func end(_ snapshot: SharedTimerSnapshot) async {
        guard let activity = Activity<MetraLiveActivityAttributes>.activities.first(where: { $0.attributes.timerID == snapshot.id.uuidString }) else { return }
        await activity.end(content(for: snapshot), dismissalPolicy: .immediate)
    }
}

private extension SharedTimerSnapshot {
    var activeRemainingSeconds: Int {
        guard mode == TimerMode.running.rawValue, let endAt else { return remainingSeconds }
        return max(0, Int(endAt.timeIntervalSinceNow.rounded()))
    }
}
