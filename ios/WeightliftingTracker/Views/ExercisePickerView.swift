import SwiftUI

/// Step 1 of "Create my own workout": pick any number of exercises from the library.
struct ExercisePickerView: View {
    var buttonTitle = "Next"
    let onNext: ([LibraryExercise]) -> Void

    /// Selected exercise IDs, in the order they were picked.
    @State private var selectedIDs: [String] = []
    @State private var search = ""
    @State private var muscleFilter: Muscle?

    private var groups: [Muscle] {
        muscleFilter.map { [$0] } ?? Muscle.majorGroups
    }

    var body: some View {
        List {
            Group {
            ForEach(groups) { muscle in
                let matches = ExerciseLibrary.exercises(for: muscle).filter { $0.matches(search) }
                if !matches.isEmpty {
                    Section(muscle.title) {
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
                        Text("All muscles").tag(Muscle?.none)
                        ForEach(Muscle.majorGroups) { muscle in
                            Text(muscle.title).tag(Optional(muscle))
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
        .hidesTabBar()
    }

    private func row(for exercise: LibraryExercise) -> some View {
        let isSelected = selectedIDs.contains(exercise.id)
        return Button {
            if let index = selectedIDs.firstIndex(of: exercise.id) {
                selectedIDs.remove(at: index)
            } else {
                selectedIDs.append(exercise.id)
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name)
                    Text(exercise.equipmentSummary)
                        .appFont(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.red : Color.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    NavigationStack {
        ExercisePickerView { _ in }
    }
}
