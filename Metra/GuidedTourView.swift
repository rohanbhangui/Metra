//
//  GuidedTourView.swift
//  Metra
//
//  A step-by-step gesture tour, opened from the "?" button in the fixed
//  bottom bar. Tap anywhere to advance; the last step dismisses.
//

import SwiftUI

struct GuidedTourView: View {
    let onDismiss: () -> Void
    @State private var step = 0

    private struct TourStep {
        let tag: String
        let title: String
        let body: String
    }

    private static let steps: [TourStep] = [
        TourStep(
            tag: "SET",
            title: "Tap the pill",
            body: "Each tap on the pill adds 5 minutes, up to 99. Overshot? The ↺ button clears back to 0:00 so you can tap again."
        ),
        TourStep(
            tag: "START",
            title: "Slide the pill up",
            body: "Drag the pill toward the top of the field and let go to start — release early and it springs back."
        ),
        TourStep(
            tag: "PAUSE",
            title: "Tap to pause",
            body: "Tap the field while running to pause — it goes flat grey — and tap again to resume. The ↺ button up top resets to the length you set."
        ),
        TourStep(
            tag: "CLEAR",
            title: "↺ walks it back",
            body: "While running, paused or done, ↺ resets to the length you set; while setting, it clears to 0:00. To delete a timer, swipe up from the card's bottom edge, then tap the trash it reveals. The last one stays."
        ),
        TourStep(
            tag: "PAGES",
            title: "Swipe sideways",
            body: "Page between your timers, weather-app style. A running timer keeps counting on its own page. Past the last page, tap + to add another."
        ),
    ]

    private var accent: Color { TimerStore.accents[step % TimerStore.accents.count] }
    private var current: TourStep { Self.steps[step] }
    private var isLast: Bool { step == Self.steps.count - 1 }

    var body: some View {
        ZStack {
            Field.ink.opacity(0.35)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(current.tag)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .tracking(1.4)
                        .foregroundStyle(accent)
                    Spacer()
                    Text("\(step + 1) / \(Self.steps.count)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Field.headerLabel)
                }

                Text(current.title)
                    .font(AppFont.sans(19, .semibold))
                    .foregroundStyle(Field.ink)

                Text(current.body)
                    .font(AppFont.sans(14, .regular))
                    .lineSpacing(3)
                    .foregroundStyle(Field.hintText)

                HStack {
                    HStack(spacing: 6) {
                        ForEach(0..<Self.steps.count, id: \.self) { k in
                            Circle()
                                .fill(k == step ? accent : Field.ink.opacity(0.15))
                                .frame(width: 6, height: 6)
                        }
                    }
                    Spacer()
                    Button(action: advance) {
                        Text(isLast ? "done" : "next")
                            .font(AppFont.sans(13, .semibold))
                            .foregroundStyle(.white)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 18)
                            .background(Field.ink, in: Capsule())
                    }
                }
                .padding(.top, 4)
            }
            .padding(24)
            .background(Field.appBackground, in: RoundedRectangle(cornerRadius: 24))
            .padding(.horizontal, 28)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: advance)
        .transition(.opacity)
    }

    private func advance() {
        if isLast {
            onDismiss()
        } else {
            withAnimation(.easeInOut(duration: 0.2)) { step += 1 }
        }
    }
}

#Preview {
    GuidedTourView(onDismiss: {})
}
