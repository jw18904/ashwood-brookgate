import SwiftUI

/// Pick any number of exercises from the library (step 2 of "Create my own workout",
/// and "Add exercises"). First tap a muscle group, then pick from its exercises; searching
/// shows matches from every group at once. Selections carry across groups, and the button
/// at the bottom adds them all.
///
/// For "Create my own workout" (`stepsThroughGroups`), a group's list leads on to the next
/// chosen group ("Next: Abs"), and Next on the last group's list finishes.
struct ExercisePickerView: View {
    /// The muscle groups to offer.
    var muscleGroups: [MuscleGroup] = MuscleGroup.allCases
    var buttonTitle = "Next"
    var stepsThroughGroups = false
    let onNext: ([LibraryExercise]) -> Void

    /// Selected exercise IDs, in the order they were picked.
    @State private var selectedIDs: [String] = []
    @State private var search = ""
    @State private var openGroup: MuscleGroup?
    @State private var detail: LibraryExercise?

    private var isSearching: Bool { !search.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        Group {
            if muscleGroups.count == 1, let only = muscleGroups.first {
                // Only one group chosen: go straight to its exercises.
                ExerciseChoiceList(group: only, selectedIDs: $selectedIDs)
            } else {
                groupList
            }
        }
        .appFont(.body)
        .navigationTitle(muscleGroups.count == 1 ? muscleGroups[0].title : "Choose exercises")
        .safeAreaInset(edge: .bottom) { addButton }
        .navigationDestination(item: $openGroup) { group in
            ExerciseChoiceList(group: group, selectedIDs: $selectedIDs)
                .id(group)
                .navigationTitle(group.title)
                .safeAreaInset(edge: .bottom) { bottomButton(in: group) }
                .hidesTabBar()
        }
        .navigationDestination(item: $detail) { exercise in
            ExerciseDetailView(exercise: exercise)
        }
        .hidesTabBar()
    }

    /// The muscle groups, each showing how many of its exercises are picked; or search results.
    private var groupList: some View {
        List {
            Group {
                if isSearching {
                    let results = ExerciseLibrary.search(search, in: muscleGroups.flatMap { ExerciseLibrary.exercises(in: $0) })
                    if results.isEmpty {
                        Text("No exercises match “\(search)”")
                            .appFont(.subheadline)
                    }
                    ForEach(results) { exercise in
                        ExerciseChoiceRow(exercise: exercise, showsGroup: true, selectedIDs: $selectedIDs) {
                            detail = exercise
                        }
                    }
                } else {
                    Section {
                        ForEach(muscleGroups) { group in
                            groupRow(group, first: group == muscleGroups.first)
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
                        }
                    } footer: {
                        Text("Tap a muscle group to pick its exercises. Your picks are kept as you go back and forth.")
                            .appFont(.footnote)
                            .padding(.top, 8)
                    }
                }
            }
            .listRowBackground(Theme.panel)
        }
        .themedList()
        .searchable(text: $search, prompt: "Search all exercises")
    }

    /// A muscle group: its name, big, with Milo showing its muscles in red, and how many of
    /// its exercises are picked (once there are any). A thin white line above all but the first.
    private func groupRow(_ group: MuscleGroup, first: Bool) -> some View {
        let picked = ExerciseLibrary.exercises(in: group).filter { selectedIDs.contains($0.id) }.count
        return Button {
            openGroup = group
        } label: {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(group.title)
                        .font(.custom(AppFont.main, size: 46, relativeTo: .largeTitle))
                        .foregroundStyle(Theme.mainText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if picked > 0 {
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .heavy))
                            Text("\(picked) picked")
                                .font(.custom(AppFont.small, size: 19, relativeTo: .subheadline))
                        }
                        .foregroundStyle(.black)
                        .transition(.opacity)
                    }
                }
                Spacer(minLength: 8)
                MiloFigure(side: group == .back || group == .triceps ? .back : .front,
                           highlight: { muscle in muscle.group == group ? .primary : .none })
                    .frame(height: 92)
                Image(systemName: "arrow.right")
                    .font(.system(size: 20, weight: .heavy))
                    .foregroundStyle(.white)
            }
            .padding(.vertical, 12)
            .overlay(alignment: .top) {
                if !first {
                    Rectangle()
                        .fill(.white.opacity(0.35))
                        .frame(height: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PopupButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(group.title + (picked > 0 ? ", \(picked) picked" : ""))
        .accessibilityAddTraits(.isButton)
    }

    /// While stepping through the chosen groups, the group after this one (nil on the last).
    private func nextGroup(after group: MuscleGroup) -> MuscleGroup? {
        guard stepsThroughGroups, let index = muscleGroups.firstIndex(of: group),
              index + 1 < muscleGroups.count else { return nil }
        return muscleGroups[index + 1]
    }

    /// On a group's list: "Next: Abs" to go on to the next chosen group, or (on the last one) the
    /// button that finishes with everything picked.
    @ViewBuilder
    private func bottomButton(in group: MuscleGroup) -> some View {
        if let next = nextGroup(after: group) {
            Button {
                withAnimation(.snappy) { openGroup = next }
            } label: {
                BigButtonLabel(title: "Next: \(next.title)", color: .black)
            }
            .buttonStyle(SolidWhiteButtonStyle())
            .padding()
            .background(Theme.background)
        } else {
            addButton
        }
    }

    private var addButton: some View {
        Button {
            onNext(selectedIDs.compactMap { ExerciseLibrary.exercise(id: $0) })
        } label: {
            BigButtonLabel(title: selectedIDs.isEmpty
                           ? "Select exercises"
                           : "\(buttonTitle) (\(selectedIDs.count) selected)", color: .black)
        }
        .buttonStyle(SolidWhiteButtonStyle())
        .disabled(selectedIDs.isEmpty)
        .padding()
        .background(Theme.background)
    }
}

/// One muscle group's exercises, with a search box. Tap the circle to pick; tap the name for details.
private struct ExerciseChoiceList: View {
    let group: MuscleGroup
    @Binding var selectedIDs: [String]
    /// An exercise's page, opened on top of this list (so Back comes back here, not to the groups).
    @State private var detail: LibraryExercise?

    @EnvironmentObject private var store: WorkoutLogStore
    @State private var search = ""

    var body: some View {
        let ranked = ExerciseLibrary.ranked(ExerciseLibrary.exercises(in: group), store: store)
        let matches = search.trimmingCharacters(in: .whitespaces).isEmpty ? ranked : ExerciseLibrary.search(search, in: ranked)
        let sections = Self.sections(matches, in: group)
        List {
            Group {
                if matches.isEmpty {
                    Section {
                        Text("No \(group.title.lowercased()) exercises match “\(search)”")
                            .appFont(.subheadline)
                    }
                }
                ForEach(sections, id: \.title) { section in
                    Section {
                        ForEach(section.exercises) { exercise in
                            ExerciseChoiceRow(exercise: exercise, showsGroup: false, selectedIDs: $selectedIDs) {
                                detail = exercise
                            }
                        }
                    } header: {
                        if let title = section.title {
                            Text(title)
                                .font(.custom(AppFont.main, size: 26, relativeTo: .title2))
                                .foregroundStyle(Theme.mainText)
                                .textCase(nil)
                                .padding(.top, 6)
                        }
                    } footer: {
                        if section.title == sections.last?.title {
                            Text("Tap the circle to add an exercise. Tap its name to see how to do it and your history.")
                                .appFont(.footnote)
                        }
                    }
                }
            }
            .listRowBackground(Theme.panel)
        }
        .themedList()
        .searchable(text: $search, prompt: "Search \(group.title.lowercased())")
        .navigationDestination(item: $detail) { exercise in
            ExerciseDetailView(exercise: exercise)
        }
    }
}

extension ExerciseChoiceList {
    /// The leg muscles in the order their sections appear.
    static let legMuscleOrder: [Muscle] = [.quads, .hamstrings, .glutes, .calves, .adductors, .abductors]

    /// Legs are split into a section per muscle (quads, hamstrings…), each keeping the ranked
    /// order (preference lifts first, then most done, then A–Z). Other groups are one list.
    static func sections(_ exercises: [LibraryExercise], in group: MuscleGroup) -> [(title: String?, exercises: [LibraryExercise])] {
        guard group == .legs else { return exercises.isEmpty ? [] : [(nil, exercises)] }
        let muscles = legMuscleOrder + Muscle.allCases.filter { !legMuscleOrder.contains($0) }
        return muscles.compactMap { muscle in
            let matching = exercises.filter { $0.primaryMuscle == muscle }
            guard !matching.isEmpty else { return nil }
            let title = switch muscle {
            case .adductors: "Adductors (inner thighs)"
            case .abductors: "Abductors (outer hips)"
            default: muscle.title
            }
            return (title, matching)
        }
    }
}

/// A pickable exercise: name and equipment, and a circle showing whether it's picked.
/// Tapping the left half of the row opens its details; tapping the right half picks it.
private struct ExerciseChoiceRow: View {
    let exercise: LibraryExercise
    let showsGroup: Bool
    @Binding var selectedIDs: [String]
    let onShowDetail: () -> Void

    var body: some View {
        let isSelected = selectedIDs.contains(exercise.id)
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name)
                Text(subtitle)
                    .appFont(.caption)
            }
            Spacer(minLength: 0)
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(isSelected ? Color.black : Theme.mainText)
                .frame(width: 44, height: 44)
        }
        .overlay {
            HStack(spacing: 0) {
                Button(action: onShowDetail) {
                    Color.clear.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(exercise.name), \(subtitle)")
                .accessibilityHint("Shows how to do it and your history")

                Button(action: toggle) {
                    Color.clear.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isSelected ? "Remove \(exercise.name)" : "Add \(exercise.name)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: isSelected)
    }

    private func toggle() {
        withAnimation(.snappy(duration: 0.2)) {
            if let index = selectedIDs.firstIndex(of: exercise.id) {
                selectedIDs.remove(at: index)
            } else {
                selectedIDs.append(exercise.id)
            }
        }
    }

    private var subtitle: String {
        if showsGroup { return "\(exercise.muscleGroup.title) · \(exercise.equipmentSummary)" }
        return exercise.muscleGroup == .legs
            ? "\(exercise.primaryMuscle.title) · \(exercise.equipmentSummary)"
            : exercise.equipmentSummary
    }
}

#Preview {
    NavigationStack {
        ExercisePickerView { _ in }
    }
}
