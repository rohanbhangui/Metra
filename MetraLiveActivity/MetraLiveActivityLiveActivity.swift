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
                .widgetURL(metraTimerURL(timerID: context.attributes.timerID))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    islandAction(
                        systemName: context.state.mode == "running" ? "pause.fill" : context.state.mode == "done" ? "arrow.counterclockwise" : "play.fill",
                        intent: ToggleTimerIntent(timerID: context.attributes.timerID)
                    )
                    .frame(width: 56, height: 56, alignment: .center)
                    .padding(.leading, 0)
                    .animation(nil, value: context.state.mode)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    islandTimerLabel(context.state)
                        .frame(width: 104, alignment: .trailing)
                        .padding(.trailing, 8)
                        .animation(nil, value: context.state.mode)
                }
            } compactLeading: {
                EmptyView()
            } compactTrailing: {
                timerText(context.state)
                    .font(WidgetFont.timer(13))
                    .monospacedDigit()
                    .tracking(WidgetFont.timerTracking(for: 13))
                    .minimumScaleFactor(0.75)
                    .multilineTextAlignment(.center)
                    .frame(width: 52, alignment: .center)
                    .offset(y: 1)
            } minimal: {
                timerText(context.state)
                    .font(WidgetFont.timer(11))
                    .monospacedDigit()
                    .tracking(WidgetFont.timerTracking(for: 11))
                    .multilineTextAlignment(.center)
                    .offset(y: 1)
            }
            .keylineTint(Color(hex: 0xFF8360))
            .widgetURL(metraTimerURL(timerID: context.attributes.timerID))
        }
    }

    private func islandAction<I: LiveActivityIntent>(systemName: String, intent: I) -> some View {
        Button(intent: intent) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.black)
                .transition(.identity)
                .contentTransition(.identity)
                .frame(width: 48, height: 48, alignment: .center)
                .background(.white, in: Circle())
        }
        .buttonStyle(.plain)
    }

    private func islandTimerLabel(_ state: MetraLiveActivityAttributes.ContentState) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            timerText(state)
                .font(WidgetFont.timer(28))
                .monospacedDigit()
                .tracking(WidgetFont.timerTracking(for: 28))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.68)
                .multilineTextAlignment(.trailing)
                .transition(.identity)
                .contentTransition(.identity)
                .frame(width: 104, alignment: .trailing)
                .animation(nil, value: state.mode)

            Text(state.name.uppercased())
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .tracking(1)
                .foregroundStyle(.secondary)
                .contentTransition(.identity)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: 104, alignment: .trailing)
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
    @Environment(\.colorScheme) private var systemColorScheme
    let context: ActivityViewContext<MetraLiveActivityAttributes>

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(lockScreenTitle)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .tracking(1.1)
                    .foregroundStyle(secondaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)

                timerText
                    .font(WidgetFont.timer(36))
                    .monospacedDigit()
                    .tracking(WidgetFont.timerTracking(for: 36))
                    .foregroundStyle(primaryText)
                    .minimumScaleFactor(0.65)
            }

            Spacer(minLength: 8)

            Button(intent: ToggleTimerIntent(timerID: context.attributes.timerID)) {
                Image(systemName: context.state.mode == "running" ? "pause.fill" : context.state.mode == "done" ? "arrow.counterclockwise" : "play.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(buttonIcon)
                    .frame(width: 42, height: 42)
                    .background(buttonFill, in: Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: 24)
                .fill(lockScreenFill)
                .overlay {
                    RoundedRectangle(cornerRadius: 24)
                        .strokeBorder(lockScreenStroke, lineWidth: 1)
                }
                .overlay(alignment: .top) {
                    LinearGradient(
                        colors: [lockScreenHighlight, .clear],
                        startPoint: .top,
                        endPoint: .center
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                }
        }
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

    private var lockScreenFill: Color {
        isDarkMode ? .black : Color(hex: 0xF4F2F0)
    }

    private var lockScreenStroke: Color {
        isDarkMode ? Color.white.opacity(0.10) : Color.white.opacity(0.72)
    }

    private var lockScreenHighlight: Color {
        isDarkMode ? Color.white.opacity(0.08) : Color.white.opacity(0.66)
    }

    private var lockScreenTitle: String {
        let name = context.state.name.uppercased()
        switch context.state.mode {
        case "paused": return "\(name) · PAUSED"
        case "done": return "\(name) · COMPLETE"
        default: return name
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
