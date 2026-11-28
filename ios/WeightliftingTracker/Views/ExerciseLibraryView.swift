import SwiftUI

/// The Exercises tab: browse the library by muscle group, or search it.
struct ExerciseLibraryView: View {
    @State private var search = ""

    var body: some View {
        NavigationStack {
            List {
                if search.trimmingCharacters(in: .whitespaces).isEmpty {
                    Section {
                        ForEach(Muscle.majorGroups) { muscle in
                            NavigationLink(value: muscle) {
                                LabeledContent(muscle.title,
                                               value: "\(ExerciseLibrary.exercises(for: muscle).count)")
                            }
                        }
                    } footer: {
                        Text("\(ExerciseLibrary.all.count) exercises")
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
            .searchable(text: $search, prompt: "Search name, muscle or equipment")
            .navigationTitle("Exercises")
            .navigationDestination(for: Muscle.self) { muscle in
                MuscleExercisesView(muscle: muscle)
            }
            .navigationDestination(for: LibraryExercise.self) { exercise in
                ExerciseDetailView(exercise: exercise)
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
        }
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
                .font(.caslon(.caption))
                .foregroundStyle(.secondary)
        }
    }
}

struct ExerciseDetailView: View {
    let exercise: LibraryExercise

    var body: some View {
        List {
            Section("How to do it") {
                Text(exercise.instructions)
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
        .navigationTitle(exercise.name)
    }
}

#Preview {
    ExerciseLibraryView()
}
