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
    @FocusState private var weightFocused: Bool

    init(draft: WorkoutDraft, onStart: @escaping (WorkoutSession) -> Void) {
        self.draft = draft
        self.onStart = onStart
        _items = State(initialValue: draft.items.map(SetupItem.init(plan:)))
        _routine = State(initialValue: draft.routine)
    }

    private var plan: [PlanItem] { items.map(\.plan) }

    var body: some View {
        List {
            Section {
                ForEach($items) { $item in
                    SetupExerciseCard(
                        number: (items.firstIndex { $0.id == item.id } ?? 0) + 1,
                        exerciseName: item.exerciseName,
                        sets: $item.sets,
                        reps: $item.reps,
                        weightText: $item.weightText,
                        lastTime: store.lastTimeText(for: item.exerciseName),
                        weightFocus: $weightFocused
                    )
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
                .onDelete { items.remove(atOffsets: $0) }
            }

            Group {
            Section {
                Button {
                    showingPicker = true
                } label: {
                    Label("Add exercises", systemImage: "plus.circle")
                }
                .tint(.white)
            } footer: {
                Text("Weights are filled in from your last session; − and + move in 2.5kg steps, or tap the number to type one. Leave it empty for bodyweight. Swipe left on an exercise to remove it.")
                    .appFont(.footnote)
            }
            }
            .listRowBackground(Theme.panel)
        }
        .themedList()
        .listSectionSpacing(.compact)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            // Only for the weight fields, not the routine name pop-up's keyboard.
            if weightFocused {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { weightFocused = false }
                        .tint(.black)
                }
            }
        }
        .navigationTitle(routine?.name ?? draft.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(justSaved ? "Saved" : (routine == nil ? "Save as routine" : "Save routine")) {
                    if let routine {
                        store.update(routine, items: plan)
                        flashSaved()
                    } else {
                        routineName = ""
                        withoutAnimation { showingNameAlert = true }
                    }
                }
                .tint(.white)
                .disabled(items.isEmpty || justSaved)
            }
        }
        .fullScreenCover(isPresented: $showingNameAlert) {
            ConfirmPopup(
                title: "Save as routine",
                message: "Saved routines appear on the home screen so you can start them again with one tap.",
                field: ("Name, e.g. Upper body", $routineName),
                confirmTitle: "Save",
                confirmIsDestructive: false,
                cancelTitle: "Cancel",
                onConfirm: {
                    let name = routineName.trimmingCharacters(in: .whitespaces)
                    routine = store.saveRoutine(name: name.isEmpty ? "My routine" : name, items: plan)
                    withoutAnimation { showingNameAlert = false }
                    flashSaved()
                },
                onResume: { withoutAnimation { showingNameAlert = false } }
            )
            .presentationBackground(.ultraThinMaterial)
        }
        .fullScreenCover(isPresented: $showingActiveAlert) {
            ConfirmPopup(
                title: "Workout in progress",
                message: "You already have a workout going. Starting this one will discard it and any sets logged in it.",
                confirmTitle: "Start new",
                cancelTitle: "Cancel",
                onConfirm: {
                    withoutAnimation { showingActiveAlert = false }
                    if let active = store.activeSession { store.delete(active) }
                    start()
                },
                onResume: { withoutAnimation { showingActiveAlert = false } }
            )
            .presentationBackground(.ultraThinMaterial)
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
                    withoutAnimation { showingActiveAlert = true }
                } else {
                    start()
                }
            } label: {
                BigButtonLabel(title: "Start workout", color: .black)
            }
            .buttonStyle(SolidWhiteButtonStyle())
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
        let names = Set(plan.map(\.exerciseName))
        let cooldown = UserProfile.cooldownItems().filter { !names.contains($0.exerciseName) }
        onStart(store.startWorkout(WorkoutDraft(name: name, items: plan + cooldown)))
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
