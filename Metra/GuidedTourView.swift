//
//  GuidedTourView.swift
//  Metra
//
//  A step-by-step gesture tour, opened from the "?" button in the fixed
//  bottom bar. Tap anywhere or swipe left/right to navigate.
//

import SwiftUI

struct GuidedTourView: View {
    let onDismiss: () -> Void
    @State private var step = 0
    @GestureState private var cardDragX: CGFloat = 0

    private struct TourStep {
        let tag: String
        let title: String
        let body: String
    }

    private static let steps: [TourStep] = [
        TourStep(
            tag: "SET",
            title: "Set a length",
            body: "Tap the pill to step by 5 minutes. Hold it to type an exact number."
        ),
        TourStep(
            tag: "START",
            title: "Slide up to start",
            body: "Drag the pill toward the top and let go when it snaps into place."
        ),
        TourStep(
            tag: "PAUSE",
            title: "Tap to pause",
            body: "Tap the field to pause. Tap it again to keep going."
        ),
        TourStep(
            tag: "COMPLETE",
            title: "Slide down to complete",
            body: "Drag the running pill toward the bottom and let go when it snaps into place."
        ),
        TourStep(
            tag: "RESET",
            title: "Reset or clear",
            body: "Use ↺ to reset a timer. When setting, it clears back to 0:00."
        ),
        TourStep(
            tag: "PAGES",
            title: "Add more timers",
            body: "Swipe sideways between timers. The last page adds a new one."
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
                            .foregroundStyle(Field.appBackground)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 18)
                            .background(Field.ink, in: Capsule())
                    }
                }
                .padding(.top, 4)
            }
            .padding(24)
            .background(Field.appBackground, in: RoundedRectangle(cornerRadius: 24))
            .offset(x: cardDragX * 0.18)
            .gesture(cardSwipeGesture)
            .padding(.horizontal, 28)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: advance)
        .transition(.opacity)
    }

    private var cardSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 18)
            .updating($cardDragX) { value, state, _ in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                state = value.translation.width
            }
            .onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                if value.translation.width < -44 {
                    advance()
                } else if value.translation.width > 44 {
                    retreat()
                }
            }
    }

    private func advance() {
        if isLast {
            onDismiss()
        } else {
            withAnimation(.easeInOut(duration: 0.2)) { step += 1 }
        }
    }

    private func retreat() {
        guard step > 0 else { return }
        withAnimation(.easeInOut(duration: 0.2)) { step -= 1 }
    }
}

#Preview {
    GuidedTourView(onDismiss: {})
}
