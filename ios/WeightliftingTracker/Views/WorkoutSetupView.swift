import SwiftUI

/// Before a workout: review and adjust sets, reps and weight; add or remove exercises;
/// save as a routine; then start.
struct WorkoutSetupView: View {
    @EnvironmentObject private var store: WorkoutLogStore
    @Environment(\.dismiss) private var dismiss

    let draft: WorkoutDraft
    let onStart: (WorkoutSession) -> Void

    @State private var items: [SetupItem]
    /// The routine changes are saved to (the one this came from, or one saved from here).
    @State private var routine: Routine?
    @State private var showingPicker = false
    @State private var showingOrder = false
    @State private var showingNameAlert = false
    @State private var showingActiveAlert = false
    /// "Delete routine?", from the bin at the top of a saved routine.
    @State private var confirmingDeleteRoutine = false
    /// "Rename routine", from the pencil at the top of a saved routine.
    @State private var renamingRoutine = false
    /// The ⋯ menu on a saved routine: rename, order & supersets, add exercises, delete.
    @State private var showingRoutineMenu = false
    @State private var routineName = ""
    @State private var justSaved = false
    @State private var prefilled = false
    /// The progression suggestion behind each exercise's reps and weight.
    @State private var advice: [String: Suggestion] = [:]
    /// The card swiped open to show Change and Remove, and the exercise being changed.
    @State private var openSwipe: UUID?
    @State private var replacing: ReplaceTarget?

    init(draft: WorkoutDraft, onStart: @escaping (WorkoutSession) -> Void) {
        self.draft = draft
        self.onStart = onStart
        _items = State(initialValue: draft.items.map { SetupItem(plan: $0) })
        _routine = State(initialValue: draft.routine)
    }

    private var plan: [PlanItem] { items.map(\.plan) }

    var body: some View {
        List {
            // Up top, so the order can be sorted before going through each exercise.
            if items.count >= 2 {
                Section {
                    Button {
                        showingOrder = true
                    } label: {
                        Label("Reorder & supersets", systemImage: "arrow.up.arrow.down")
                    }
                    .tint(.white)
                }
                .listRowBackground(Theme.panel)
            }

            Section {
                ForEach($items) { $item in
                    let index = items.firstIndex { $0.id == item.id } ?? 0
                    // Swipe left for Change and Remove.
                    MiloSwipeRow(id: item.id, openID: $openSwipe, actions: [
                        .init(title: "Change", systemImage: "arrow.triangle.2.circlepath", fill: .white, iconColor: .black) {
                            replacing = ReplaceTarget(id: item.id, exerciseName: item.exerciseName)
                        },
                        .init(title: "Remove", systemImage: "trash", fill: MiloMuscleMap.primaryColor, iconColor: .white) {
                            let id = item.id
                            withAnimation(.snappy) {
                                items.removeAll { $0.id == id }
                                items = items.normalizedSupersets()
                            }
                        },
                    ]) {
                    SetupExerciseCard(
                        number: index + 1,
                        tag: supersetTag(at: index),
                        exerciseName: item.exerciseName,
                        sets: $item.sets,
                        reps: $item.reps,
                        weightText: $item.weightText,
                        lastTime: store.lastTimeText(for: item.exerciseName),
                        advice: advice[item.exerciseName]
                    )
                    // Supersets get a white bracket down the side (set them up in Reorder & supersets).
                    .padding(.leading, items.bracketPart(at: index) == nil ? 0 : 16)
                    .overlay(alignment: .leading) {
                        if let part = items.bracketPart(at: index) {
                            SupersetBracket(part: part)
                        }
                    }
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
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
                Text("Reps and weights follow your goal and how your last session went; the note on each exercise says why. Tap a number to type your own. Leave the weight empty for bodyweight. Swipe left on an exercise to change it for another or remove it.")
                    .appFont(.footnote)
            }
            }
            .listRowBackground(Theme.panel)
        }
        .themedList()
        .listSectionSpacing(.compact)
        .scrollDismissesKeyboard(.interactively)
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
            // A saved routine's ⋯: rename it, change its order and supersets, add exercises, or delete it.
            if routine != nil {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        withoutAnimation { showingRoutineMenu = true }
                    } label: {
                        Label("Routine options", systemImage: "ellipsis")
                    }
                    .tint(.white)
                }
            }
        }
        .fullScreenCover(isPresented: $showingRoutineMenu) {
            MiloActionsPopup(title: routine?.name ?? "Routine", actions: [
                .init(title: "Rename", systemImage: "pencil", perform: {
                    afterRoutineMenu {
                        routineName = routine?.name ?? ""
                        withoutAnimation { renamingRoutine = true }
                    }
                }),
                .init(title: "Order & supersets", systemImage: "arrow.up.arrow.down", perform: {
                    afterRoutineMenu { showingOrder = true }
                }),
                .init(title: "Add exercises", systemImage: "plus", perform: {
                    afterRoutineMenu { showingPicker = true }
                }),
                .init(title: "Delete routine", systemImage: "trash", isDestructive: true, perform: {
                    afterRoutineMenu { withoutAnimation { confirmingDeleteRoutine = true } }
                }),
            ], onClose: { withoutAnimation { showingRoutineMenu = false } })
            .presentationBackground(.ultraThinMaterial)
        }
        .fullScreenCover(isPresented: $confirmingDeleteRoutine) {
            ConfirmPopup(
                title: "Delete routine?",
                message: "\u{201C}\(routine?.name ?? "")\u{201D} will be removed from your routines. Workouts you've done with it stay in your history.",
                confirmTitle: "Delete",
                cancelTitle: "Keep",
                onConfirm: {
                    withoutAnimation { confirmingDeleteRoutine = false }
                    if let routine { store.delete(routine) }
                    routine = nil
                    dismiss()
                },
                onResume: { withoutAnimation { confirmingDeleteRoutine = false } }
            )
            .presentationBackground(.ultraThinMaterial)
        }
        .fullScreenCover(isPresented: $renamingRoutine) {
            ConfirmPopup(
                title: "Rename routine",
                message: "This is the name on the home screen and on workouts you start from it.",
                field: ("Name, e.g. Upper body", $routineName),
                confirmTitle: "Save",
                confirmIsDestructive: false,
                cancelTitle: "Cancel",
                onConfirm: {
                    let name = routineName.trimmingCharacters(in: .whitespaces)
                    if let routine, !name.isEmpty { store.rename(routine, to: name) }
                    withoutAnimation { renamingRoutine = false }
                },
                onResume: { withoutAnimation { renamingRoutine = false } }
            )
            .presentationBackground(.ultraThinMaterial)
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
        .navigationDestination(item: $replacing) { target in
            ReplaceExerciseView(current: target.exerciseName, exclude: Set(items.map(\.exerciseName))) { exercise in
                replace(target.id, with: exercise)
                replacing = nil
            }
        }
        .sheet(isPresented: $showingOrder) {
            PlanOrderSheet(items: items, name: \.exerciseName, detail: { "\($0.sets) sets" }) { items = $0 }
        }
        .sheet(isPresented: $showingPicker) {
            NavigationStack {
                ExercisePickerView(buttonTitle: "Add") { selected in
                    let existing = Set(items.map(\.exerciseName))
                    let start = items.count
                    items += selected.filter { !existing.contains($0.name) }.map { SetupItem(plan: PlanItem(exercise: $0)) }
                    for index in start..<items.count { applySuggestion(at: index, keepSets: false) }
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

    /// Fills in each exercise's reps and weight from the progression rules (once, so edits
    /// aren't overwritten).
    private func prefillFromLastSession() {
        guard !prefilled else { return }
        prefilled = true
        for index in items.indices { applySuggestion(at: index, keepSets: true) }
    }

    /// Applies the suggestion for one exercise. `keepSets` keeps a routine's or generated
    /// workout's set count (a lighter week still takes one off).
    private func applySuggestion(at index: Int, keepSets: Bool) {
        let name = items[index].exerciseName
        guard let suggestion = Progression.suggest(for: name, store: store,
                                                   plannedSets: keepSets ? items[index].sets : nil) else { return }
        advice[name] = suggestion
        items[index].sets = suggestion.sets
        items[index].reps = suggestion.reps
        // With no history and nothing to estimate from, keep any weight the routine already has.
        if suggestion.weightKg != nil || suggestion.trend != .new {
            items[index].weightText = SetFormat.editable(suggestion.weightKg)
        }
    }

    /// Swaps an exercise for another in the same place, keeping its set count and superset, with
    /// fresh reps and weight from the progression rules.
    private func replace(_ id: UUID, with exercise: LibraryExercise) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        var item = SetupItem(plan: PlanItem(exercise: exercise))
        item.sets = items[index].sets
        item.supersetID = items[index].supersetID
        items[index] = item
        applySuggestion(at: index, keepSets: true)
    }

    /// "A1", "A2"… for exercises in a superset, nil otherwise.
    private func supersetTag(at index: Int) -> String? {
        guard let id = items[index].supersetID, let letter = items.supersetLetters()[id] else { return nil }
        return "\(letter)\(index - items.supersetRun(containing: index).lowerBound + 1)"
    }

    private func start() {
        let name = routine?.name ?? draft.name
        let names = Set(plan.map(\.exerciseName))
        let cooldown = UserProfile.cooldownItems().filter { !names.contains($0.exerciseName) }
        var items = plan
        if let cardio = UserProfile.cardioItem(), !plan.contains(where: { CardioLibrary.isCardio($0.exerciseName) }) {
            items = cardio.placement == .before ? [cardio.item] + items : items + [cardio.item]
        }
        onStart(store.startWorkout(WorkoutDraft(name: name, items: items + cooldown)))
    }

    private func flashSaved() {
        justSaved = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            justSaved = false
        }
    }
}

/// The exercise whose Change page is open.
extension WorkoutSetupView {
    /// Closes the routine's ⋯ menu, then (once it's gone) opens what was chosen in it.
    fileprivate func afterRoutineMenu(_ next: @escaping () -> Void) {
        withoutAnimation { showingRoutineMenu = false }
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            next()
        }
    }
}

private struct ReplaceTarget: Hashable, Identifiable {
    let id: UUID
    let exerciseName: String
}

/// Editable row state; the weight is kept as text so typing isn't lost when tapping a button.
private struct SetupItem: Identifiable, SupersetLinkable {
    let id = UUID()
    let exerciseName: String
    var sets: Int
    var reps: Int
    var weightText: String
    var supersetID: UUID?

    init(plan: PlanItem) {
        exerciseName = plan.exerciseName
        sets = plan.sets
        reps = plan.reps
        weightText = SetFormat.editable(plan.weightKg)
        supersetID = plan.supersetID
    }

    var plan: PlanItem {
        PlanItem(exerciseName: exerciseName, sets: sets, reps: reps, weightKg: SetFormat.parseKg(weightText),
                 supersetID: supersetID)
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
