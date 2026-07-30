//
//  PomodoroTimer.swift
//  Metra
//
//  The per-timer data model. Timekeeping is driven off an absolute `endAt`
//  wall-clock timestamp rather than a decrementing counter, so the remaining
//  time stays accurate across backgrounding, screen-off and lock.
//

import Foundation

enum TimerMode: String, Codable {
    case set        // parked / idle — pull the pill to set a duration
    case running    // counting down
    case paused     // held, not counting
    case done       // reached 0:00, waiting for the user
}

struct PomodoroTimer: Identifiable, Codable {
    var id: UUID = UUID()
    var name: String
    var colorIndex: Int = 0         // index into TimerStore.accents, assigned at creation
    var mode: TimerMode = .set
    var totalSeconds: Int = 0       // the set duration
    var remainingSeconds: Int = 0   // recomputed from `endAt` while running
    var endAt: Date? = nil          // only meaningful while running
}

extension PomodoroTimer {
    /// The text shown inside the pill. Done reads 0:00 — the header's
    /// "· COMPLETE" and the green field already tell the story.
    var timeText: String {
        let minutes = remainingSeconds / 60
        let seconds = remainingSeconds % 60
        return "\(minutes):" + String(format: "%02d", seconds)
    }

    /// Elapsed fraction 0→1, used to drain the running gradient toward white.
    var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        if mode == .running, let endAt {
            let remaining = max(0, endAt.timeIntervalSinceNow)
            return 1 - remaining / Double(totalSeconds)
        }
        return 1 - Double(remainingSeconds) / Double(totalSeconds)
    }

    var isEmpty: Bool { mode == .set && totalSeconds == 0 }
}
