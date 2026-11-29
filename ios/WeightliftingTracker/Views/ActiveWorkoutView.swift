import SwiftUI

/// The workout itself. Everything is saved as you go, so you can leave and resume later.
///
/// The exercise being done now is a large card with a glowing outline and the next set
/// ready to log; finished exercises fold up with black text and a tick, and upcoming ones
/// shrink and blur slightly. Finishing an exercise springs the next one into focus.
struct ActiveWorkoutView: View {
    @EnvironmentObject private var store: WorkoutLogStore
    @EnvironmentObject private var restTimer: RestTimer
    @EnvironmentObject private var holdTimer: HoldTimer

    let session: WorkoutSession
    let onFinish: () -> Void

    @State private var editing: SetDraft?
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
                                currentCard(item)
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
        .sheet(item: $editing) { draft in
            LogSetSheet(
                draft: draft,
                onSave: { reps, weightKg in
                    if let existing = draft.existing {
                        store.update(existing, reps: reps, weightKg: weightKg)
                    } else {
                        store.logSet(in: session, exerciseName: draft.exerciseName,
                                     setNumber: draft.setNumber, reps: reps, weightKg: weightKg)
                        restTimer.start()
                    }
                },
                onDelete: draft.existing.map { log in { store.delete(log) } }
            )
            .presentationDetents([.height(draft.existing == nil ? 290 : 330)])
            .presentationBackground(Theme.background)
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

    /// The exercise being done now: big, outlined with a soft pulsing glow, every set listed.
    private func currentCard(_ item: PlanItem) -> some View {
        let next = nextSetNumber(for: item)
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                NowBadge()
                Spacer()
                NavigationLink(value: HomeRoute.progress(item.exerciseName)) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(.white.opacity(0.2)))
                }
                .accessibilityLabel("\(item.exerciseName) progress")
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(item.exerciseName)
                    .font(.custom(AppFont.main, size: 28, relativeTo: .title))
                    .foregroundStyle(Theme.mainText)
                    .fixedSize(horizontal: false, vertical: true)
                if let exercise = ExerciseLibrary.exercise(named: item.exerciseName) {
                    Text("\(exercise.primaryMuscle.title) · \(exercise.equipmentSummary)")
                        .appFont(.subheadline)
                }
            }

            VStack(spacing: 8) {
                ForEach(1...rowCount(for: item), id: \.self) { setNumber in
                    setRow(item: item, setNumber: setNumber, isNext: setNumber == next)
                }
            }

            HStack(alignment: .center) {
                Button {
                    store.addSet(to: session, exerciseName: item.exerciseName)
                } label: {
                    Label("Add set", systemImage: "plus")
                        .font(.appFont(.subheadline))
                        .foregroundStyle(Theme.smallText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(.white.opacity(0.25)))
                }
                .buttonStyle(.plain)
                Spacer()
                if let lastTime = store.lastTimeText(for: item.exerciseName, excluding: session) {
                    Text(lastTime)
                        .appFont(.caption)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(.white.opacity(0.14)))
        .overlay(GlowOutline(cornerRadius: 28))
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

    private func nextSetNumber(for item: PlanItem) -> Int? {
        let logged = Set(session.sets(for: item.exerciseName).map(\.setNumber))
        return (1...rowCount(for: item)).first { !logged.contains($0) }
    }

    @ViewBuilder
    private func setRow(item: PlanItem, setNumber: Int, isNext: Bool) -> some View {
        let logged = session.sets(for: item.exerciseName)
        if let log = logged.first(where: { $0.setNumber == setNumber }) {
            Button {
                editing = SetDraft(exerciseName: item.exerciseName, setNumber: setNumber,
                                   reps: log.reps, weightKg: log.weightKg, existing: log)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .black))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(.black))
                    Text("Set \(setNumber)")
                        .font(.custom(AppFont.main, size: 17, relativeTo: .body))
                        .foregroundStyle(.black)
                    Text(log.setSummary)
                        .appFont(.subheadline)
                    Spacer()
                    if store.isPersonalRecord(log) {
                        PRBadge()
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .transition(.scale(scale: 0.9).combined(with: .opacity))
            .accessibilityHint("Edit this set")
        } else {
            // Prefill from the previous set done in this workout, otherwise from the plan.
            let previous = logged.last(where: { $0.setNumber < setNumber })
            let reps = previous?.reps ?? item.reps
            let weightKg = previous?.weightKg ?? item.weightKg
            HStack(spacing: 12) {
                Text("\(setNumber)")
                    .font(.custom(AppFont.main, size: 13, relativeTo: .caption))
                    .foregroundStyle(isNext ? .black : .white)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(isNext ? .white : .white.opacity(0.2)))
                VStack(alignment: .leading, spacing: 0) {
                    Text(isNext ? "Up now" : "Set \(setNumber)")
                        .font(.custom(AppFont.main, size: isNext ? 19 : 17, relativeTo: .body))
                        .foregroundStyle(Theme.mainText)
                    Text(SetFormat.summary(reps: reps, weightKg: weightKg, timed: item.isTimed))
                        .appFont(.subheadline)
                }
                Spacer()
                if item.isTimed {
                    if let hold = holdTimer.current, hold.exerciseName == item.exerciseName,
                       hold.setNumber == setNumber {
                        Label("Holding", systemImage: "timer")
                            .font(.appFont(.headline))
                            .foregroundStyle(Theme.mainText)
                            .symbolEffect(.pulse)
                    } else {
                        setButton("Start", prominent: isNext) {
                            startHold(item: item, setNumber: setNumber, seconds: reps, weightKg: weightKg)
                        }
                        .disabled(holdTimer.current != nil)
                        .accessibilityHint("Starts a countdown; a bell rings when time's up")
                    }
                } else {
                    setButton("Log", prominent: isNext) {
                        editing = SetDraft(exerciseName: item.exerciseName, setNumber: setNumber,
                                           reps: reps, weightKg: weightKg, existing: nil)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, isNext ? 12 : 8)
            .background {
                if isNext {
                    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.22))
                }
            }
            .opacity(isNext ? 1 : 0.6)
        }
    }

    /// Solid white "Log"/"Start" for the next set; a quieter outline for sets further on.
    private func setButton(_ title: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.appFont(.headline))
                .foregroundStyle(prominent ? .black : .white)
                .padding(.horizontal, prominent ? 22 : 16)
                .padding(.vertical, prominent ? 10 : 7)
                .background {
                    if prominent {
                        Capsule().fill(.white)
                    } else {
                        Capsule().stroke(.white, lineWidth: 1.5)
                    }
                }
        }
        .buttonStyle(.plain)
    }

    /// Runs the countdown for a timed set, then logs it and starts the rest timer.
    private func startHold(item: PlanItem, setNumber: Int, seconds: Int, weightKg: Double?) {
        restTimer.skip()
        holdTimer.start(exerciseName: item.exerciseName, setNumber: setNumber, seconds: seconds) { held in
            store.logSet(in: session, exerciseName: item.exerciseName, setNumber: setNumber,
                         reps: held, weightKg: weightKg)
            restTimer.start()
        }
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
private struct NowBadge: View {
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
private struct GlowOutline: View {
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

/// A question over the blurred workout ("Finish workout?", "Discard workout?"):
/// the red action on the left, Resume in solid black on the right.
private struct ConfirmPopup: View {
    let title: String
    let message: String
    let confirmTitle: String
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
                        Text("Resume")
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
private struct PopupButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A set being logged or edited.
struct SetDraft: Identifiable {
    let id = UUID()
    let exerciseName: String
    let setNumber: Int
    var reps: Int
    var weightKg: Double?
    let existing: ExerciseLog?
}

/// Enter the reps and weight actually done.
struct LogSetSheet: View {
    @Environment(\.dismiss) private var dismiss

    let draft: SetDraft
    let onSave: (Int, Double?) -> Void
    let onDelete: (() -> Void)?

    @State private var reps: Int
    @State private var weightText: String

    init(draft: SetDraft, onSave: @escaping (Int, Double?) -> Void, onDelete: (() -> Void)?) {
        self.draft = draft
        self.onSave = onSave
        self.onDelete = onDelete
        _reps = State(initialValue: draft.reps)
        _weightText = State(initialValue: SetFormat.editable(draft.weightKg))
    }

    @FocusState private var weightFocused: Bool

    private var isTimed: Bool { ExerciseLibrary.exercise(named: draft.exerciseName)?.isTimed ?? false }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Text(draft.exerciseName)
                    .font(.custom(AppFont.main, size: 21, relativeTo: .title3))
                    .foregroundStyle(Theme.mainText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 10) {
                    SetupTile(label: isTimed ? "Seconds" : "Reps") {
                        NumberStepper(value: $reps, range: isTimed ? 5...600 : 1...100, step: isTimed ? 5 : 1)
                    }
                    SetupTile(label: "Weight") {
                        WeightStepper(text: $weightText, focus: $weightFocused, compact: true)
                    }
                }

                Button {
                    onSave(reps, SetFormat.parseKg(weightText))
                    dismiss()
                } label: {
                    BigButtonLabel(title: draft.existing == nil ? "Log set" : "Save", color: .black)
                }
                .buttonStyle(SolidWhiteButtonStyle())
                .padding(.top, 4)

                if let onDelete {
                    Button("Delete set", role: .destructive) {
                        onDelete()
                        dismiss()
                    }
                    .font(.appFont(.subheadline))
                    .foregroundStyle(.black)
                }
            }
            .padding(.horizontal, 16)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Theme.background)
            .navigationTitle("Set \(draft.setNumber)")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .tint(.white)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { weightFocused = false }
                        .tint(.black)
                }
            }
        }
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
