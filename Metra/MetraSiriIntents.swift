//
//  MetraSiriIntents.swift
//  Metra
//
//  Siri / App Shortcuts / Shortcuts-app integration.
//
//  • TimerEntity + TimerEntityQuery  — lets the Shortcuts app show a timer
//    picker so users don't have to type names by hand.
//  • Four action intents (start / pause / resume / complete) and one query
//    intent (get status / remaining time).
//  • All mutating intents write only to the shared app-group container.
//    TimerStore.mergeSharedSnapshots() picks up the changes (including
//    brand-new timers from StartMetraTimerIntent) next time the app is active.
//
//  Duration rules for StartMetraTimerIntent
//  ─────────────────────────────────────────
//  • Siri asks for a duration when starting a timer
//  • Seconds given      → ceil(totalSeconds / 60), min 1 minute
//  • Over 99 minutes    → capped at 99 minutes, Siri notes the cap
//

import ActivityKit
import AppIntents
import Foundation
import UserNotifications
import WidgetKit

// MARK: - Timer entity

/// A lightweight reference to a Metra timer, used as a parameter type in
/// Shortcuts so users get a picker instead of a free-text field.
struct TimerEntity: AppEntity {
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Timer")
    static var defaultQuery = TimerEntityQuery()

    var id: UUID
    var name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

struct TimerEntityQuery: EntityQuery {
    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [TimerEntity] {
        SiriTimerStorage.loadAll()
            .filter { identifiers.contains($0.id) }
            .map { TimerEntity(id: $0.id, name: $0.name) }
    }

    @MainActor
    func suggestedEntities() async throws -> [TimerEntity] {
        SiriTimerStorage.loadAll()
            .map { TimerEntity(id: $0.id, name: $0.name) }
    }
}

// MARK: - Start timer
// Uses a plain String for name because the timer may not exist yet.

struct StartMetraTimerIntent: AppIntent {
    static var title: LocalizedStringResource = "Start a Metra Timer"
    static var description = IntentDescription("Start or create a named timer in Metra.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Timer Name", requestValueDialog: "What should I name the timer?")
    var name: String

    /// Required so Siri can ask for natural spoken durations like "90 seconds".
    @Parameter(title: "Duration", requestValueDialog: "For how long?")
    var duration: Measurement<UnitDuration>

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let minutes = SiriTimerStorage.resolvedMinutes(from: duration)
        guard let snapshot = SiriTimerStorage.startTimer(name: name, durationMinutes: minutes) else {
            return .result(dialog: "Something went wrong starting \(name).")
        }
        await SiriActivityUpdater.startOrUpdate(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: "Starting \(name) for \(minutes) \(minutes == 1 ? "minute" : "minutes").")
    }
}

// MARK: - Pause timer

struct PauseMetraTimerIntent: AppIntent {
    static var title: LocalizedStringResource = "Pause a Metra Timer"
    static var description = IntentDescription("Pause the active Metra timer, or pick one by name.")
    static var openAppWhenRun: Bool = false

    /// Optional — if omitted the currently running timer is paused.
    @Parameter(title: "Timer")
    var timer: TimerEntity?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        // Fall back to the actively running timer when none specified.
        let active = SiriTimerStorage.activeTimerSnapshot()
        let targetID = timer?.id ?? active?.id
        let targetName = timer?.name ?? active?.name ?? "the timer"

        guard let targetID else {
            return .result(dialog: "There's no active timer running in Metra right now.")
        }
        guard let snapshot = SiriTimerStorage.updateTimer(id: targetID, mutate: { t in
            guard t.mode == TimerMode.running.rawValue else { return }
            t.remainingSeconds = t.activeRemainingSeconds
            t.endAt = nil
            t.mode = TimerMode.paused.rawValue
        }) else {
            return .result(dialog: "Couldn't find a running timer named \(targetName) in Metra.")
        }
        SiriNotificationSync.sync(snapshot)
        await SiriActivityUpdater.startOrUpdate(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: "Paused \(targetName).")
    }
}

// MARK: - Resume timer

struct ResumeMetraTimerIntent: AppIntent {
    static var title: LocalizedStringResource = "Resume a Metra Timer"
    static var description = IntentDescription("Resume a paused Metra timer.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Timer")
    var timer: TimerEntity

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let snapshot = SiriTimerStorage.updateTimer(id: timer.id, mutate: { t in
            guard t.mode == TimerMode.paused.rawValue, t.remainingSeconds > 0 else { return }
            t.endAt = Date().addingTimeInterval(Double(t.remainingSeconds))
            t.mode = TimerMode.running.rawValue
        }) else {
            return .result(dialog: "Couldn't find a paused timer named \(timer.name) in Metra.")
        }
        SiriNotificationSync.sync(snapshot)
        await SiriActivityUpdater.startOrUpdate(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: "Resumed \(timer.name).")
    }
}

// MARK: - Complete timer

struct CompleteMetraTimerIntent: AppIntent {
    static var title: LocalizedStringResource = "Complete a Metra Timer"
    static var description = IntentDescription("Mark a running or paused Metra timer as complete.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Timer")
    var timer: TimerEntity

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let snapshot = SiriTimerStorage.updateTimer(id: timer.id, mutate: { t in
            guard t.mode == TimerMode.running.rawValue || t.mode == TimerMode.paused.rawValue else { return }
            t.remainingSeconds = 0
            t.endAt = nil
            t.mode = TimerMode.done.rawValue
        }) else {
            return .result(dialog: "Couldn't find an active timer named \(timer.name) in Metra.")
        }
        SiriNotificationSync.cancel(id: snapshot.id)
        await SiriActivityUpdater.end(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: "Marked \(timer.name) as complete.")
    }
}

// MARK: - Get timer status

struct GetMetraTimerStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "Get Metra Timer Status"
    static var description = IntentDescription(
        "Returns the remaining seconds on a timer. Use in Shortcuts to build conditional automations."
    )
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Timer")
    var timer: TimerEntity

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        guard let snapshot = SiriTimerStorage.loadAll().first(where: { $0.id == timer.id }) else {
            return .result(value: 0, dialog: "Couldn't find \(timer.name) in Metra.")
        }

        let remaining = snapshot.mode == TimerMode.running.rawValue
            ? snapshot.activeRemainingSeconds
            : snapshot.remainingSeconds

        let statusLabel: String
        switch snapshot.mode {
        case TimerMode.running.rawValue: statusLabel = "running"
        case TimerMode.paused.rawValue:  statusLabel = "paused"
        case TimerMode.done.rawValue:    statusLabel = "complete"
        default:                         statusLabel = "not started"
        }

        let timeDescription: String
        if remaining > 0 {
            let mins = remaining / 60
            let secs = remaining % 60
            timeDescription = secs > 0
                ? ", \(mins) minute\(mins == 1 ? "" : "s") \(secs) second\(secs == 1 ? "" : "s") remaining"
                : ", \(mins) minute\(mins == 1 ? "" : "s") remaining"
        } else {
            timeDescription = ""
        }

        return .result(value: remaining, dialog: "\(timer.name) is \(statusLabel)\(timeDescription).")
    }
}

// MARK: - App Shortcuts

struct MetraAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartMetraTimerIntent(),
            phrases: [
                "Start a timer in \(.applicationName)",
                "Create a timer in \(.applicationName)",
                "Start a custom timer in \(.applicationName)",
            ],
            shortTitle: "Start Timer",
            systemImageName: "timer"
        )
        AppShortcut(
            intent: PauseMetraTimerIntent(),
            phrases: [
                "Pause \(\.$timer) in \(.applicationName)",
                "Pause timer in \(.applicationName)",
                "Stop \(\.$timer) in \(.applicationName)",
                "Stop timer in \(.applicationName)",
            ],
            shortTitle: "Pause Timer",
            systemImageName: "pause.fill"
        )
        AppShortcut(
            intent: ResumeMetraTimerIntent(),
            phrases: [
                "Resume \(\.$timer) in \(.applicationName)",
                "Unpause \(\.$timer) in \(.applicationName)",
            ],
            shortTitle: "Resume Timer",
            systemImageName: "play.fill"
        )
        AppShortcut(
            intent: CompleteMetraTimerIntent(),
            phrases: [
                "Complete \(\.$timer) in \(.applicationName)",
                "Mark \(\.$timer) complete in \(.applicationName)",
            ],
            shortTitle: "Complete Timer",
            systemImageName: "checkmark.circle.fill"
        )
        AppShortcut(
            intent: GetMetraTimerStatusIntent(),
            phrases: [
                "Check \(\.$timer) in \(.applicationName)",
                "How long is left on \(\.$timer) in \(.applicationName)",
            ],
            shortTitle: "Timer Status",
            systemImageName: "clock"
        )
    }
}

// MARK: - Siri Timer Storage

/// All methods are @MainActor because they access UserDefaults synchronously.
@MainActor
enum SiriTimerStorage {
    private static let appGroupID = "group.com.plaendesignco.Metra"
    private static let sharedTimersKey = "metra.shared.timers"

    // MARK: Duration helpers

    static func resolvedMinutesRaw(from measurement: Measurement<UnitDuration>?) -> Int {
        guard let measurement else { return 15 }
        let secs = measurement.converted(to: .seconds).value
        return Int(ceil(secs / 60.0))
    }

    static func resolvedMinutes(from measurement: Measurement<UnitDuration>?) -> Int {
        max(1, min(99, resolvedMinutesRaw(from: measurement)))
    }

    // MARK: Read

    /// All snapshots — used by TimerEntityQuery to populate the Shortcuts picker.
    static func loadAll() -> [SharedTimerSnapshot] {
        load()
    }

    /// The first snapshot currently in the running state, or nil.
    static func activeTimerSnapshot() -> SharedTimerSnapshot? {
        load().first(where: { $0.mode == TimerMode.running.rawValue })
    }

    // MARK: Write

    /// Finds a timer by name (case-insensitive) and starts it, or creates a
    /// new one if no match exists. Returns the updated snapshot, or nil on failure.
    static func startTimer(name: String, durationMinutes: Int) -> SharedTimerSnapshot? {
        let seconds = max(60, min(99 * 60, durationMinutes * 60))
        let trimmed = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(22))
        let effectiveName = trimmed.isEmpty ? "Timer" : trimmed
        let nameLower = effectiveName.lowercased()
        let endAt = Date().addingTimeInterval(Double(seconds))

        var snapshots = load()
        let existingID = snapshots.first(where: { $0.name.lowercased() == nameLower })?.id ?? UUID()
        let snapshot = SharedTimerSnapshot(
            id: existingID,
            name: effectiveName,
            mode: TimerMode.running.rawValue,
            totalSeconds: seconds,
            remainingSeconds: seconds,
            endAt: endAt,
            updatedAt: Date()
        )

        if let idx = snapshots.firstIndex(where: { $0.id == existingID }) {
            snapshots[idx] = snapshot
        } else {
            snapshots.append(snapshot)
        }

        save(snapshots)
        SiriNotificationSync.schedule(id: existingID, name: effectiveName, at: endAt)
        return snapshot
    }

    /// Mutates the snapshot with the given ID and saves.
    /// Returns the updated snapshot, or nil if not found.
    static func updateTimer(id: UUID, mutate: (inout SharedTimerSnapshot) -> Void) -> SharedTimerSnapshot? {
        var snapshots = load()
        guard let idx = snapshots.firstIndex(where: { $0.id == id }) else { return nil }
        mutate(&snapshots[idx])
        snapshots[idx].updatedAt = Date()
        save(snapshots)
        return snapshots[idx]
    }

    // MARK: Private

    static func load() -> [SharedTimerSnapshot] {
        guard let defaults = UserDefaults(suiteName: appGroupID),
              let data = defaults.data(forKey: sharedTimersKey),
              let snapshots = try? JSONDecoder().decode([SharedTimerSnapshot].self, from: data)
        else { return [] }
        return snapshots
    }

    private static func save(_ snapshots: [SharedTimerSnapshot]) {
        guard let defaults = UserDefaults(suiteName: appGroupID),
              let data = try? JSONEncoder().encode(snapshots) else { return }
        defaults.set(data, forKey: sharedTimersKey)
    }
}

// MARK: - Notification sync

@MainActor
enum SiriNotificationSync {
    static func schedule(id: UUID, name: String, at date: Date) {
        let content = UNMutableNotificationContent()
        content.title = name
        content.body = "Time's up."
        content.sound = .default
        let interval = max(1, date.timeIntervalSinceNow)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: id.uuidString, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    static func cancel(id: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id.uuidString])
    }

    static func sync(_ snapshot: SharedTimerSnapshot) {
        cancel(id: snapshot.id)
        guard snapshot.mode == TimerMode.running.rawValue, let endAt = snapshot.endAt else { return }
        schedule(id: snapshot.id, name: snapshot.name, at: endAt)
    }
}

// MARK: - Live Activity updater

enum SiriActivityUpdater {
    static func startOrUpdate(_ snapshot: SharedTimerSnapshot) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = MetraLiveActivityAttributes.ContentState(
            name: snapshot.name,
            mode: snapshot.mode,
            totalSeconds: snapshot.totalSeconds,
            remainingSeconds: snapshot.activeRemainingSeconds,
            endAt: snapshot.endAt,
            updatedAt: Date()
        )
        let content = ActivityContent(state: state, staleDate: nil)

        if let existing = Activity<MetraLiveActivityAttributes>.activities
            .first(where: { $0.attributes.timerID == snapshot.id.uuidString }) {
            await existing.update(content)
            return
        }

        guard snapshot.mode == TimerMode.running.rawValue else { return }
        for activity in Activity<MetraLiveActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        _ = try? Activity.request(
            attributes: MetraLiveActivityAttributes(timerID: snapshot.id.uuidString),
            content: content,
            pushType: nil
        )
    }

    static func end(_ snapshot: SharedTimerSnapshot) async {
        for activity in Activity<MetraLiveActivityAttributes>.activities
            where activity.attributes.timerID == snapshot.id.uuidString {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}

private extension SharedTimerSnapshot {
    var activeRemainingSeconds: Int {
        guard mode == TimerMode.running.rawValue, let endAt else { return remainingSeconds }
        return max(0, Int(endAt.timeIntervalSinceNow.rounded()))
    }
}
