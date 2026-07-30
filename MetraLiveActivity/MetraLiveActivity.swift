//
//  MetraLiveActivity.swift
//  MetraLiveActivity
//

import WidgetKit
import SwiftUI
import AppIntents

struct TimerEntry: TimelineEntry {
    let date: Date
    let timer: SharedTimerSnapshot?
}

struct TimerProvider: TimelineProvider {
    func placeholder(in context: Context) -> TimerEntry {
        TimerEntry(date: .now, timer: .previewRunning)
    }

    func getSnapshot(in context: Context, completion: @escaping (TimerEntry) -> Void) {
        completion(TimerEntry(date: .now, timer: SharedTimerStorage.firstActiveTimer() ?? .previewRunning))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TimerEntry>) -> Void) {
        let timer = SharedTimerStorage.firstActiveTimer()
        let entry = TimerEntry(date: .now, timer: timer)
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 1, to: .now) ?? .now.addingTimeInterval(60)
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }
}

struct MetraLiveActivityEntryView: View {
    @Environment(\.widgetFamily) private var family
    var entry: TimerEntry

    var body: some View {
        Group {
            if let timer = entry.timer {
                timerContent(timer)
            } else {
                emptyContent
            }
        }
        .containerBackground(for: .widget) {
            widgetBackground
        }
    }

    private func timerContent(_ timer: SharedTimerSnapshot) -> some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 10 : 14) {
            HStack {
                Text(timer.name.uppercased())
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .tracking(1.2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Image(systemName: timer.mode == "running" ? "timer" : "pause.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            if timer.mode == "running", let endAt = timer.endAt {
                Text(timerInterval: Date()...endAt, countsDown: true)
                    .font(.system(size: family == .systemSmall ? 32 : 42, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .minimumScaleFactor(0.55)
            } else {
                Text(timeText(timer.activeRemainingSeconds))
                    .font(.system(size: family == .systemSmall ? 32 : 42, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .minimumScaleFactor(0.55)
            }

            if family != .systemSmall {
                HStack(spacing: 8) {
                    Button(intent: ToggleTimerIntent(timerID: timer.id.uuidString)) {
                        Label(timer.mode == "running" ? "Pause" : "Resume", systemImage: timer.mode == "running" ? "pause.fill" : "play.fill")
                    }
                    Button(intent: ResetTimerIntent(timerID: timer.id.uuidString)) {
                        Label("Reset", systemImage: "arrow.counterclockwise")
                    }
                }
                .font(.system(size: 12, weight: .semibold))
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(16)
    }

    private var emptyContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("METRA")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .tracking(1.2)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Text("No active timer")
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)
            Text("Start one in the app.")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .padding(16)
    }

    private var widgetBackground: some View {
        Rectangle()
            .fill(.background)
            .overlay(alignment: .top) {
                LinearGradient(
                    colors: [Color(hex: 0xFF8360).opacity(0.22), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
    }

    private func timeText(_ seconds: Int) -> String {
        let minutes = seconds / 60
        let seconds = seconds % 60
        return "\(minutes):" + String(format: "%02d", seconds)
    }
}

struct MetraLiveActivity: Widget {
    let kind: String = metraWidgetKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TimerProvider()) { entry in
            MetraLiveActivityEntryView(entry: entry)
        }
        .configurationDisplayName("Metra Timer")
        .description("Track your active Metra timer.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

extension SharedTimerSnapshot {
    static let previewRunning = SharedTimerSnapshot(
        id: UUID(),
        name: "Timer 1",
        mode: "running",
        totalSeconds: 25 * 60,
        remainingSeconds: 15 * 60,
        endAt: Date().addingTimeInterval(15 * 60),
        updatedAt: .now
    )
}

extension Color {
    init(hex: UInt, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

#Preview(as: .systemSmall) {
    MetraLiveActivity()
} timeline: {
    TimerEntry(date: .now, timer: .previewRunning)
}

#Preview(as: .systemMedium) {
    MetraLiveActivity()
} timeline: {
    TimerEntry(date: .now, timer: .previewRunning)
}
