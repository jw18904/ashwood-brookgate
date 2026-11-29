import SwiftUI

/// The workout itself. Everything is saved as you go, so you can leave and resume later.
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

    private var loggedCount: Int { session.loggedSets.count }
    private var plannedCount: Int {
        session.plan.reduce(0) { $0 + rowCount(for: $1) }
    }

    var body: some View {
        List {
            Group {
            Section {
                ProgressView(value: Double(min(loggedCount, plannedCount)), total: Double(max(plannedCount, 1))) {
                    HStack {
                        Text("\(loggedCount) of \(plannedCount) sets logged")
                        Spacer()
                        Text(session.startedAt, style: .timer)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .appFont(.subheadline)
                }
                .tint(.red)
            }

            ForEach(session.plan) { item in
                Section {
                    ForEach(1...rowCount(for: item), id: \.self) { setNumber in
                        setRow(item: item, setNumber: setNumber)
                    }
                    Button {
                        store.addSet(to: session, exerciseName: item.exerciseName)
                    } label: {
                        Label("Add set", systemImage: "plus")
                            .appFont(.subheadline)
                    }
                    .tint(.white)
                } header: {
                    HStack {
                        Text(item.exerciseName)
                            .appFont(.headline)
                            .foregroundStyle(.primary)
                            .textCase(nil)
                        Spacer()
                        NavigationLink(value: HomeRoute.progress(item.exerciseName)) {
                            Image(systemName: "chart.line.uptrend.xyaxis")
                                .foregroundStyle(.white)
                        }
                        .accessibilityLabel("\(item.exerciseName) progress")
                    }
                } footer: {
                    if let lastTime = store.lastTimeText(for: item.exerciseName, excluding: session) {
                        Text(lastTime)
                            .appFont(.footnote)
                    }
                }
            }

            Section {
                Button {
                    showingPicker = true
                } label: {
                    Label("Add exercises", systemImage: "plus.circle")
                }
                .tint(.white)
            }
                    }
            .listRowBackground(Theme.panel)
        }
        .themedList()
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
                        confirmingFinish = true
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
                        confirmingDiscard = true
                    }
                } label: {
                    Label("More", systemImage: "ellipsis")
                }
                .tint(.white)
            }
        }
        .confirmationDialog("Finish workout?", isPresented: $confirmingFinish, titleVisibility: .visible) {
            Button("Finish workout") { finish() }
            Button("Keep going", role: .cancel) {}
        } message: {
            Text("You've logged \(loggedCount) of \(plannedCount) sets. Unlogged sets won't be saved.")
        }
        .confirmationDialog("Discard this workout?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
            Button("Discard workout", role: .destructive) {
                restTimer.skip()
                store.delete(session)
                onFinish()
            }
        } message: {
            Text("This deletes the workout and every set logged in it.")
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
            .presentationDetents([.height(320)])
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

    /// Planned sets, or more if extra sets were logged.
    private func rowCount(for item: PlanItem) -> Int {
        max(item.sets, session.sets(for: item.exerciseName).map(\.setNumber).max() ?? 0, 1)
    }

    @ViewBuilder
    private func setRow(item: PlanItem, setNumber: Int) -> some View {
        let logged = session.sets(for: item.exerciseName)
        if let log = logged.first(where: { $0.setNumber == setNumber }) {
            Button {
                editing = SetDraft(exerciseName: item.exerciseName, setNumber: setNumber,
                                   reps: log.reps, weightKg: log.weightKg, existing: log)
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Set \(setNumber)")
                        Text(log.setSummary)
                            .appFont(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if store.isPersonalRecord(log) {
                        PRBadge()
                    }
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Theme.mainText)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edit this set")
        } else {
            // Prefill from the previous set done in this workout, otherwise from the plan.
            let previous = logged.last(where: { $0.setNumber < setNumber })
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Set \(setNumber)")
                    Text(item.setSummary)
                        .appFont(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if item.isTimed {
                    if let hold = holdTimer.current, hold.exerciseName == item.exerciseName,
                       hold.setNumber == setNumber {
                        Label("Holding", systemImage: "timer")
                            .appFont(.subheadline)
                    } else {
                        Button("Start") {
                            startHold(item: item, setNumber: setNumber,
                                      seconds: previous?.reps ?? item.reps,
                                      weightKg: previous?.weightKg ?? item.weightKg)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .disabled(holdTimer.current != nil)
                        .accessibilityHint("Starts a countdown; a bell rings when time's up")
                    }
                } else {
                    Button("Log") {
                        editing = SetDraft(exerciseName: item.exerciseName, setNumber: setNumber,
                                           reps: previous?.reps ?? item.reps,
                                           weightKg: previous?.weightKg ?? item.weightKg, existing: nil)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                }
            }
        }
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

    private func finish() {
        restTimer.skip()
        store.finish(session)
        onFinish()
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

    var body: some View {
        NavigationStack {
            Form {
                Group {
                Section {
                    if ExerciseLibrary.exercise(named: draft.exerciseName)?.isTimed == true {
                        Stepper(value: $reps, in: 5...600, step: 5) {
                            LabeledContent("Seconds", value: "\(reps)")
                        }
                    } else {
                        Stepper(value: $reps, in: 1...100) {
                            LabeledContent("Reps", value: "\(reps)")
                        }
                    }
                    HStack(spacing: 12) {
                        Text("Weight")
                        Spacer()
                        Button { adjustWeight(by: -2.5) } label: { Image(systemName: "minus.circle.fill") }
                            .accessibilityLabel("2.5 kilograms less")
                        TextField("0", text: $weightText)
                            .multilineTextAlignment(.center)
                            .frame(width: 70)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                        Button { adjustWeight(by: 2.5) } label: { Image(systemName: "plus.circle.fill") }
                            .accessibilityLabel("2.5 kilograms more")
                        Text("kg").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .imageScale(.large)
                    .tint(.white)
                } header: {
                    Text(draft.exerciseName)
                        .appFont(.headline)
                        .foregroundStyle(.primary)
                        .textCase(nil)
                }

                if let onDelete {
                    Button("Delete set", role: .destructive) {
                        onDelete()
                        dismiss()
                    }
                }
                            }
                .listRowBackground(Theme.panel)
            }
            .appFont(.body)
            .themedList()
            .navigationTitle("Set \(draft.setNumber)")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(draft.existing == nil ? "Log set" : "Save") {
                        onSave(reps, SetFormat.parseKg(weightText))
                        dismiss()
                    }
                    .tint(.white)
                }
            }
        }
    }

    private func adjustWeight(by delta: Double) {
        let current = SetFormat.parseKg(weightText) ?? 0
        weightText = SetFormat.editable(max(0, current + delta))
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
                Button("+15s") { restTimer.add(seconds: 15) }
                    .buttonStyle(.borderedProminent)
                Button("Skip") { restTimer.skip() }
                    .buttonStyle(.borderedProminent)
            }
            .tint(.red)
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
