//
//  TimerStore.swift
//  Metra
//
//  Owns the list of timers, the wall-clock tick, persistence and the
//  state transitions described in the design handoff.
//

import AudioToolbox
import SwiftUI
import UserNotifications
#if canImport(UIKit)
import UIKit
#endif

@Observable
final class TimerStore {
    var timers: [PomodoroTimer]
    /// First-launch flag for the wordless pill demo.
    var hasSeenDemo: Bool
    /// Teaching hints show on the first three launches and after any 48h gap,
    /// then the hint row only carries transient gesture feedback.
    let showsTeachingHints: Bool

    /// Accent palette. Each timer gets a random one at creation.
    /// Orange only for now — add colors back here to re-enable variety.
    static let accents: [Color] = [
        Color(hex: 0xFF8360), // orange
    ]
    private let saveKey = "metra.timers"
    private var lastLocalSaveAt = Date.distantPast
    private let demoKey = "metra.hasSeenDemo"
    private let launchCountKey = "metra.launchCount"
    private let lastLaunchKey = "metra.lastLaunch"

    init() {
        let defaults = UserDefaults.standard
        hasSeenDemo = defaults.bool(forKey: demoKey)

        let launches = defaults.integer(forKey: launchCountKey) + 1
        defaults.set(launches, forKey: launchCountKey)
        let lastLaunch = defaults.object(forKey: lastLaunchKey) as? Date
        showsTeachingHints = launches <= 3
            || lastLaunch.map { Date().timeIntervalSince($0) > 48 * 3600 } ?? true
        defaults.set(Date(), forKey: lastLaunchKey)
        if let data = defaults.data(forKey: saveKey),
           let saved = try? JSONDecoder().decode([PomodoroTimer].self, from: data),
           !saved.isEmpty {
            timers = saved
        } else {
            timers = [PomodoroTimer(name: "Timer 1", colorIndex: Int.random(in: 0..<Self.accents.count))]
        }
        mergeSharedSnapshots()
        // Reconcile any timer that finished while the app was closed.
        tick(fireHaptics: false)
        AppBlocking.sync(timers: timers)
    }

    /// The accent color of the timer at the given page index.
    func accent(_ index: Int) -> Color {
        guard timers.indices.contains(index) else { return Self.accents[0] }
        return Self.accents[timers[index].colorIndex % Self.accents.count]
    }

    // MARK: - Persistence

    func save(syncLiveActivity: Bool = true) {
        if let data = try? JSONEncoder().encode(timers) {
            UserDefaults.standard.set(data, forKey: saveKey)
        }
        SharedTimerStorage.save(timers)
        AppBlocking.sync(timers: timers)
        lastLocalSaveAt = Date()
        if syncLiveActivity {
            Task {
                await MetraLiveActivityCoordinator.sync(timers: timers)
            }
        }
    }

    func markDemoSeen() {
        hasSeenDemo = true
        UserDefaults.standard.set(true, forKey: demoKey)
    }

    func mergeSharedSnapshots() {
        let shared = SharedTimerStorage.load()
        guard !shared.isEmpty else {
            SharedTimerStorage.save(timers)
            return
        }

        var changed = false
        for snapshot in shared {
            guard snapshot.updatedAt > lastLocalSaveAt,
                  let mode = TimerMode(rawValue: snapshot.mode) else { continue }

            if let index = timers.firstIndex(where: { $0.id == snapshot.id }) {
                // Update existing timer from widget / Live Activity intent.
                if timers[index].name != snapshot.name
                    || timers[index].mode != mode
                    || timers[index].totalSeconds != snapshot.totalSeconds
                    || timers[index].remainingSeconds != snapshot.remainingSeconds
                    || timers[index].endAt != snapshot.endAt {
                    timers[index].name = snapshot.name
                    timers[index].mode = mode
                    timers[index].totalSeconds = snapshot.totalSeconds
                    timers[index].remainingSeconds = snapshot.remainingSeconds
                    timers[index].endAt = snapshot.endAt
                    changed = true
                }
            } else {
                // New timer created by a Siri intent — import it.
                let newTimer = PomodoroTimer(
                    id: snapshot.id,
                    name: snapshot.name,
                    colorIndex: Int.random(in: 0..<Self.accents.count),
                    mode: mode,
                    totalSeconds: snapshot.totalSeconds,
                    remainingSeconds: snapshot.remainingSeconds,
                    endAt: snapshot.endAt
                )
                timers.append(newTimer)
                changed = true
            }
        }

        if changed {
            save(syncLiveActivity: true)
        }
    }

    // MARK: - Tick (wall-clock)

    /// Recompute remaining time for running timers from their `endAt`.
    func tick(fireHaptics: Bool = true) {
        var completed = false
        let now = Date()

        for i in timers.indices where timers[i].mode == .running {
            guard let end = timers[i].endAt else { continue }
            let remaining = displayedRemainingSeconds(until: end, now: now)
            if remaining != timers[i].remainingSeconds {
                timers[i].remainingSeconds = remaining
            }
            if remaining == 0 {
                timers[i].mode = .done
                timers[i].endAt = nil
                completed = true
                if fireHaptics {
                    Sounds.playCompletion()
                    if CompletionSound.hapticsEnabled { Haptics.buzzerSequence() }
                }
            }
        }

        if completed { save(syncLiveActivity: true) }
    }

    private func displayedRemainingSeconds(until end: Date, now: Date = Date()) -> Int {
        max(0, Int(ceil(end.timeIntervalSince(now))))
    }

    // MARK: - Transitions

    func start(_ i: Int) {
        guard timers.indices.contains(i), timers[i].remainingSeconds > 0 else { return }
        let end = Date().addingTimeInterval(Double(timers[i].remainingSeconds))
        timers[i].endAt = end
        timers[i].mode = .running
        Notifications.schedule(id: timers[i].id, name: timers[i].name, at: end)
        save()
    }

    func startBreak(_ i: Int, minutes: Int = 5) {
        guard timers.indices.contains(i), timers[i].mode == .done else { return }
        let seconds = minutes == 5 ? PomodoroTimer.breakSeconds : max(1, minutes) * 60
        timers[i].isBreak = true
        timers[i].remainingSeconds = seconds
        let end = Date().addingTimeInterval(Double(seconds))
        timers[i].endAt = end
        timers[i].mode = .running
        Notifications.schedule(id: timers[i].id, name: "\(timers[i].name) break", at: end)
        save()
    }

    func pause(_ i: Int) {
        guard timers.indices.contains(i), timers[i].mode == .running else { return }
        if let end = timers[i].endAt {
            timers[i].remainingSeconds = displayedRemainingSeconds(until: end)
        }
        timers[i].mode = .paused
        timers[i].endAt = nil
        Notifications.cancel(id: timers[i].id)
        save()
    }

    /// `running/paused → done`, force-completes via the drag-down gesture.
    func complete(_ i: Int) {
        guard timers.indices.contains(i),
              timers[i].mode == .running || timers[i].mode == .paused else { return }
        timers[i].mode = .done
        timers[i].remainingSeconds = 0
        timers[i].endAt = nil
        Notifications.cancel(id: timers[i].id)
        save()
    }

    /// `done → running`, re-runs the same length.
    func runAgain(_ i: Int) {
        guard timers.indices.contains(i) else { return }
        timers[i].isBreak = false
        timers[i].remainingSeconds = timers[i].totalSeconds
        start(i)
    }

    /// Hard reset to the original set length (the header `↺` button).
    func reset(_ i: Int) {
        guard timers.indices.contains(i) else { return }
        timers[i].isBreak = false
        timers[i].remainingSeconds = timers[i].totalSeconds
        timers[i].mode = .set
        timers[i].endAt = nil
        Notifications.cancel(id: timers[i].id)
        save()
    }

    /// Clear to 0:00 (swipe down from paused / done).
    func clear(_ i: Int) {
        guard timers.indices.contains(i) else { return }
        timers[i].isBreak = false
        timers[i].totalSeconds = 0
        timers[i].remainingSeconds = 0
        timers[i].mode = .set
        timers[i].endAt = nil
        Notifications.cancel(id: timers[i].id)
        save()
    }

    /// Tap the pill: step to the next 5-minute mark, capped at 99.
    func bumpDuration(_ i: Int) {
        guard timers.indices.contains(i) else { return }
        let currentMinutes = timers[i].totalSeconds / 60
        let minutes = currentMinutes % 5 == 0
            ? currentMinutes + 5
            : ((currentMinutes / 5) + 1) * 5
        let clampedMinutes = min(99, minutes)
        timers[i].isBreak = false
        timers[i].totalSeconds = clampedMinutes * 60
        timers[i].remainingSeconds = clampedMinutes * 60
        timers[i].mode = .set
        timers[i].endAt = nil
        save()
    }

    /// Direct entry: set the duration to an exact number of minutes.
    func setDuration(_ i: Int, minutes: Int) {
        guard timers.indices.contains(i) else { return }
        let m = max(0, min(99, minutes))
        timers[i].isBreak = false
        timers[i].totalSeconds = m * 60
        timers[i].remainingSeconds = m * 60
        timers[i].mode = .set
        timers[i].endAt = nil
        save()
    }

    func rename(_ i: Int, to name: String) {
        guard timers.indices.contains(i) else { return }
        let trimmed = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(22))
        timers[i].name = trimmed.isEmpty ? "Timer \(i + 1)" : trimmed
        save()
    }

    func addTimer() {
        // Random accent, but never the same as the page before it.
        var colorIndex = Int.random(in: 0..<Self.accents.count)
        if let last = timers.last, Self.accents.count > 1 {
            while colorIndex == last.colorIndex {
                colorIndex = Int.random(in: 0..<Self.accents.count)
            }
        }
        timers.append(PomodoroTimer(name: "Timer \(timers.count + 1)", colorIndex: colorIndex))
        save()
    }

    /// Remove a page. The last remaining timer cannot be removed.
    func deleteTimer(_ i: Int) {
        guard timers.count > 1, timers.indices.contains(i) else { return }
        Notifications.cancel(id: timers[i].id)
        timers.remove(at: i)
        save()
    }
}

// MARK: - Haptics

enum Haptics {
    enum Style { case light, medium, rigid }

#if canImport(UIKit)
    static func impact(_ style: Style = .medium) {
        let uiStyle: UIImpactFeedbackGenerator.FeedbackStyle
        switch style {
        case .light: uiStyle = .light
        case .medium: uiStyle = .medium
        case .rigid: uiStyle = .rigid
        }
        UIImpactFeedbackGenerator(style: uiStyle).impactOccurred()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func buzzerSequence() {
        impact(.rigid)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 300_000_000)
            impact(.rigid)
            try? await Task.sleep(nanoseconds: 300_000_000)
            impact(.rigid)
        }
    }
#else
    static func impact(_ style: Style = .medium) {}
    static func success() {}
    static func buzzerSequence() {}
#endif
}

// MARK: - Local notifications

enum Notifications {
    static func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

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
}

// MARK: - Completion Sound

enum CompletionSound: String, CaseIterable, Identifiable {
    case system   // default system alert sound
    case chime    // Calypso notification tone
    case fanfare  // Fanfare notification tone

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system:  return "Default"
        case .chime:   return "Chime"
        case .fanfare: return "Fanfare"
        }
    }

    fileprivate var systemSoundID: SystemSoundID {
        switch self {
        case .system:  return 1007
        case .chime:   return 1022
        case .fanfare: return 1025
        }
    }

    static let storageKey = "metra.completionSound"
    static let soundEnabledKey = "metra.soundEnabled"
    static let hapticsKey = "metra.completionHaptics"

    static var current: CompletionSound {
        let raw = UserDefaults.standard.string(forKey: storageKey) ?? ""
        return CompletionSound(rawValue: raw) ?? .system
    }

    // Defaults to false — sound is opt-in.
    static var soundEnabled: Bool {
        UserDefaults.standard.bool(forKey: soundEnabledKey)
    }

    // Defaults to true — preserves existing behaviour before the toggle existed.
    static var hapticsEnabled: Bool {
        guard UserDefaults.standard.object(forKey: hapticsKey) != nil else { return true }
        return UserDefaults.standard.bool(forKey: hapticsKey)
    }
}

// MARK: - Audio

enum Sounds {
    static func playCompletion() {
        guard CompletionSound.soundEnabled else { return }
        AudioServicesPlaySystemSound(CompletionSound.current.systemSoundID)
    }
}
