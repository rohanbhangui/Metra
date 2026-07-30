//
//  MetraLiveActivityLiveActivity.swift
//  MetraLiveActivity
//

import ActivityKit
import WidgetKit
import SwiftUI
import AppIntents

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

struct MetraLiveActivityLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MetraLiveActivityAttributes.self) { context in
            MetraLiveActivityView(context: context)
                .activityBackgroundTint(.clear)
                .activitySystemActionForegroundColor(.primary)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(context.state.name.uppercased())
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .tracking(1.1)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Text(context.state.mode == "running" ? "RUNNING" : "PAUSED")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .tracking(1)
                            .foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    timerText(context.state)
                        .font(.system(size: 22, weight: .medium, design: .rounded))
                        .monospacedDigit()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 10) {
                        Button(intent: ToggleTimerIntent(timerID: context.attributes.timerID)) {
                            Image(systemName: context.state.mode == "running" ? "pause.fill" : "play.fill")
                        }
                        Button(intent: ResetTimerIntent(timerID: context.attributes.timerID)) {
                            Image(systemName: "arrow.counterclockwise")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .tint(.primary)
                }
            } compactLeading: {
                Image(systemName: context.state.mode == "running" ? "timer" : "pause.fill")
                    .font(.system(size: 13, weight: .semibold))
            } compactTrailing: {
                timerText(context.state)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            } minimal: {
                Image(systemName: "timer")
                    .font(.system(size: 12, weight: .semibold))
            }
            .keylineTint(Color(hex: 0xFF8360))
        }
    }

    @ViewBuilder
    private func timerText(_ state: MetraLiveActivityAttributes.ContentState) -> some View {
        if state.mode == "running", let endAt = state.endAt {
            Text(timerInterval: Date()...endAt, countsDown: true)
        } else {
            Text(timeText(state.remainingSeconds))
        }
    }

    private func timeText(_ seconds: Int) -> String {
        let minutes = seconds / 60
        let seconds = seconds % 60
        return "\(minutes):" + String(format: "%02d", seconds)
    }
}

struct MetraLiveActivityView: View {
    let context: ActivityViewContext<MetraLiveActivityAttributes>

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(context.state.name.uppercased())
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .tracking(1.1)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                timerText
                    .font(.system(size: 36, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .minimumScaleFactor(0.65)
            }

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                Button(intent: ToggleTimerIntent(timerID: context.attributes.timerID)) {
                    Image(systemName: context.state.mode == "running" ? "pause.fill" : "play.fill")
                        .frame(width: 30, height: 30)
                }
                Button(intent: ResetTimerIntent(timerID: context.attributes.timerID)) {
                    Image(systemName: "arrow.counterclockwise")
                        .frame(width: 30, height: 30)
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: 24)
                .fill(.background)
                .overlay(alignment: .top) {
                    LinearGradient(
                        colors: [Color(hex: 0xFF8360).opacity(0.2), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
        }
    }

    @ViewBuilder
    private var timerText: some View {
        if context.state.mode == "running", let endAt = context.state.endAt {
            Text(timerInterval: Date()...endAt, countsDown: true)
        } else {
            Text(timeText(context.state.remainingSeconds))
        }
    }

    private func timeText(_ seconds: Int) -> String {
        let minutes = seconds / 60
        let seconds = seconds % 60
        return "\(minutes):" + String(format: "%02d", seconds)
    }
}

extension MetraLiveActivityAttributes {
    fileprivate static var preview: MetraLiveActivityAttributes {
        MetraLiveActivityAttributes(timerID: UUID().uuidString)
    }
}

extension MetraLiveActivityAttributes.ContentState {
    fileprivate static var running: MetraLiveActivityAttributes.ContentState {
        MetraLiveActivityAttributes.ContentState(
            name: "Timer 1",
            mode: "running",
            totalSeconds: 25 * 60,
            remainingSeconds: 15 * 60,
            endAt: Date().addingTimeInterval(15 * 60),
            updatedAt: .now
        )
    }

    fileprivate static var paused: MetraLiveActivityAttributes.ContentState {
        MetraLiveActivityAttributes.ContentState(
            name: "Timer 1",
            mode: "paused",
            totalSeconds: 25 * 60,
            remainingSeconds: 15 * 60,
            endAt: nil,
            updatedAt: .now
        )
    }
}

#Preview("Notification", as: .content, using: MetraLiveActivityAttributes.preview) {
   MetraLiveActivityLiveActivity()
} contentStates: {
    MetraLiveActivityAttributes.ContentState.running
    MetraLiveActivityAttributes.ContentState.paused
}
