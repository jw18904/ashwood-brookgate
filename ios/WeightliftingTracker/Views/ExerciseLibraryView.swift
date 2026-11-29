import SwiftUI

/// The Exercises tab: browse the library by muscle group, or search it.
struct ExerciseLibraryView: View {
    @EnvironmentObject private var store: WorkoutLogStore
    @State private var search = ""

    var body: some View {
        NavigationStack {
            List {
                Group {
                if search.trimmingCharacters(in: .whitespaces).isEmpty {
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
                        ForEach(Muscle.majorGroups) { muscle in
                            NavigationLink(value: muscle) {
                                LabeledContent(muscle.title,
                                               value: "\(ExerciseLibrary.exercises(for: muscle).count)")
                            }
                        }
                    }
                } else {
                    let results = ExerciseLibrary.all.filter { $0.matches(search) }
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
            .searchable(text: $search, prompt: "Search name, muscle or equipment")
            .navigationTitle("Exercises")
            .navigationDestination(for: Muscle.self) { muscle in
                MuscleExercisesView(muscle: muscle)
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
    let muscle: Muscle

    var body: some View {
        List(ExerciseLibrary.exercises(for: muscle)) { exercise in
            NavigationLink(value: exercise) {
                LibraryExerciseRow(exercise: exercise, showsMuscle: false)
            }
            .listRowBackground(Theme.panel)
        }
        .themedList()
        .navigationTitle(muscle.title)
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

struct ExerciseDetailView: View {
    let exercise: LibraryExercise

    var body: some View {
        List {
            Group {
            Section("How to do it") {
                Text(exercise.instructions)
            }
            Section("Your progress") {
                NavigationLink(value: ExerciseProgressRoute(exerciseName: exercise.name)) {
                    Label("Records & progress chart", systemImage: "chart.line.uptrend.xyaxis")
                }
                .tint(.white)
            }
            Section("Primary muscle") {
                Text(exercise.primaryMuscle.title)
            }
            Section("Secondary muscles") {
                if exercise.secondaryMuscles.isEmpty {
                    Text("None").foregroundStyle(.secondary)
                } else {
                    Text(exercise.secondaryMuscles.map(\.title).joined(separator: ", "))
                }
            }
            Section("Equipment") {
                Text(exercise.equipment.map(\.title).joined(separator: ", "))
            }
                    }
            .listRowBackground(Theme.panel)
        }
        .themedList()
        .navigationTitle(exercise.name)
    }
}

#Preview {
    ExerciseLibraryView()
        .environmentObject(WorkoutLogStore())
}
