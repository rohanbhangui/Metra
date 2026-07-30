//
//  LiveActivitySupport.swift
//  Metra
//
//  App-side ActivityKit bridge and App Group snapshots for widgets.
//

import Foundation
import ActivityKit
import WidgetKit

private let metraAppGroupID = "group.com.plaendesignco.Metra"
private let metraSharedTimersKey = "metra.shared.timers"
private let metraWidgetKind = "MetraTimerWidget"

struct MetraLiveActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var name: String
        var mode: String
        var totalSeconds: Int
        var remainingSeconds: Int
        var endAt: Date?
        var updatedAt: Date
    }

    var timerID: String
}

struct SharedTimerSnapshot: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var mode: String
    var totalSeconds: Int
    var remainingSeconds: Int
    var endAt: Date?
    var updatedAt: Date

    var isActive: Bool {
        mode == TimerMode.running.rawValue || mode == TimerMode.paused.rawValue
    }
}

enum SharedTimerStorage {
    static var defaults: UserDefaults? {
        UserDefaults(suiteName: metraAppGroupID)
    }

    static func save(_ timers: [PomodoroTimer]) {
        let snapshots = timers.map { timer in
            SharedTimerSnapshot(
                id: timer.id,
                name: timer.name,
                mode: timer.mode.rawValue,
                totalSeconds: timer.totalSeconds,
                remainingSeconds: timer.remainingSeconds,
                endAt: timer.endAt,
                updatedAt: Date()
            )
        }
        guard let data = try? JSONEncoder().encode(snapshots) else { return }
        defaults?.set(data, forKey: metraSharedTimersKey)
        WidgetCenter.shared.reloadTimelines(ofKind: metraWidgetKind)
    }

    static func load() -> [SharedTimerSnapshot] {
        guard let data = defaults?.data(forKey: metraSharedTimersKey),
              let snapshots = try? JSONDecoder().decode([SharedTimerSnapshot].self, from: data) else {
            return []
        }
        return snapshots
    }
}

enum MetraLiveActivityCoordinator {
    static func sync(timers: [PomodoroTimer]) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        guard let active = timers.first(where: { $0.mode == .running || $0.mode == .paused }) else {
            await endAll()
            return
        }

        let state = MetraLiveActivityAttributes.ContentState(
            name: active.name,
            mode: active.mode.rawValue,
            totalSeconds: active.totalSeconds,
            remainingSeconds: active.remainingSeconds,
            endAt: active.endAt,
            updatedAt: Date()
        )
        let content = ActivityContent(state: state, staleDate: active.endAt)

        if let existing = Activity<MetraLiveActivityAttributes>.activities.first(where: { $0.attributes.timerID == active.id.uuidString }) {
            await existing.update(content)
            return
        }

        for activity in Activity<MetraLiveActivityAttributes>.activities where activity.attributes.timerID != active.id.uuidString {
            await activity.end(nil, dismissalPolicy: .immediate)
        }

        do {
            _ = try Activity.request(
                attributes: MetraLiveActivityAttributes(timerID: active.id.uuidString),
                content: content,
                pushType: nil
            )
        } catch {
            // Live Activities can be disabled or rate-limited; the in-app timer remains authoritative.
        }
    }

    static func endAll() async {
        for activity in Activity<MetraLiveActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
