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
                    .widgetURL(metraTimerURL(timerID: timer.id.uuidString))
            } else {
                emptyContent
            }
        }
        .containerBackground(for: .widget) {
            widgetBackground
        }
    }

    private func timerContent(_ timer: SharedTimerSnapshot) -> some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 9 : 12) {
            if family == .systemSmall {
                HStack {
                    Text(timer.name.uppercased())
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .tracking(1.2)
                        .foregroundStyle(Color.white.opacity(0.58))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 8)
                    Image(systemName: timer.mode == "running" ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.72))
                }
            } else {
                Text(widgetTitle(for: timer))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .tracking(1.2)
                    .foregroundStyle(Color.white.opacity(0.58))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: 0)

            HStack(alignment: .bottom, spacing: 10) {
                timeView(timer)

                if family != .systemSmall {
                    Spacer(minLength: 6)
                    widgetAction(
                        systemName: timer.mode == "running" ? "pause.fill" : "play.fill",
                        intent: ToggleTimerIntent(timerID: timer.id.uuidString)
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if family != .systemSmall {
                ProgressView(value: progress(timer))
                    .tint(Color(hex: 0xFF8360))
                    .background(Color.white.opacity(0.16), in: Capsule())
                    .frame(height: 6)
            }
        }
        .padding(16)
    }

    @ViewBuilder
    private func timeView(_ timer: SharedTimerSnapshot) -> some View {
        if timer.mode == "running", let endAt = timer.endAt {
            Text(timerInterval: Date()...endAt, countsDown: true)
                .font(.system(size: family == .systemSmall ? 32 : 42, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .minimumScaleFactor(0.55)
                .lineLimit(1)
                .invalidatableContent()
        } else {
            Text(timeText(timer.activeRemainingSeconds))
                .font(.system(size: family == .systemSmall ? 32 : 42, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .minimumScaleFactor(0.55)
                .lineLimit(1)
                .invalidatableContent()
        }
    }

    private func widgetAction<I: LiveActivityIntent>(systemName: String, intent: I) -> some View {
        Button(intent: intent) {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 42, height: 42)
                .background(.white, in: Circle())
        }
        .buttonStyle(.plain)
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
                .foregroundStyle(.white)
            Text("Start one in the app.")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .padding(16)
    }

    private func widgetTitle(for timer: SharedTimerSnapshot) -> String {
        let name = timer.name.uppercased()
        switch timer.mode {
        case "paused": return "\(name) · PAUSED"
        case "done": return "\(name) · COMPLETE"
        default: return name
        }
    }

    private var widgetBackground: some View {
        Color.black
            .overlay(alignment: .top) {
                LinearGradient(
                    colors: [Color.white.opacity(0.10), .clear],
                    startPoint: .top,
                    endPoint: .center
                )
            }
            .overlay(alignment: .topTrailing) {
                Color(hex: 0xFF8360)
                    .opacity(0.26)
                    .blur(radius: 28)
                    .frame(width: 92, height: 92)
                    .offset(x: 18, y: -34)
            }
    }

    private func timeText(_ seconds: Int) -> String {
        let minutes = seconds / 60
        let seconds = seconds % 60
        return "\(minutes):" + String(format: "%02d", seconds)
    }

    private func progress(_ timer: SharedTimerSnapshot) -> Double {
        guard timer.totalSeconds > 0 else { return 0 }
        return Double(timer.totalSeconds - timer.activeRemainingSeconds) / Double(timer.totalSeconds)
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
