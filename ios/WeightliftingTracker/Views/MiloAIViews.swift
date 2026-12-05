import SwiftUI

/// "Today's Optimized Workout", step 1: how long you've got and what equipment you have.
struct OptimisedSetupView: View {
    /// The page title and the button's label (Traditional Splits uses this page too).
    var title = "Optimized Workout"
    var buttonTitle = "Build my workout"
    let onNext: (Int, [EquipmentKit]) -> Void

    /// Shared with Traditional Splits, so regulars can just tap the button.
    @AppStorage("lastWorkoutMinutes") private var minutes = 45
    @AppStorage("lastEquipmentKits") private var savedKits = ""
    @State private var selected: Set<EquipmentKit> = []

    private let options = [15, 20, 30, 45, 60, 75, 90]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("How long have you got?")
                    .appFont(.title3)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(options, id: \.self) { option in
                        let isOn = option == minutes
                        Button {
                            minutes = option
                        } label: {
                            Text("\(option) min")
                                .font(.appFont(.headline))
                                .foregroundStyle(isOn ? Color.white : .black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(isOn ? Color.black : .white, in: RoundedRectangle(cornerRadius: 16))
                                .contentShape(RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }

                Text("What equipment do you have?")
                    .appFont(.title3)
                    .padding(.top, 8)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(EquipmentKit.allCases) { kit in
                        let isOn = selected.contains(kit)
                        Button {
                            toggle(kit)
                        } label: {
                            VStack(spacing: 6) {
                                EquipmentIcon(kit: kit)
                                    .frame(height: 24)
                                Text(kit.title)
                                    .font(.custom(AppFont.main, size: 15, relativeTo: .subheadline))
                                    .multilineTextAlignment(.center)
                            }
                            .foregroundStyle(isOn ? Color.white : .black)
                            .frame(maxWidth: .infinity, minHeight: 62)
                            .padding(.vertical, 6)
                            .background(isOn ? Color.black : .white, in: RoundedRectangle(cornerRadius: 16))
                            .contentShape(RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle(title)
        .sensoryFeedback(.selection, trigger: selected)
        .sensoryFeedback(.selection, trigger: minutes)
        .safeAreaInset(edge: .bottom) {
            Button {
                let kits = EquipmentKit.allCases.filter { selected.contains($0) }
                savedKits = kits.map(\.rawValue).joined(separator: ",")
                onNext(minutes, kits)
            } label: {
                BigButtonLabel(title: selected.isEmpty ? "Select your equipment" : buttonTitle, color: .black)
            }
            .buttonStyle(SolidWhiteButtonStyle())
            .disabled(selected.isEmpty)
            .padding()
            .background(Theme.background)
        }
        .onAppear {
            if selected.isEmpty {
                selected = Set(savedKits.split(separator: ",").compactMap { EquipmentKit(rawValue: String($0)) })
            }
        }
        .hidesTabBar()
    }

    /// "Nothing" and "Full gym" can't be combined with the others.
    private func toggle(_ kit: EquipmentKit) {
        if kit == .nothing || kit == .fullGym {
            selected = selected.contains(kit) ? [] : [kit]
        } else {
            selected.remove(.nothing)
            selected.remove(.fullGym)
            if selected.contains(kit) { selected.remove(kit) } else { selected.insert(kit) }
        }
    }
}

/// "Today's Optimized Workout", step 2: the muscle groups Milo picked (readiest first), lit up
/// on Milo, and the exercises for them. Edit swaps, removes or adds exercises; "Looks good" goes on
/// to the workout in its running order, which moves round the muscles in turn.
struct OptimisedPlanView: View {
    @EnvironmentObject private var store: WorkoutLogStore

    let minutes: Int
    let kits: [EquipmentKit]
    /// A Traditional Splits workout to preview, instead of building Milo's own plan.
    let split: TrainingSplit?
    let splitDraft: WorkoutDraft?
    let onAccept: (WorkoutDraft) -> Void

    /// Today's Optimized Workout: Milo builds the plan from the time and equipment.
    init(minutes: Int, kits: [EquipmentKit], onAccept: @escaping (WorkoutDraft) -> Void) {
        self.minutes = minutes
        self.kits = kits
        self.split = nil
        self.splitDraft = nil
        self.onAccept = onAccept
    }

    /// Traditional Splits: a preview of the workout already generated for the split.
    init(split: TrainingSplit, draft: WorkoutDraft, onAccept: @escaping (WorkoutDraft) -> Void) {
        self.minutes = 0
        self.kits = []
        self.split = split
        self.splitDraft = draft
        self.onAccept = onAccept
    }

    @State private var plan: WorkoutGenerator.OptimisedPlan?
    @State private var built = false
    @State private var editing = false
    @State private var replacing: LibraryExercise?
    @State private var adding = false

    /// The plan's groups that still have exercises, then any group an added exercise brought in.
    private var shownGroups: [MuscleGroup] {
        guard let plan else { return [] }
        var groups = plan.groups
        for exercise in plan.exercises where !groups.contains(exercise.muscleGroup) {
            groups.append(exercise.muscleGroup)
        }
        return groups.filter { group in plan.exercises.contains { $0.muscleGroup == group } }
    }

    var body: some View {
        ScrollView {
            if let plan {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    ForEach(shownGroups) { group in
                        groupSection(group, exercises: plan.exercises.filter { $0.muscleGroup == group })
                    }
                    if editing {
                        Button {
                            adding = true
                        } label: {
                            Label("Add an exercise", systemImage: "plus.circle.fill")
                                .font(.appFont(.headline))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.panel))
                        }
                        .buttonStyle(PopupButtonStyle())
                    }
                }
                .padding()
                .animation(.snappy, value: plan)
                .animation(.snappy, value: editing)
            } else if built {
                Text("There aren't any exercises for that equipment. Go back and add some more.")
                    .appFont(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
        }
        .background(Theme.background)
        // A slim bar, so the muscle groups' title sits right at the top (no big-title gap above it).
        .navigationTitle("Milo's plan")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onAppear(perform: build)
        .safeAreaInset(edge: .bottom) {
            if plan != nil { buttons }
        }
        .navigationDestination(item: $replacing) { exercise in
            ReplaceExerciseView(current: exercise.name, exclude: Set(plan?.exercises.map(\.name) ?? [])) { swap in
                if let index = plan?.exercises.firstIndex(of: exercise) {
                    plan?.exercises[index] = swap
                }
                replacing = nil
            }
            .hidesTabBar()
        }
        .sheet(isPresented: $adding) {
            NavigationStack {
                ExercisePickerView(muscleGroups: pickerGroups, buttonTitle: "Add") { selected in
                    let existing = Set(plan?.exercises.map(\.name) ?? [])
                    plan?.exercises += selected.filter { !existing.contains($0.name) }
                    adding = false
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { adding = false }
                    }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: editing)
        .hidesTabBar()
    }

    private func build() {
        guard !built else { return }
        if let split, let splitDraft {
            plan = WorkoutGenerator.OptimisedPlan(
                groups: split.groupWeights.map(\.group),
                exercises: splitDraft.items.compactMap { ExerciseLibrary.exercise(named: $0.exerciseName) })
        } else {
            plan = WorkoutGenerator.optimised(kits: Set(kits), minutes: minutes, store: store)
        }
        built = true
    }

    /// "Chest, Shoulders & Triceps".
    private static func listed(_ groups: [MuscleGroup]) -> String {
        let names = groups.map(\.title)
        guard names.count > 1 else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " & " + names.last!
    }

    /// Milo's groups first in "Add an exercise", then the rest.
    private var pickerGroups: [MuscleGroup] {
        shownGroups + MuscleGroup.allCases.filter { !shownGroups.contains($0) }
    }

    // MARK: - Header: the groups, on Milo

    private var header: some View {
        let groups = shownGroups
        let readiness = Readiness.byGroup(store: store)
        return VStack(alignment: .leading, spacing: 14) {
            // A split is titled by its name ("Push"), with its groups under it; Milo's own plan is
            // titled by the groups he picked.
            Text(split?.title ?? groups.map(\.title).joined(separator: " & "))
                .font(.custom(AppFont.main, size: 40, relativeTo: .largeTitle))
                .foregroundStyle(Theme.mainText)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
            Text(split != nil ? Self.listed(groups) : "Your freshest muscle groups right now, so they're ready to work hard.")
                .font(.custom(AppFont.small, size: 20, relativeTo: .body))
                .foregroundStyle(Theme.smallText)
            MiloMuscleMap { muscle in
                muscle.group.map { groups.contains($0) } == true ? .primary : .none
            }
            .frame(maxWidth: 300, maxHeight: 250)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            FlowLayout(spacing: 8) {
                ForEach(groups) { group in
                    Text("\(group.title) · \(Readiness.percent(readiness[group] ?? 1)) ready")
                        .font(.custom(AppFont.main, size: 14, relativeTo: .caption))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(.black))
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Exercises

    private func groupSection(_ group: MuscleGroup, exercises: [LibraryExercise]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(group.title)
                .font(.custom(AppFont.main, size: 24, relativeTo: .title2))
                .foregroundStyle(Theme.mainText)
            VStack(spacing: 0) {
                ForEach(Array(exercises.enumerated()), id: \.element.id) { index, exercise in
                    if index > 0 {
                        Rectangle()
                            .fill(.white.opacity(0.3))
                            .frame(height: 1)
                            .padding(.leading, 16)
                    }
                    exerciseRow(exercise)
                }
            }
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.panel))
        }
    }

    private func exerciseRow(_ exercise: LibraryExercise) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name)
                    .font(.custom(AppFont.main, size: 18, relativeTo: .headline))
                    .foregroundStyle(Theme.mainText)
                Text(exercise.primaryMuscle.title)
                    .appFont(.caption)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if editing {
                Button {
                    replacing = exercise
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(.black)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(.white))
                }
                .buttonStyle(PopupButtonStyle())
                .accessibilityLabel("Change \(exercise.name)")
                Button {
                    plan?.exercises.removeAll { $0.id == exercise.id }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(MiloMuscleMap.primaryColor))
                }
                .buttonStyle(PopupButtonStyle())
                .accessibilityLabel("Remove \(exercise.name)")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .transition(.opacity)
    }

    // MARK: - Edit / Looks good

    private var buttons: some View {
        HStack(spacing: 12) {
            Button {
                editing.toggle()
            } label: {
                BigButtonLabel(title: editing ? "Done" : "Edit", color: .black)
            }
            .buttonStyle(SolidWhiteButtonStyle())
            .frame(maxWidth: 130)
            Button {
                guard let plan else { return }
                // A split keeps its own order (freshest first), with abs always last; Milo's plan
                // goes round the muscles in turn.
                let ordered = split != nil
                    ? plan.exercises.filter { $0.primaryMuscle != .core } + plan.exercises.filter { $0.primaryMuscle == .core }
                    : WorkoutGenerator.alternated(plan.exercises, groups: plan.groups, store: store)
                onAccept(WorkoutDraft(name: split.map { "\($0.title) workout" } ?? "Optimized workout",
                                      items: WorkoutGenerator.planItems(ordered, store: store)))
            } label: {
                BigButtonLabel(title: "Looks good", color: .white)
            }
            .buttonStyle(SolidBlackButtonStyle())
            .disabled(plan?.exercises.isEmpty ?? true)
        }
        .padding()
        .background(Theme.background)
    }
}

/// A solid black, capsule-shaped button (Today's Optimized Workout, and "Looks good" on Milo's plan).
struct SolidBlackButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(.black, in: Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.5)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
