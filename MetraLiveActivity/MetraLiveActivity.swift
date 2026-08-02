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

enum MetraWidgetAppearance {
    private static let appearanceKey = "metra.appearance"

    static func colorScheme(system: ColorScheme) -> ColorScheme {
        switch SharedTimerStorage.defaults?.string(forKey: appearanceKey) ?? "light" {
        case "dark": return .dark
        case "system": return system
        default: return .light
        }
    }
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
    @Environment(\.colorScheme) private var systemColorScheme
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
                        .foregroundStyle(secondaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 8)
                    widgetAction(
                        systemName: timer.mode == "running" ? "pause.fill" : "play.fill",
                        intent: ToggleTimerIntent(timerID: timer.id.uuidString),
                        size: 32,
                        iconSize: 13
                    )
                }
            } else {
                HStack {
                    Text(widgetTitle(for: timer))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .tracking(1.2)
                        .foregroundStyle(secondaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 8)
                }
            }

            Spacer(minLength: 0)

            if family == .systemSmall {
                timeView(timer)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .center, spacing: 10) {
                    timeView(timer)
                    Spacer(minLength: 6)
                    widgetAction(
                        systemName: timer.mode == "running" ? "pause.fill" : "play.fill",
                        intent: ToggleTimerIntent(timerID: timer.id.uuidString)
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                progressView(for: timer)
                    .progressViewStyle(.linear)
                    .tint(Color(hex: 0xFF8360))
                    .frame(height: 4)
            }
        }
        .padding(.horizontal, family == .systemSmall ? 14 : 24)
        .padding(.vertical, family == .systemSmall ? 13 : 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var resolvedColorScheme: ColorScheme {
        MetraWidgetAppearance.colorScheme(system: systemColorScheme)
    }

    private var isDarkMode: Bool {
        resolvedColorScheme == .dark
    }

    private var primaryText: Color {
        isDarkMode ? .white : Color(hex: 0x1B1B1D)
    }

    private var secondaryText: Color {
        isDarkMode ? Color.white.opacity(0.58) : Color(hex: 0x8A847E)
    }

    private var buttonFill: Color {
        isDarkMode ? .white : Color(hex: 0x1B1B1D)
    }

    private var buttonIcon: Color {
        isDarkMode ? .black : .white
    }

    @ViewBuilder
    private func timeView(_ timer: SharedTimerSnapshot) -> some View {
        if timer.mode == "running", let endAt = timer.endAt {
            Text(timerInterval: Date()...endAt, countsDown: true)
                .font(WidgetFont.timer(family == .systemSmall ? 32 : 42))
                .monospacedDigit()
                .tracking(WidgetFont.timerTracking(for: family == .systemSmall ? 32 : 42))
                .foregroundStyle(primaryText)
                .minimumScaleFactor(0.55)
                .lineLimit(1)
        } else {
            Text(timeText(timer.activeRemainingSeconds))
                .font(WidgetFont.timer(family == .systemSmall ? 32 : 42))
                .monospacedDigit()
                .tracking(WidgetFont.timerTracking(for: family == .systemSmall ? 32 : 42))
                .foregroundStyle(primaryText)
                .minimumScaleFactor(0.55)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private func progressView(for timer: SharedTimerSnapshot) -> some View {
        if timer.mode == "running", let endAt = timer.endAt {
            let startAt = endAt.addingTimeInterval(-Double(timer.totalSeconds))
            ProgressView(timerInterval: startAt...endAt, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
        } else {
            ProgressView(value: progress(timer))
        }
    }

    private func widgetAction<I: LiveActivityIntent>(systemName: String, intent: I, size: CGFloat = 42, iconSize: CGFloat = 16) -> some View {
        Button(intent: intent) {
            Image(systemName: systemName)
                .font(.system(size: iconSize, weight: .bold))
                .foregroundStyle(buttonIcon)
                .frame(width: size, height: size)
                .background(buttonFill, in: Circle())
        }
        .buttonStyle(.plain)
    }

    private var emptyContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("METRA")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .tracking(1.2)
                .foregroundStyle(secondaryText)
            Spacer(minLength: 0)
            Text("No active timer")
                .font(WidgetFont.sans(22, .semibold))
                .foregroundStyle(primaryText)
            Text("Start one in the app.")
                .font(WidgetFont.sans(13, .medium))
                .foregroundStyle(secondaryText)
        }
        .padding(.horizontal, family == .systemSmall ? 14 : 24)
        .padding(.vertical, family == .systemSmall ? 13 : 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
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
        let base = isDarkMode ? Color.black : Color(hex: 0xF4F2F0)
        let shine = isDarkMode ? Color.white.opacity(0.10) : Color.white.opacity(0.62)
        let shade = isDarkMode ? Color.clear : Color(hex: 0xD8D2CC).opacity(0.28)

        return base
            .overlay(alignment: .top) {
                LinearGradient(
                    colors: [shine, .clear],
                    startPoint: .top,
                    endPoint: .center
                )
            }
            .overlay(alignment: .bottom) {
                LinearGradient(
                    colors: [.clear, shade],
                    startPoint: .center,
                    endPoint: .bottom
                )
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
        .contentMarginsDisabled()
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
