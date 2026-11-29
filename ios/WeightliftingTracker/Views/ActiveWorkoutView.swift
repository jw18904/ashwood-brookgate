import SwiftUI

/// The workout itself. Everything is saved as you go, so you can leave and resume later.
///
/// The exercise being done now is a large card with a glowing outline where each set is
/// adjusted and logged in place (CurrentExerciseCard); finished exercises fold up with black text and a tick, and upcoming ones
/// shrink and blur slightly. Finishing an exercise springs the next one into focus.
struct ActiveWorkoutView: View {
    @EnvironmentObject private var store: WorkoutLogStore
    @EnvironmentObject private var restTimer: RestTimer
    @EnvironmentObject private var holdTimer: HoldTimer

    let session: WorkoutSession
    let onFinish: () -> Void

    @State private var showingPicker = false
    @State private var confirmingDiscard = false
    @State private var confirmingFinish = false
    /// An exercise the user tapped to do (or edit) out of order.
    @State private var chosenName: String?

    private var loggedCount: Int { session.loggedSets.count }
    private var plannedCount: Int {
        session.plan.reduce(0) { $0 + rowCount(for: $1) }
    }

    /// The exercise in focus: the one tapped, otherwise the first with sets still to do.
    private var currentName: String? {
        if let chosenName, session.plan.contains(where: { $0.exerciseName == chosenName }) {
            return chosenName
        }
        return session.plan.first { !isDone($0) }?.exerciseName
    }

    private static let focusSpring = Animation.spring(response: 0.55, dampingFraction: 0.82)

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 12) {
                    progressCard

                    ForEach(session.plan) { item in
                        Group {
                            if item.exerciseName == currentName {
                                CurrentExerciseCard(session: session, item: item) { chosenName = nil }
                                    .transition(.asymmetric(insertion: .scale(scale: 0.94).combined(with: .opacity),
                                                            removal: .opacity))
                            } else if isDone(item) {
                                doneCard(item)
                                    .transition(.opacity)
                            } else {
                                upcomingCard(item)
                                    .transition(.opacity)
                            }
                        }
                        .id(item.exerciseName)
                    }

                    Button {
                        showingPicker = true
                    } label: {
                        Label("Add exercises", systemImage: "plus.circle")
                            .font(.appFont(.headline))
                            .foregroundStyle(Theme.mainText)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .overlay(Capsule().stroke(.white.opacity(0.7), lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 8)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .animation(Self.focusSpring, value: currentName)
                .animation(Self.focusSpring, value: loggedCount)
            }
            .background(Theme.background)
            .onAppear {
                if let currentName { proxy.scrollTo(currentName, anchor: UnitPoint(x: 0.5, y: 0.28)) }
            }
            .onChange(of: currentName) { _, name in
                guard let name else { return }
                withAnimation(Self.focusSpring) {
                    proxy.scrollTo(name, anchor: UnitPoint(x: 0.5, y: 0.28))
                }
            }
        }
        .onChange(of: loggedCount) {
            // Once the chosen exercise is finished, go back to the natural order.
            if let chosenName, let item = session.plan.first(where: { $0.exerciseName == chosenName }), isDone(item) {
                self.chosenName = nil
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: currentName)
        .navigationTitle(session.name)
        .hidesTabBar()
        .safeAreaInset(edge: .bottom) {
            if holdTimer.current != nil {
                HoldTimerBar()
            } else if restTimer.isRunning {
                RestTimerBar()
            }
        }
        .sensoryFeedback(.success, trigger: restTimer.finishedCount)
        .sensoryFeedback(.success, trigger: holdTimer.finishedCount)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Finish") {
                    if loggedCount < plannedCount {
                        withoutAnimation { confirmingFinish = true }
                    } else {
                        finish()
                    }
                }
                .tint(.white)
            }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Picker(selection: $restTimer.durationSeconds) {
                        ForEach(RestTimer.durationOptions, id: \.self) { seconds in
                            Text(RestTimer.label(for: seconds)).tag(seconds)
                        }
                    } label: {
                        Label("Rest timer", systemImage: "timer")
                    }
                    .pickerStyle(.menu)
                    Button("Discard workout", systemImage: "trash", role: .destructive) {
                        withoutAnimation { confirmingDiscard = true }
                    }
                } label: {
                    Label("More", systemImage: "ellipsis")
                }
                .tint(.white)
            }
        }
        .fullScreenCover(isPresented: $confirmingFinish) {
            ConfirmPopup(
                title: "Finish workout?",
                message: finishMessage,
                confirmTitle: "Finish",
                onConfirm: {
                    withoutAnimation { confirmingFinish = false }
                    finish()
                },
                onResume: { withoutAnimation { confirmingFinish = false } }
            )
            .presentationBackground(.ultraThinMaterial)
        }
        .fullScreenCover(isPresented: $confirmingDiscard) {
            ConfirmPopup(
                title: "Discard workout?",
                message: "This deletes the workout and every set logged in it.",
                confirmTitle: "Discard",
                onConfirm: {
                    withoutAnimation { confirmingDiscard = false }
                    restTimer.skip()
                    holdTimer.cancel()
                    store.delete(session)
                    onFinish()
                },
                onResume: { withoutAnimation { confirmingDiscard = false } }
            )
            .presentationBackground(.ultraThinMaterial)
        }
        .sheet(isPresented: $showingPicker) {
            NavigationStack {
                ExercisePickerView(buttonTitle: "Add") { selected in
                    store.addExercises(selected, to: session)
                    showingPicker = false
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showingPicker = false }
                    }
                }
            }
        }
    }

    // MARK: - Cards

    private var progressCard: some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(loggedCount) of \(plannedCount) sets")
                    .appFont(.headline)
                    .contentTransition(.numericText(value: Double(loggedCount)))
                Spacer()
                Text(session.startedAt, style: .timer)
                    .appFont(.subheadline)
                    .monospacedDigit()
            }
            ProgressView(value: Double(min(loggedCount, plannedCount)), total: Double(max(plannedCount, 1)))
                .tint(.white)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.panel))
    }

    /// A finished exercise, folded up: black text, a tick and what was done. Tap to edit its sets.
    private func doneCard(_ item: PlanItem) -> some View {
        let logs = session.sets(for: item.exerciseName)
        return Button {
            chosenName = item.exerciseName
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .black))
                    .foregroundStyle(Theme.background)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(.black))
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.exerciseName)
                        .font(.custom(AppFont.main, size: 18, relativeTo: .headline))
                        .foregroundStyle(.black)
                    Text(logs.setsSummary)
                        .appFont(.caption)
                }
                Spacer()
                if logs.contains(where: store.isPersonalRecord) {
                    PRBadge()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.panel))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.exerciseName), done. Edit sets")
    }

    /// An exercise still to come: smaller, slightly blurred and faded. Tap to do it now instead.
    private func upcomingCard(_ item: PlanItem) -> some View {
        let done = session.sets(for: item.exerciseName).count
        return Button {
            chosenName = item.exerciseName
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.exerciseName)
                        .font(.custom(AppFont.main, size: 18, relativeTo: .headline))
                        .foregroundStyle(Theme.mainText)
                    Text("\(item.sets) × \(item.setSummary)")
                        .appFont(.caption)
                }
                Spacer()
                Text("\(done)/\(rowCount(for: item))")
                    .appFont(.subheadline)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.panel))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .blur(radius: 0.8)
        .opacity(0.6)
        .scaleEffect(0.96)
        .accessibilityLabel("\(item.exerciseName), up next. Do it now")
    }

    // MARK: - Sets

    /// Planned sets, or more if extra sets were logged.
    private func rowCount(for item: PlanItem) -> Int {
        max(item.sets, session.sets(for: item.exerciseName).map(\.setNumber).max() ?? 0, 1)
    }

    private func isDone(_ item: PlanItem) -> Bool {
        let logged = Set(session.sets(for: item.exerciseName).map(\.setNumber))
        return (1...rowCount(for: item)).allSatisfy(logged.contains)
    }

    /// "You've only logged 2 of 4 exercises." (or sets, once every exercise has been started).
    private var finishMessage: String {
        let started = session.plan.filter { !session.sets(for: $0.exerciseName).isEmpty }.count
        let total = session.plan.count
        if started == 0 { return "You haven't logged any exercises yet." }
        if started < total {
            return "You've only logged \(started) of \(total) \(total == 1 ? "exercise" : "exercises")."
        }
        return "You've only logged \(loggedCount) of \(plannedCount) sets."
    }

    /// Shows or hides a pop-up without the sheet's slide, so it appears in place over a blur.
    private func withoutAnimation(_ change: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }

    private func finish() {
        restTimer.skip()
        store.finish(session)
        onFinish()
    }
}

/// "NOW" with a softly pulsing dot, on the exercise being done.
struct NowBadge: View {
    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Theme.background)
                .frame(width: 8, height: 8)
                .phaseAnimator([false, true]) { dot, bright in
                    dot.scaleEffect(bright ? 1.25 : 0.8).opacity(bright ? 1 : 0.5)
                } animation: { _ in .easeInOut(duration: 0.8) }
            Text("NOW")
                .font(.custom(AppFont.main, size: 13, relativeTo: .caption))
                .tracking(1.5)
                .foregroundStyle(Theme.background)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Capsule().fill(.black))
    }
}

/// A white outline that slowly breathes, glowing brighter and softer.
struct GlowOutline: View {
    let cornerRadius: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .stroke(.white, lineWidth: 2)
            .phaseAnimator([false, true]) { outline, bright in
                outline.shadow(color: .white.opacity(bright ? 0.9 : 0.25), radius: bright ? 12 : 3)
            } animation: { _ in .easeInOut(duration: 1.6) }
            .allowsHitTesting(false)
    }
}

/// A question over a blurred screen ("Finish workout?", "Discard workout?", "Workout in progress"):
/// the red action on the left, the safe choice in solid black on the right.
/// Present it with .fullScreenCover and .presentationBackground(.ultraThinMaterial).
struct ConfirmPopup: View {
    let title: String
    let message: String
    let confirmTitle: String
    var cancelTitle = "Resume"
    let onConfirm: () -> Void
    let onResume: () -> Void

    @State private var shown = false

    var body: some View {
        ZStack {
            Color.black.opacity(shown ? 0.2 : 0)
                .ignoresSafeArea()
                .onTapGesture(perform: onResume)

            VStack(spacing: 10) {
                Text(title)
                    .font(.custom(AppFont.main, size: 28, relativeTo: .title))
                    .foregroundStyle(.black)
                Text(message)
                    .font(.custom(AppFont.small, size: 21, relativeTo: .body))
                    .foregroundStyle(.black.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    Button(action: onConfirm) {
                        Text(confirmTitle)
                            .font(.appFont(.headline))
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(Capsule().fill(Color.red.opacity(0.1)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PopupButtonStyle())

                    Button(action: onResume) {
                        Text(cancelTitle)
                            .font(.appFont(.headline))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(Capsule().fill(.black))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PopupButtonStyle())
                }
                .padding(.top, 12)
            }
            .padding(.horizontal, 22)
            .padding(.top, 28)
            .padding(.bottom, 22)
            .background(RoundedRectangle(cornerRadius: 34, style: .continuous).fill(.white))
            .shadow(color: .black.opacity(0.25), radius: 30, y: 12)
            .padding(.horizontal, 28)
            .scaleEffect(shown ? 1 : 0.85)
            .opacity(shown ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.72)) { shown = true }
        }
        .sensoryFeedback(.warning, trigger: shown)
    }
}

/// Shrinks slightly while pressed.
struct PopupButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Countdown shown at the bottom of the workout while resting.
struct RestTimerBar: View {
    @EnvironmentObject private var restTimer: RestTimer

    var body: some View {
        if let end = restTimer.endDate, end > Date() {
            HStack(spacing: 12) {
                Image(systemName: "timer")
                    .foregroundStyle(.white)
                Text("Rest")
                    .appFont(.headline)
                Text(timerInterval: Date()...end, countsDown: true)
                    .appFont(.title3)
                    .monospacedDigit()
                Spacer()
                Button { restTimer.add(seconds: 15) } label: { TimerBarButtonLabel(title: "+15s") }
                    .buttonStyle(SolidWhiteButtonStyle())
                Button { restTimer.skip() } label: { TimerBarButtonLabel(title: "Skip") }
                    .buttonStyle(SolidWhiteButtonStyle())
            }
            .padding()
            .background(Theme.background)
        }
    }
}

/// Marks a set that beat the previous best for its exercise.
struct PRBadge: View {
    var body: some View {
        Label("PR", systemImage: "trophy.fill")
            .appFont(.caption)
            .foregroundStyle(.orange)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(.orange.opacity(0.15), in: Capsule())
            .accessibilityLabel("Personal record")
    }
}

#Preview {
    let store = WorkoutLogStore()
    let session = store.startWorkout(WorkoutDraft(
        name: "Push",
        items: ExerciseLibrary.all.prefix(2).map(PlanItem.init(exercise:))
    ))
    return NavigationStack {
        ActiveWorkoutView(session: session) {}
            .environmentObject(store)
            .environmentObject(RestTimer())
            .environmentObject(HoldTimer())
    }
}

/// Black text for the small white buttons in the rest timer bar.
struct TimerBarButtonLabel: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.appFont(.headline))
            .foregroundStyle(.black)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
    }
}
