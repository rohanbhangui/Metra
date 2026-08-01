//
//  AppIntent.swift
//  MetraLiveActivity
//

import ActivityKit
import AppIntents
import Foundation
import UserNotifications
import WidgetKit

let metraAppGroupID = "group.com.plaendesignco.Metra"
let metraSharedTimersKey = "metra.shared.timers"
let metraWidgetKind = "MetraTimerWidget"

func metraTimerURL(timerID: String) -> URL? {
    URL(string: "metra://timer/\(timerID)")
}

struct SharedTimerSnapshot: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var mode: String
    var totalSeconds: Int
    var remainingSeconds: Int
    var endAt: Date?
    var updatedAt: Date

    var activeRemainingSeconds: Int {
        guard mode == "running", let endAt else { return remainingSeconds }
        return max(0, Int(endAt.timeIntervalSinceNow.rounded()))
    }

    var isActive: Bool {
        mode == "running" || mode == "paused"
    }
}

enum SharedTimerStorage {
    static var defaults: UserDefaults? {
        UserDefaults(suiteName: metraAppGroupID)
    }

    static func load() -> [SharedTimerSnapshot] {
        guard let data = defaults?.data(forKey: metraSharedTimersKey),
              let snapshots = try? JSONDecoder().decode([SharedTimerSnapshot].self, from: data) else {
            return []
        }
        return snapshots
    }

    static func save(_ snapshots: [SharedTimerSnapshot]) {
        guard let data = try? JSONEncoder().encode(snapshots) else { return }
        defaults?.set(data, forKey: metraSharedTimersKey)
    }

    static func firstActiveTimer() -> SharedTimerSnapshot? {
        load().first(where: { $0.isActive })
    }

    static func updateTimer(id: UUID, mutate: (inout SharedTimerSnapshot) -> Void) -> SharedTimerSnapshot? {
        var snapshots = load()
        guard let index = snapshots.firstIndex(where: { $0.id == id }) else { return nil }
        mutate(&snapshots[index])
        snapshots[index].updatedAt = Date()
        save(snapshots)
        syncNotification(for: snapshots[index])
        return snapshots[index]
    }

    private static func syncNotification(for snapshot: SharedTimerSnapshot) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [snapshot.id.uuidString])

        guard snapshot.mode == "running", let endAt = snapshot.endAt else { return }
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


enum TimerIntentActions {
    static func toggle(timerID: String) async {
        guard let id = UUID(uuidString: timerID) else { return }
        guard let snapshot = SharedTimerStorage.updateTimer(id: id, mutate: { timer in
            if timer.mode == "running" {
                timer.remainingSeconds = timer.activeRemainingSeconds
                timer.endAt = nil
                timer.mode = "paused"
            } else if timer.mode == "paused", timer.remainingSeconds > 0 {
                timer.endAt = Date().addingTimeInterval(Double(timer.remainingSeconds))
                timer.mode = "running"
            } else if timer.mode == "done" {
                timer.remainingSeconds = timer.totalSeconds
                timer.endAt = Date().addingTimeInterval(Double(timer.totalSeconds))
                timer.mode = "running"
            }
        }) else { return }
        WidgetCenter.shared.reloadTimelines(ofKind: metraWidgetKind)
        await MetraActivityUpdater.update(snapshot)
    }
}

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
        await TimerIntentActions.toggle(timerID: timerID)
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
        guard let snapshot = SharedTimerStorage.updateTimer(id: id, mutate: { timer in
            timer.remainingSeconds = timer.totalSeconds
            timer.endAt = nil
            timer.mode = "set"
        }) else { return .result() }
        await MetraActivityUpdater.end(snapshot)
        return .result()
    }
}

enum MetraActivityUpdater {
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
