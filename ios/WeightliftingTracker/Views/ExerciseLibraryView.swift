import SwiftUI

/// The Exercises tab: browse the library by muscle group, or search it.
struct ExerciseLibraryView: View {
    @EnvironmentObject private var store: WorkoutLogStore
    @State private var search = ""
    /// Whether the search bar is active (so a tap elsewhere can close it, like its ✕).
    @State private var searching = false

    private var hasQuery: Bool { !search.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack {
            List {
                Group {
                if !hasQuery {
                    if !store.loggedExerciseNames.isEmpty {
                        Section {
                            ForEach(store.loggedExerciseNames, id: \.self) { name in
                                NavigationLink(value: ExerciseProgressRoute(exerciseName: name)) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(name)
                                        if let lastTime = store.lastTimeText(for: name) {
                                            Text(lastTime)
                                                .appFont(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                        } header: {
                            Text("Your progress")
                        } footer: {
                            Text("Exercises you've logged, most recent first.")
                                .appFont(.footnote)
                        }
                    }
                    Section("All exercises") {
                        ForEach(MuscleGroup.allCases) { group in
                            NavigationLink(value: group) {
                                LabeledContent(group.title,
                                               value: "\(ExerciseLibrary.exercises(in: group).count)")
                            }
                        }
                    }
                } else {
                    let results = ExerciseLibrary.search(search, in: ExerciseLibrary.all)
                    if results.isEmpty {
                        Text("No exercises match “\(search)”")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(results) { exercise in
                        NavigationLink(value: exercise) {
                            LibraryExerciseRow(exercise: exercise, showsMuscle: true)
                        }
                    }
                }
                            }
                .listRowBackground(Theme.panel)
            }
            .themedList()
            .overlay {
                // Search bar open but nothing typed yet: tapping anywhere else closes it.
                if searching && !hasQuery {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { searching = false }
                        .accessibilityHidden(true)
                }
            }
            .searchable(text: $search, isPresented: $searching, prompt: "Search name, muscle or equipment")
            .navigationTitle("Exercises")
            .navigationDestination(for: MuscleGroup.self) { group in
                MuscleExercisesView(group: group)
            }
            .navigationDestination(for: LibraryExercise.self) { exercise in
                ExerciseDetailView(exercise: exercise)
            }
            .navigationDestination(for: ExerciseProgressRoute.self) { route in
                ExerciseProgressView(exerciseName: route.exerciseName)
            }
        }
    }
}

struct MuscleExercisesView: View {
    let group: MuscleGroup

    var body: some View {
        List(ExerciseLibrary.exercises(in: group)) { exercise in
            NavigationLink(value: exercise) {
                LibraryExerciseRow(exercise: exercise, showsMuscle: group == .legs)
            }
            .listRowBackground(Theme.panel)
        }
        .themedList()
        .navigationTitle(group.title)
    }
}

struct LibraryExerciseRow: View {
    let exercise: LibraryExercise
    let showsMuscle: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(exercise.name)
            Text(showsMuscle
                 ? "\(exercise.primaryMuscle.title) · \(exercise.equipmentSummary)"
                 : exercise.equipmentSummary)
                .appFont(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// An exercise's landing page: name, muscle map, muscles worked, instructions,
/// equipment, and your records, chart and history.
struct ExerciseDetailView: View {
    let exercise: LibraryExercise
    /// Progress chart and records first (the default everywhere); false puts the muscle map first.
    var chartFirst = true

    private func highlight(_ muscle: Muscle) -> MuscleHighlight {
        if muscle == exercise.primaryMuscle { return .primary }
        return exercise.secondaryMuscles.contains(muscle) ? .secondary : .none
    }

    private var secondaryText: String {
        exercise.secondaryMuscles.isEmpty ? "None" : exercise.secondaryMuscles.map(\.title).joined(separator: ", ")
    }

    var body: some View {
        List {
            if chartFirst {
                Group {
                    ExerciseHistorySections(exerciseName: exercise.name, chartFirst: true)
                }
                .listRowBackground(Theme.panel)
            }

            Section {
                VStack(spacing: 16) {
                    Text(exercise.name)
                        .appFont(.largeTitle)
                        .multilineTextAlignment(.center)
                    MiloMuscleMap(highlight: highlight)
                        .frame(maxWidth: 340)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Muscle map. Primary: \(exercise.primaryMuscle.title). Secondary: \(secondaryText).")
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
            .listRowBackground(Color.clear)

            Group {
                Section("Muscles worked") {
                    muscleRow(color: MiloMuscleMap.primaryColor, title: "Primary", value: exercise.primaryMuscle.title)
                    muscleRow(color: MiloMuscleMap.secondaryColor, title: "Secondary", value: secondaryText)
                }
                Section("How to do it") {
                    Text(exercise.instructions)
                }
                Section("Equipment") {
                    Text(exercise.equipment.isEmpty ? "None (bodyweight)"
                         : exercise.equipment.map(\.title).joined(separator: ", "))
                    Text("Works with: " + exercise.kits.map(\.title).joined(separator: ", "))
                        .appFont(.subheadline)
                }
                if !chartFirst {
                    ExerciseHistorySections(exerciseName: exercise.name)
                }
            }
            .listRowBackground(Theme.panel)
        }
        .themedList()
        .navigationTitle(exercise.name)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func muscleRow(color: Color, title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle()
                .fill(color)
                .frame(width: 12, height: 12)
                .accessibilityHidden(true)
            Text(title)
            Spacer()
            Text(value)
                .multilineTextAlignment(.trailing)
        }
    }
}

#Preview {
    ExerciseLibraryView()
        .environmentObject(WorkoutLogStore())
}
