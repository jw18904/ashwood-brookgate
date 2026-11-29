import SwiftUI

/// Before a workout: review and adjust sets, reps and weight; add or remove exercises;
/// save as a routine; then start.
struct WorkoutSetupView: View {
    @EnvironmentObject private var store: WorkoutLogStore

    let draft: WorkoutDraft
    let onStart: (WorkoutSession) -> Void

    @State private var items: [SetupItem]
    /// The routine changes are saved to (the one this came from, or one saved from here).
    @State private var routine: Routine?
    @State private var showingPicker = false
    @State private var showingNameAlert = false
    @State private var showingActiveAlert = false
    @State private var routineName = ""
    @State private var justSaved = false
    @State private var prefilled = false

    init(draft: WorkoutDraft, onStart: @escaping (WorkoutSession) -> Void) {
        self.draft = draft
        self.onStart = onStart
        _items = State(initialValue: draft.items.map(SetupItem.init(plan:)))
        _routine = State(initialValue: draft.routine)
    }

    private var plan: [PlanItem] { items.map(\.plan) }

    var body: some View {
        List {
            Group {
            ForEach($items) { $item in
                Section {
                    Stepper(value: $item.sets, in: 1...10) {
                        LabeledContent("Sets", value: "\(item.sets)")
                    }
                    if ExerciseLibrary.exercise(named: item.exerciseName)?.isTimed == true {
                        Stepper(value: $item.reps, in: 5...600, step: 5) {
                            LabeledContent("Seconds per set", value: "\(item.reps)")
                        }
                    } else {
                        Stepper(value: $item.reps, in: 1...50) {
                            LabeledContent("Reps per set", value: "\(item.reps)")
                        }
                    }
                    HStack {
                        Text("Weight")
                        Spacer()
                        TextField("0", text: $item.weightText)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                        Text("kg")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text(item.exerciseName)
                        .appFont(.headline)
                        .foregroundStyle(.primary)
                        .textCase(nil)
                } footer: {
                    if let lastTime = store.lastTimeText(for: item.exerciseName) {
                        Text(lastTime)
                            .appFont(.footnote)
                    }
                }
            }
            .onDelete { items.remove(atOffsets: $0) }

            Section {
                Button {
                    showingPicker = true
                } label: {
                    Label("Add exercises", systemImage: "plus.circle")
                }
                .tint(.white)
            } footer: {
                Text("Weights are filled in from your last session. Leave the weight at 0 for bodyweight. Swipe left on an exercise to remove it.")
                    .appFont(.footnote)
            }
                    }
            .listRowBackground(Theme.panel)
        }
        .themedList()
        .navigationTitle(routine?.name ?? draft.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(justSaved ? "Saved" : (routine == nil ? "Save as routine" : "Save routine")) {
                    if let routine {
                        store.update(routine, items: plan)
                        flashSaved()
                    } else {
                        routineName = ""
                        showingNameAlert = true
                    }
                }
                .tint(.white)
                .disabled(items.isEmpty || justSaved)
            }
        }
        .alert("Save as routine", isPresented: $showingNameAlert) {
            TextField("Name, e.g. Upper body", text: $routineName)
            Button("Save") {
                let name = routineName.trimmingCharacters(in: .whitespaces)
                routine = store.saveRoutine(name: name.isEmpty ? "My routine" : name, items: plan)
                flashSaved()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Saved routines appear on the home screen so you can start them again with one tap.")
        }
        .alert("Workout in progress", isPresented: $showingActiveAlert) {
            Button("Discard it and start this one", role: .destructive) {
                if let active = store.activeSession { store.delete(active) }
                start()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You already have a workout in progress. Starting this one will discard it and any sets logged in it.")
        }
        .sheet(isPresented: $showingPicker) {
            NavigationStack {
                ExercisePickerView(buttonTitle: "Add") { selected in
                    let existing = Set(items.map(\.exerciseName))
                    items += selected.filter { !existing.contains($0.name) }.map { exercise in
                        var plan = PlanItem(exercise: exercise)
                        plan.weightKg = store.lastWeight(of: exercise.name)
                        return SetupItem(plan: plan)
                    }
                    showingPicker = false
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showingPicker = false }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                if store.activeSession != nil {
                    showingActiveAlert = true
                } else {
                    start()
                }
            } label: {
                BigButtonLabel(title: "Start workout")
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .disabled(items.isEmpty)
            .padding()
            .background(Theme.background)
        }
        .onAppear(perform: prefillFromLastSession)
        .hidesTabBar()
    }

    /// Uses the weight from the last session for each exercise (once, so edits aren't overwritten).
    private func prefillFromLastSession() {
        guard !prefilled else { return }
        prefilled = true
        for index in items.indices {
            if let kg = store.lastWeight(of: items[index].exerciseName) {
                items[index].weightText = SetFormat.editable(kg)
            }
        }
    }

    private func start() {
        let name = routine?.name ?? draft.name
        onStart(store.startWorkout(WorkoutDraft(name: name, items: plan)))
    }

    private func flashSaved() {
        justSaved = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            justSaved = false
        }
    }
}

/// Editable row state; the weight is kept as text so typing isn't lost when tapping a button.
private struct SetupItem: Identifiable {
    let id = UUID()
    let exerciseName: String
    var sets: Int
    var reps: Int
    var weightText: String

    init(plan: PlanItem) {
        exerciseName = plan.exerciseName
        sets = plan.sets
        reps = plan.reps
        weightText = SetFormat.editable(plan.weightKg)
    }

    var plan: PlanItem {
        PlanItem(exerciseName: exerciseName, sets: sets, reps: reps, weightKg: SetFormat.parseKg(weightText))
    }
}

#Preview {
    NavigationStack {
        WorkoutSetupView(draft: WorkoutDraft(
            name: "Custom workout",
            items: ExerciseLibrary.all.prefix(2).map(PlanItem.init(exercise:))
        )) { _ in }
        .environmentObject(WorkoutLogStore())
    }
}
