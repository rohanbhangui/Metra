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
    var totalSeconds: Int = 0       // the original set duration
    var remainingSeconds: Int = 0   // recomputed from `endAt` while running
    var endAt: Date? = nil          // only meaningful while running
    var isBreak: Bool = false       // transient break runs never replace totalSeconds

    init(
        id: UUID = UUID(),
        name: String,
        colorIndex: Int = 0,
        mode: TimerMode = .set,
        totalSeconds: Int = 0,
        remainingSeconds: Int = 0,
        endAt: Date? = nil,
        isBreak: Bool = false
    ) {
        self.id = id
        self.name = name
        self.colorIndex = colorIndex
        self.mode = mode
        self.totalSeconds = totalSeconds
        self.remainingSeconds = remainingSeconds
        self.endAt = endAt
        self.isBreak = isBreak
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, colorIndex, mode, totalSeconds, remainingSeconds, endAt, isBreak
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decode(String.self, forKey: .name)
        colorIndex = try container.decodeIfPresent(Int.self, forKey: .colorIndex) ?? 0
        mode = try container.decodeIfPresent(TimerMode.self, forKey: .mode) ?? .set
        totalSeconds = try container.decodeIfPresent(Int.self, forKey: .totalSeconds) ?? 0
        remainingSeconds = try container.decodeIfPresent(Int.self, forKey: .remainingSeconds) ?? 0
        endAt = try container.decodeIfPresent(Date.self, forKey: .endAt)
        isBreak = try container.decodeIfPresent(Bool.self, forKey: .isBreak) ?? false
    }
}

extension PomodoroTimer {
    static let breakSeconds = 5 * 60

    var activeTotalSeconds: Int {
        isBreak ? Self.breakSeconds : totalSeconds
    }

    /// The text shown inside the pill. Done reads 0:00 — the header's
    /// "· COMPLETE" and the green field already tell the story.
    var timeText: String {
        let minutes = remainingSeconds / 60
        let seconds = remainingSeconds % 60
        return "\(minutes):" + String(format: "%02d", seconds)
    }

    /// Elapsed fraction 0→1, used to drain the running gradient toward white.
    var progress: Double {
        let total = activeTotalSeconds
        guard total > 0 else { return 0 }
        if mode == .running, let endAt {
            let remaining = max(0, endAt.timeIntervalSinceNow)
            return 1 - remaining / Double(total)
        }
        return 1 - Double(remainingSeconds) / Double(total)
    }

    var isEmpty: Bool { mode == .set && totalSeconds == 0 }
}
