//
//  TimerPageView.swift
//  Metra
//
//  A single timer page: header, the gradient field (which is the whole
//  control) and the hint line. All gestures are unified into one drag
//  recognizer on the field so horizontal paging, the vertical
//  set/start/clear gestures and taps never fight each other.
//
//  The pill rests on the floor while setting: taps step through presets,
//  elastic pulls add minutes on top of what's there (snapping back down
//  on release), capped at 99.
//

import SwiftUI

struct TimerPageView: View {
    @Bindable var store: TimerStore
    let index: Int
    @Binding var currentPage: Int
    @Binding var dragX: CGFloat
    let pageCount: Int
    let screenWidth: CGFloat
    let settle: (Int) -> Void

    // Transient, UI-only gesture state (never persisted).
    @State private var lift: Double = 0
    @State private var deleteReveal: Double = 0
    @State private var deleteArmed = false
    @State private var isDeleting = false
    @State private var pulling = false
    @State private var pullFraction: Double = 0
    @State private var demoOffset: CGFloat = 0
    @State private var doneFill: Double = 0
    @State private var doneOpacity: Double = 0
    @State private var completionFlash = false
    @State private var completionResetInProgress = false
    @State private var swallowedCompletionResetGesture = false

    // Drag-down-to-complete (mirror of slide-to-start).
    @State private var pushFraction: Double = 0
    @State private var pushing = false
    @State private var pushStartFraction: Double = 0

    // Per-touch bookkeeping.
    @State private var gestureStart: CGPoint? = nil
    @State private var gestureStartTime: Date = .now
    @State private var axis: DragAxis? = nil
    @State private var target: GestureTarget = .field

    // Inline rename.
    @State private var isEditingName = false
    @State private var editingText = ""
    @FocusState private var nameFocused: Bool

    // Direct time entry (hold the pill).
    @State private var isEditingTime = false
    @State private var timeEntryExpanded = false
    @State private var timeEntryText = ""
    @State private var holdTriggered = false
    @State private var holdTask: Task<Void, Never>? = nil
    @FocusState private var timeEntryFocused: Bool

    @AppStorage("metra.breakDuration") private var breakDuration: Int = 5

    /// Deleting a page can leave this view alive for a beat with a stale
    /// index while SwiftUI tears it down — fall back to a placeholder
    /// instead of crashing on an out-of-range subscript.
    private var timer: PomodoroTimer {
        store.timers.indices.contains(index) ? store.timers[index] : PomodoroTimer(name: "")
    }
    private var accent: Color { store.accent(index) }

    var body: some View {
        VStack(spacing: 0) {
            header
            field
            hint
        }
        .padding(.top, 10)
        .onAppear {
            syncCompletionState()
            maybeRunDemo()
        }
        .onChange(of: timer.mode) { _, mode in
            handleModeChange(mode)
        }
        .onChange(of: currentPage) { _, page in
            // Paging away abandons a half-done delete or push.
            if page != index, deleteArmed || deleteReveal > 0 { disarmDelete() }
            if page != index, pushing {
                pushing = false
                pushFraction = 0
                store.start(index)
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 8) {
            if isEditingName {
                TextField("", text: uppercaseEditingText)
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($nameFocused)
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .tracking(1.5)
                    .foregroundStyle(Field.headerLabel)
                    .onSubmit(commitName)
                    .background(alignment: .bottom) { nameUnderline.offset(y: 3) }
                    .frame(maxWidth: 200, alignment: .leading)

                Button(action: commitName) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Field.resetIcon)
                        .frame(width: 24, height: 24)
                        .background(Field.ink.opacity(0.07), in: Circle())
                }
            } else {
                // Dashed underline marks the name as editable, like the mock.
                Text(timer.name.uppercased())
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .tracking(1.5)
                    .foregroundStyle(Field.headerLabel)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .overlay(alignment: .bottom) { nameUnderline.offset(y: 3) }
                    .onTapGesture {
                        editingText = timer.name
                        isEditingName = true
                        nameFocused = true
                    }

                if !statusSuffix.isEmpty {
                    Text(statusSuffix)
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .tracking(1.5)
                        .foregroundStyle(Field.headerLabel)
                }
            }

            Spacer(minLength: 8)

            Button {
                if timer.mode == .set {
                    store.clear(index) // while setting: zero out the tapped-up time
                } else {
                    store.reset(index) // otherwise: back to the set length
                }
                Haptics.impact(.light)
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 15, weight: .regular))
                    .foregroundStyle(Field.resetIcon)
                    .frame(width: 32, height: 32)
                    .background(Field.ink.opacity(0.07), in: Circle())
            }
            .opacity(showsReset ? 1 : 0)
            .allowsHitTesting(showsReset)
            .animation(.easeInOut(duration: 0.25), value: showsReset)
        }
        .padding(.horizontal, 16)
        .frame(height: 32)
    }

    /// The ↺ button shows whenever there's anything to walk back.
    private var showsReset: Bool {
        timer.mode != .set || timer.totalSeconds > 0
    }

    private var statusSuffix: String {
        switch timer.mode {
        case .paused: return "· PAUSED"
        case .done: return "· COMPLETE"
        default: return ""
        }
    }

    /// 1pt dashed rule, matching the mock's `border-bottom: 1px dashed`.
    private var nameUnderline: some View {
        DashedLine()
            .stroke(Field.headerLabel.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            .frame(height: 1)
    }

    // MARK: - Field

    private var field: some View {
        GeometryReader { geo in
            let height = geo.size.height
            let fieldWidth = geo.size.width
            let fieldFrame = geo.frame(in: .global)
            let baseFraction = timerFraction(timer, pullFraction: pulling ? pullFraction : 0)
            let fraction = pushing ? pushStartFraction * (1 - pushFraction) : baseFraction
            let top = pillTopOffset(fraction: fraction, height: height)

            ZStack {
                // Delete affordance hiding under the card, revealed by the
                // bottom-edge swipe. Step two: it must be tapped to confirm.
                VStack {
                    Spacer()
                    Button(action: commitDelete) {
                        ZStack {
                            Circle()
                                .fill(Color.red.opacity(0.12))
                                .frame(width: 56, height: 56)
                            Image(systemName: "trash")
                                .font(.system(size: 20, weight: .medium))
                                .foregroundStyle(.red)
                        }
                    }
                    .padding(.bottom, 30)
                }
                .opacity(deleteReveal)
                .scaleEffect(0.6 + 0.4 * deleteReveal)
                .allowsHitTesting(deleteArmed)

                // The card itself: lifts off the trash as you swipe up from
                // its bottom edge.
                ZStack(alignment: .top) {
                    fieldGradient

                    // Rising green flood on completion.
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        Field.done.frame(height: height * doneFill)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .opacity(doneOpacity)
                    .allowsHitTesting(false)

                    Color(hex: 0xD8FFE0)
                        .opacity(completionFlash ? 0.45 : 0)
                        .blendMode(.plusLighter)
                        .allowsHitTesting(false)

                    if showsBreakButton {
                        VStack {
                            breakButton
                                .padding(.top, 18)
                            Spacer(minLength: 0)
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    pill
                        .offset(y: top + demoOffset)
                        .allowsHitTesting(isEditingTime) // interactive only as a text field
                }
                .clipShape(RoundedRectangle(cornerRadius: Field.cornerRadius))
                .contentShape(RoundedRectangle(cornerRadius: Field.cornerRadius))
                .offset(y: isDeleting ? -(height + 160) : -deleteReveal * 130)
                .opacity(isDeleting ? 0.85 : 1)
                .allowsHitTesting(!isDeleting)
                .gesture(fieldGesture(fieldWidth: fieldWidth, height: height, fieldFrame: fieldFrame))
                .animation(pillAnimation, value: fraction)
                .animation(pillAnimation, value: demoOffset)
                .animation(.easeInOut(duration: 0.55), value: timer.mode)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var fieldGradient: some View {
        Group {
            if timer.mode == .set && lift > 0 {
                Field.lifting(accent: accent, lift: lift)
            } else {
                switch timer.mode {
                case .set: Field.idle
                case .running:
                    Field.running(accent: timer.isBreak ? Field.breakAccent : accent, progress: timer.progress)
                case .paused:
                    timer.isBreak ? Field.running(accent: Field.breakAccent, progress: timer.progress) : Field.paused
                case .done: Field.idle
                }
            }
        }
    }

    private var showsBreakButton: Bool {
        timer.mode == .done && !timer.isBreak
    }

    private var breakButton: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.28)) {
                doneOpacity = 0
            }
            store.startBreak(index, minutes: breakDuration)
            Haptics.impact(.medium)
        } label: {
            Text("+\(breakDuration) MIN BREAK")
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .tracking(1.1)
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(.black.opacity(0.18), in: Capsule())
                .overlay(
                    Capsule().strokeBorder(.white.opacity(0.2), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Start \(breakDuration) minute break")
    }

    private var pill: some View {
        ZStack {
            Text(pillText)
                .foregroundStyle(pillTextColor)
                .opacity(timeEntryExpanded ? 0 : 1)
                .scaleEffect(timeEntryExpanded ? 0.96 : 1)

            if isEditingTime {
                timeEntryContent
                    .opacity(timeEntryExpanded ? 1 : 0)
                    .scaleEffect(timeEntryExpanded ? 1 : 0.96)
            }
        }
        .font(AppFont.pillTimer)
        .monospacedDigit()
        .tracking(AppFont.pillTimerTracking)
        .padding(.horizontal, 26)
        .frame(width: timeEntryExpanded ? 238 : 190, height: 92)
        .clipped()
        .animation(.spring(response: 0.3, dampingFraction: 0.86), value: timeEntryExpanded)
        .background(.black, in: RoundedRectangle(cornerRadius: Field.pillCornerRadius))
        .shadow(color: .black.opacity(0.35), radius: 15, x: 0, y: 10)
        .frame(maxWidth: .infinity)
    }

    /// Hold-to-type: the pill becomes a minute field with quick-add
    /// buttons riding above the keyboard.
    private var timeEntryContent: some View {
        HStack(spacing: 10) {
            HStack(spacing: 0) {
                // Opens empty; the current value sits underneath as placeholder,
                // so typing replaces it — no backspacing needed.
                TextField(timer.totalSeconds > 0 ? "\(timer.totalSeconds / 60)" : "0", text: $timeEntryText)
                    .minuteKeypad()
                    .focused($timeEntryFocused)
                    .foregroundStyle(.white)
                    .fixedSize()
                    .onChange(of: timeEntryText) { _, text in
                        let digits = String(text.filter(\.isNumber).prefix(2))
                        if digits != text { timeEntryText = digits }
                    }
                Text(":00")
                    .foregroundStyle(.white.opacity(0.4))
            }

            Button(action: commitTimeEntry) {
                Image(systemName: "checkmark")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.plain)
            .opacity(isEditingTime ? 1 : 0)
            .scaleEffect(isEditingTime ? 1 : 0.82)
            .animation(.easeInOut(duration: 0.18), value: isEditingTime)
            .accessibilityLabel("Set timer length")
        }
    }

    private var pillText: String {
        return timer.timeText
    }

    private var pillTextColor: Color {
        if timer.isEmpty { return .white.opacity(0.55) }
        if timer.mode == .paused { return .white.opacity(0.6) }
        return .white
    }

    private var pillAnimation: Animation {
        if pushing {
            return pushFraction >= 1
                ? .spring(response: 0.35, dampingFraction: 0.7)
                : .interactiveSpring(response: 0.15, dampingFraction: 0.9)
        }
        if timer.mode == .running {
            return .linear(duration: 0.2)
        }
        if pulling {
            // Tracking is tight; the magnetic snap to the top gets a real spring.
            return pullFraction >= 1
                ? .spring(response: 0.35, dampingFraction: 0.7)
                : .interactiveSpring(response: 0.15, dampingFraction: 0.9)
        }
        return .spring(response: 0.5, dampingFraction: 0.72)
    }

    // MARK: - Hint

    private var hint: some View {
        HStack(spacing: 5) {
            if isEditingTime {
                Text("hit")
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .semibold))
                Text("to set")
            } else {
                Text(hintText)
                    .multilineTextAlignment(.center)
            }
        }
        .font(AppFont.sans(13, .medium))
        .tracking(0.25)
        .foregroundStyle(Field.hintText)
        .frame(maxWidth: .infinity)
        .frame(height: 38)
        .padding(.horizontal, 24)
    }

    private var hintText: String {
        // Transient gesture feedback always shows.
        if pushing {
            return pushFraction >= 1 ? "release to complete" : "drag to the bottom to complete"
        }
        if pulling {
            if timer.totalSeconds == 0 { return "tap the pill first to add time" }
            return pullFraction > 0.45 ? "release to start" : "slide to the top to start"
        }
        // Delete reveal and time entry are self-explanatory — no guide text.
        if deleteArmed || deleteReveal > 0 || isEditingTime { return "" }
        // Teaching copy only during the onboarding window.
        guard store.showsTeachingHints else { return "" }
        switch timer.mode {
        case .set:
            return timer.totalSeconds > 0
                ? "slide the pill up to start · tap it for +5"
                : "tap the pill for +5 · hold it to type a length"
        case .running:
            return "tap to pause"
        case .paused:
            return "tap to resume"
        case .done:
            return timer.isBreak ? "↺ resets to the original timer" : "take a short break · ↺ to reset"
        }
    }

    // MARK: - Unified gesture

    private func fieldGesture(fieldWidth: CGFloat, height: CGFloat, fieldFrame: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                // While armed for deletion or typing a time, the card only
                // listens for the dismissing touch — no other gestures.
                if deleteArmed || isEditingTime { return }
                if gestureStart == nil {
                    let localStart = CGPoint(
                        x: value.startLocation.x - fieldFrame.minX,
                        y: value.startLocation.y - fieldFrame.minY
                    )
                    gestureStart = localStart
                    gestureStartTime = .now
                    axis = nil
                    if hitTestPill(localStart, fieldWidth: fieldWidth, height: height) {
                        target = .pill
                    } else if localStart.y > height * 0.5, timer.mode != .running, store.timers.count > 1 {
                        target = .deleteZone
                    } else {
                        target = .field
                    }
                    if target == .pill, timer.mode == .done {
                        resetCompletedTimerFromPill()
                        swallowedCompletionResetGesture = true
                    }
                    if target == .pill, timer.mode == .set {
                        holdTask?.cancel()
                        holdTask = Task {
                            try? await Task.sleep(nanoseconds: 500_000_000)
                            if Task.isCancelled { return }
                            await MainActor.run { beginTimeEntry() }
                        }
                    }
                }
                let dx = value.translation.width
                let dy = value.translation.height
                if axis == nil {
                    let adx = abs(dx), ady = abs(dy)
                    let travel = hypot(dx, dy)
                    if travel > 10 {
                        // Horizontal must clearly dominate to win — doubly so on
                        // the pill, where the intent is almost always the vertical
                        // slide-to-start. Ambiguous diagonals stay unlocked and
                        // keep sampling instead of guessing.
                        let bias: CGFloat = target == .pill ? 2.0 : 1.25
                        if adx > ady * bias {
                            axis = .horizontal
                        } else if ady > adx || travel > 26 {
                            axis = .vertical
                        }
                        if axis != nil { holdTask?.cancel() } // it's a drag, not a hold
                    }
                }
                guard let axis else { return }

                if axis == .horizontal {
                    updateDragX(rubberBand(dx))
                    return
                }

                // Vertical
                if target == .deleteZone, dy < 0 {
                    // Card lifts off the trash button, 1:1 with the finger.
                    deleteReveal = min(1, Double(-dy) / 130)
                } else if target == .pill, timer.mode == .set, dy < 0 {
                    applyPillDrag(dy: dy, height: height)
                } else if target == .pill, (timer.mode == .running || pushing), dy > 0 {
                    applyRunningPillPush(dy: dy, height: height)
                } else {
                    if pulling { pulling = false; pullFraction = 0 }
                    applyVerticalPreview(dy: dy)
                }
            }
            .onEnded { value in
                holdTask?.cancel()
                // The hold already opened time entry — swallow this touch.
                if holdTriggered {
                    holdTriggered = false
                    gestureStart = nil
                    axis = nil
                    return
                }
                // A tap anywhere while typing commits the entry.
                if isEditingTime {
                    commitTimeEntry()
                    gestureStart = nil
                    axis = nil
                    return
                }
                // Any touch on the armed card dismisses the delete state.
                if deleteArmed {
                    disarmDelete()
                    gestureStart = nil
                    axis = nil
                    return
                }
                let endedAxis = axis
                let endedTarget = target
                let started = gestureStartTime
                let resetStartedFromDone = swallowedCompletionResetGesture
                swallowedCompletionResetGesture = false
                gestureStart = nil
                axis = nil

                let dx = value.translation.width
                let dy = value.translation.height
                let isTap = hypot(dx, dy) < 10 && Date.now.timeIntervalSince(started) < 0.4

                if isTap {
                    if resetStartedFromDone { return }
                    handleTap(target: endedTarget)
                    return
                }

                if endedAxis == .horizontal {
                    endHorizontal(dx: dx)
                    return
                }

                // Vertical release
                if endedTarget == .deleteZone {
                    if deleteReveal > 0.55 {
                        // Step one complete: hold the card up, arm the trash.
                        deleteArmed = true
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { deleteReveal = 1 }
                        Haptics.impact(.light)
                    } else {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { deleteReveal = 0 }
                    }
                    return
                }

                if endedTarget == .pill, pushing {
                    let committed = pushFraction
                    pushing = false
                    pushFraction = 0
                    if committed >= 1 {
                        commitComplete()
                    } else {
                        store.start(index)
                    }
                    return
                }

                if endedTarget == .pill, pulling {
                    let committed = pullFraction
                    let shouldStart = timer.totalSeconds > 0 && committed > 0.45
                    // Past the threshold the pill launches; below it, it springs back.
                    if shouldStart {
                        pullFraction = 1
                        lift = 1
                        doneOpacity = 0
                        commitStart()
                    }
                    pulling = false
                    pullFraction = 0
                    withAnimation { lift = 0 }
                    return
                }

                let committedLift = lift
                withAnimation { lift = 0 }

                if dy < 0, committedLift > 0.4 {
                    commitStart()
                }
            }
    }

    /// Slide-to-start: the pill rides the finger toward the top of the field.
    /// Past halfway it snaps magnetically to the top; drag back down to
    /// abandon. An empty pill just shrugs.
    private func applyPillDrag(dy: CGFloat, height: CGFloat) {
        pulling = true
        let travel = max(0, -dy)
        let raw = Double(travel / max(1, height - Field.pillClearance))
        if timer.totalSeconds > 0 {
            let wasSnapped = pullFraction >= 1
            if raw > 0.5 || (wasSnapped && raw > 0.4) {
                if !wasSnapped {
                    pullFraction = 1
                    lift = 1
                    Haptics.impact(.medium)
                }
            } else {
                if wasSnapped {
                    Haptics.impact(.light)
                }
                pullFraction = min(1, raw)
                lift = pullFraction // the field tints as the pill climbs
            }
        } else {
            // Nothing to start yet — heavy resistance, clearly not going anywhere.
            pullFraction = min(0.06, raw * 0.12)
        }
    }

    /// Drag the running pill downward to complete — mirror of applyPillDrag.
    /// Pauses immediately on first call; snaps magnetically at 50% of the
    /// remaining distance to the floor; springs back if released un-snapped.
    private func applyRunningPillPush(dy: CGFloat, height: CGFloat) {
        if !pushing {
            pushStartFraction = timerFraction(timer, pullFraction: 0)
            pushing = true
            if timer.mode == .running { store.pause(index) }
        }
        let travel = max(0, dy)
        let pillY = pillTopOffset(fraction: pushStartFraction, height: height)
        let floorY = pillTopOffset(fraction: 0, height: height)
        let remainingDistance = max(1, floorY - pillY)
        let raw = Double(travel / remainingDistance)

        let wasSnapped = pushFraction >= 1
        if raw > 0.5 || (wasSnapped && raw > 0.4) {
            if !wasSnapped {
                pushFraction = 1
                Haptics.impact(.medium)
            }
        } else {
            pushFraction = min(1, raw)
        }
    }

    private func commitComplete() {
        store.complete(index)
        Haptics.success()
    }

    /// Vertical drag preview for the field. Swiping down does nothing;
    /// starting is the pill's job — the field only lifts to resume/re-run.
    private func applyVerticalPreview(dy: CGFloat) {
        let mode = timer.mode
        if dy < 0, mode == .paused {
            lift = min(1, -dy / 160)
        }
    }

    private func hitTestPill(_ point: CGPoint, fieldWidth: CGFloat, height: CGFloat) -> Bool {
        let top: CGFloat
        switch timer.mode {
        case .set, .done:
            top = pillTopOffset(fraction: 0, height: height)
        case .running:
            top = pillTopOffset(fraction: timerFraction(timer, pullFraction: 0), height: height)
        default:
            return false
        }
        let inX = abs(point.x - fieldWidth / 2) < 100
        let inY = point.y > top - 14 && point.y < top + 90
        return inX && inY
    }

    private func handleTap(target: GestureTarget) {
        if target == .pill, timer.mode == .set {
            store.bumpDuration(index)
            Haptics.impact(.light)
            return
        }
        switch timer.mode {
        case .running: store.pause(index)
        case .paused: store.start(index)
        default: break
        }
    }

    private func commitStart() {
        switch timer.mode {
        case .set where timer.totalSeconds > 0:
            store.start(index)
            Haptics.impact(.medium)
        case .paused:
            store.start(index)
            Haptics.impact(.medium)
        default:
            break
        }
    }

    /// Step two: the armed trash button was tapped — remove this page.
    /// (The store also cancels the timer's pending notification.)
    private func commitDelete() {
        guard store.timers.count > 1 else {
            disarmDelete()
            return
        }
        let removed = index
        deleteArmed = false
        Haptics.impact(.rigid)
        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
            isDeleting = true
        }
        Task {
            try? await Task.sleep(nanoseconds: 220_000_000)
            await MainActor.run {
                store.deleteTimer(removed)
                settle(min(removed, store.timers.count - 1))
                deleteReveal = 0
                isDeleting = false
            }
        }
    }

    private func disarmDelete() {
        deleteArmed = false
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { deleteReveal = 0 }
    }

    // MARK: - Direct time entry

    /// Fired by the hold timer while the finger is still down on the pill.
    private func beginTimeEntry() {
        guard gestureStart != nil, axis == nil, target == .pill,
              timer.mode == .set, !isEditingTime else { return }
        holdTriggered = true
        timeEntryText = "" // empty start: typing replaces, caret can't strand
        isEditingTime = true
        timeEntryExpanded = false
        withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) {
            timeEntryExpanded = true
        }
        Task {
            try? await Task.sleep(nanoseconds: 120_000_000)
            await MainActor.run { timeEntryFocused = true }
        }
        Haptics.impact(.medium)
    }

    private func bumpEntry(by minutes: Int) {
        // An untouched field means "the current value" (the placeholder).
        let base = Int(timeEntryText) ?? (timer.totalSeconds / 60)
        timeEntryText = "\(min(99, base + minutes))"
        Haptics.impact(.light)
    }

    private func commitTimeEntry() {
        let minutes = Int(timeEntryText) ?? (timer.totalSeconds / 60)
        timeEntryFocused = false
        withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) {
            timeEntryExpanded = false
        }
        store.setDuration(index, minutes: minutes)
        Task {
            try? await Task.sleep(nanoseconds: 220_000_000)
            await MainActor.run {
                if !timeEntryExpanded {
                    isEditingTime = false
                }
            }
        }
    }

    // MARK: - Horizontal paging

    private func updateDragX(_ value: CGFloat) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            dragX = value
        }
    }

    private func rubberBand(_ dx: CGFloat) -> CGFloat {
        let atStart = currentPage == 0 && dx > 0
        let atEnd = currentPage == pageCount - 1 && dx < 0
        return (atStart || atEnd) ? dx * 0.35 : dx
    }

    private func endHorizontal(dx: CGFloat) {
        let threshold = screenWidth * 0.18
        var page = currentPage
        if dx < -threshold { page = min(pageCount - 1, currentPage + 1) }
        else if dx > threshold { page = max(0, currentPage - 1) }
        settle(page)
    }

    // MARK: - Completion animation

    private func syncCompletionState() {
        let isDone = timer.mode == .done
        doneFill = isDone ? 1 : 0
        doneOpacity = isDone ? 1 : 0
        completionFlash = false
    }

    private func handleModeChange(_ mode: TimerMode) {
        if mode == .done {
            runCompletionAnimation()
        } else {
            if completionResetInProgress { return }
            completionFlash = false
            doneFill = 0
            doneOpacity = 0
        }
    }

    private func runCompletionAnimation() {
        completionResetInProgress = false
        doneFill = 0
        doneOpacity = 1
        completionFlash = false
        withAnimation(.easeInOut(duration: 0.72)) {
            doneFill = 1
        }
    }

    private func resetCompletedTimerFromPill() {
        completionResetInProgress = true
        doneFill = 1
        doneOpacity = 1
        completionFlash = false
        store.reset(index)
        withAnimation(.easeInOut(duration: 0.72)) { doneOpacity = 0 }
        Task {
            try? await Task.sleep(nanoseconds: 760_000_000)
            await MainActor.run {
                completionResetInProgress = false
                completionFlash = false
                doneFill = 0
                doneOpacity = 0
            }
        }
    }

    // MARK: - First-launch demo

    private func maybeRunDemo() {
        guard index == 0, !store.hasSeenDemo else { return }
        store.markDemoSeen()
        Task {
            try? await Task.sleep(nanoseconds: 700_000_000)
            await MainActor.run {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { demoOffset = -44 }
            }
            try? await Task.sleep(nanoseconds: 850_000_000)
            await MainActor.run {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { demoOffset = 0 }
            }
        }
    }

    private var uppercaseEditingText: Binding<String> {
        Binding(
            get: { editingText.uppercased() },
            set: { editingText = $0.uppercased() }
        )
    }

    private func commitName() {
        store.rename(index, to: editingText)
        isEditingName = false
        nameFocused = false
    }
}

extension View {
    /// Number-pad keyboard where the platform has one; no-op elsewhere.
    func minuteKeypad() -> some View {
        #if os(iOS)
        return self.keyboardType(.numberPad)
        #else
        return self
        #endif
    }
}

/// A single horizontal line, strokeable with a dash pattern.
struct DashedLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.width, y: rect.midY))
        return path
    }
}

// MARK: - Add-timer page

struct AddTimerPage: View {
    @Binding var currentPage: Int
    @Binding var dragX: CGFloat
    let pageCount: Int
    let screenWidth: CGFloat
    let settle: (Int) -> Void
    let onAdd: () -> Void

    let store: TimerStore

    @State private var axis: DragAxis? = nil

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 32).padding(.top, 10)

            ZStack {
                Field.addPage
                VStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .strokeBorder(
                                Field.ink.opacity(0.28),
                                style: StrokeStyle(lineWidth: 1.5, dash: [6])
                            )
                        Image(systemName: "plus")
                            .font(.system(size: 30, weight: .light))
                            .foregroundStyle(Field.ink.opacity(0.45))
                    }
                    .frame(width: 64, height: 64)

                    Text("ADD A TIMER")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .tracking(1.2)
                        .foregroundStyle(Field.ink.opacity(0.4))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Field.cornerRadius))
            .contentShape(RoundedRectangle(cornerRadius: Field.cornerRadius))
            .gesture(gesture)
            .padding(.horizontal, 16)
            .padding(.top, 8)

            Color.clear.frame(height: 38).padding(.horizontal, 24)
        }
    }

    private func updateDragX(_ value: CGFloat) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            dragX = value
        }
    }

    private var gesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                if axis == nil, hypot(value.translation.width, value.translation.height) > 10 {
                    // Same biased lock as the timer pages: horizontal needs
                    // clear dominance.
                    let adx = abs(value.translation.width), ady = abs(value.translation.height)
                    if adx > ady * 1.25 {
                        axis = .horizontal
                    } else if ady > adx || hypot(adx, ady) > 26 {
                        axis = .vertical
                    }
                }
                if axis == .horizontal {
                    // Can only page backward from the add page.
                    let x = value.translation.width > 0 ? value.translation.width : value.translation.width * 0.35
                    updateDragX(x)
                }
            }
            .onEnded { value in
                let endedAxis = axis
                axis = nil
                let dx = value.translation.width
                let dy = value.translation.height
                if hypot(dx, dy) < 10 {
                    onAdd()
                    return
                }
                if endedAxis == .horizontal, dx > screenWidth * 0.18 {
                    settle(max(0, currentPage - 1))
                } else {
                    settle(currentPage)
                }
            }
    }
}

// MARK: - Page dots

struct PageDots: View {
    let currentPage: Int
    let dragX: CGFloat
    let pageCount: Int
    let screenWidth: CGFloat

    private let dotSize: CGFloat = 7
    private let spacing: CGFloat = 9

    var body: some View {
        ZStack(alignment: .leading) {
            HStack(spacing: spacing) {
                ForEach(0..<pageCount, id: \.self) { k in
                    if k == pageCount - 1 {
                        Image(systemName: "plus")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(Field.ink.opacity(0.16))
                            .frame(width: dotSize, height: dotSize)
                    } else {
                        Circle()
                            .fill(Field.ink.opacity(0.18))
                            .frame(width: dotSize, height: dotSize)
                    }
                }
            }

            Circle()
                .fill(Field.ink)
                .frame(width: dotSize, height: dotSize)
                .offset(x: activeOffset)
        }
        .frame(width: totalWidth, height: dotSize, alignment: .leading)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: currentPage)
    }

    private var activeOffset: CGFloat {
        guard screenWidth > 0 else { return 0 }
        let rawPage = CGFloat(currentPage) - dragX / screenWidth
        let clampedPage = min(max(0, rawPage), CGFloat(max(0, pageCount - 1)))
        return clampedPage * (dotSize + spacing)
    }

    private var totalWidth: CGFloat {
        CGFloat(pageCount) * dotSize + CGFloat(max(0, pageCount - 1)) * spacing
    }
}
