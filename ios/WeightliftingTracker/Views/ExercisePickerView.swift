import SwiftUI

/// Pick any number of exercises from the library (step 2 of "Create my own workout",
/// and "Add exercises"). Tap the circle to add an exercise; tap its name for details.
struct ExercisePickerView: View {
    /// The muscle groups to show.
    var muscleGroups: [MuscleGroup] = MuscleGroup.allCases
    var buttonTitle = "Next"
    let onNext: ([LibraryExercise]) -> Void

    /// Selected exercise IDs, in the order they were picked.
    @State private var selectedIDs: [String] = []
    @State private var search = ""
    @State private var muscleFilter: MuscleGroup?
    @State private var detail: LibraryExercise?

    private var shownGroups: [MuscleGroup] {
        muscleFilter.map { [$0] } ?? muscleGroups
    }

    var body: some View {
        List {
            Group {
            Text("Tap the circle to add an exercise. Tap its name to see how to do it and your history.")
                .appFont(.subheadline)
            ForEach(shownGroups) { group in
                let matches = ExerciseLibrary.exercises(in: group).filter { $0.matches(search) }
                if !matches.isEmpty {
                    Section(group.title) {
                        ForEach(matches) { exercise in
                            row(for: exercise)
                        }
                    }
                }
            }
                    }
            .listRowBackground(Theme.panel)
        }
        .themedList()
        .searchable(text: $search, prompt: "Search exercises")
        .appFont(.body)
        .navigationTitle("Choose exercises")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Picker("Muscle group", selection: $muscleFilter) {
                        Text("All muscle groups").tag(MuscleGroup?.none)
                        ForEach(muscleGroups) { group in
                            Text(group.title).tag(Optional(group))
                        }
                    }
                } label: {
                    Label("Filter", systemImage: muscleFilter == nil
                          ? "line.3.horizontal.decrease.circle"
                          : "line.3.horizontal.decrease.circle.fill")
                }
                .tint(.white)
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                onNext(selectedIDs.compactMap(ExerciseLibrary.exercise(id:)))
            } label: {
                BigButtonLabel(title: selectedIDs.isEmpty
                               ? "Select exercises"
                               : "\(buttonTitle) (\(selectedIDs.count) selected)")
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .disabled(selectedIDs.isEmpty)
            .padding()
            .background(Theme.background)
        }
        .navigationDestination(item: $detail) { exercise in
            ExerciseDetailView(exercise: exercise)
        }
        .hidesTabBar()
    }

    private func row(for exercise: LibraryExercise) -> some View {
        let isSelected = selectedIDs.contains(exercise.id)
        return HStack(spacing: 12) {
            Button {
                detail = exercise
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(exercise.name)
                        Text(exercise.muscleGroup == .legs
                             ? "\(exercise.primaryMuscle.title) · \(exercise.equipmentSummary)"
                             : exercise.equipmentSummary)
                            .appFont(.caption)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows how to do it and your history")

            Button {
                if let index = selectedIDs.firstIndex(of: exercise.id) {
                    selectedIDs.remove(at: index)
                } else {
                    selectedIDs.append(exercise.id)
                }
            } label: {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isSelected ? Color.red : Theme.mainText)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isSelected ? "Remove \(exercise.name)" : "Add \(exercise.name)")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }
}

#Preview {
    NavigationStack {
        ExercisePickerView { _ in }
    }
}
