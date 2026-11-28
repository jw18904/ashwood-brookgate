import SwiftUI

/// Step 3 of "Create my own workout": the workout itself, logging each set as it's done.
struct ActiveWorkoutView: View {
    @EnvironmentObject private var logStore: WorkoutLogStore

    let workout: CustomWorkout
    let onFinish: () -> Void

    /// Logged sets, keyed by planned exercise ID → set numbers.
    @State private var logged: [UUID: Set<Int>] = [:]

    private var totalSets: Int { workout.exercises.reduce(0) { $0 + $1.sets } }
    private var loggedCount: Int { logged.values.reduce(0) { $0 + $1.count } }

    var body: some View {
        List {
            Section {
                ProgressView(value: Double(loggedCount), total: Double(max(totalSets, 1))) {
                    Text("\(loggedCount) of \(totalSets) sets logged")
                        .font(.caslon(.subheadline))
                }
                .tint(.red)
            }

            ForEach(workout.exercises) { item in
                Section {
                    ForEach(1...item.sets, id: \.self) { setNumber in
                        setRow(item: item, setNumber: setNumber)
                    }
                } header: {
                    Text(item.exercise.name)
                        .font(.caslon(.headline))
                        .foregroundStyle(.primary)
                        .textCase(nil)
                }
            }
        }
        .navigationTitle("Your workout")
        .hidesTabBar()
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Finish", action: onFinish)
                    .tint(.red)
            }
        }
    }

    private func setRow(item: PlannedExercise, setNumber: Int) -> some View {
        let isDone = logged[item.id]?.contains(setNumber) ?? false
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Set \(setNumber)")
                Text(item.setSummary)
                    .font(.caslon(.caption))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if isDone {
                Label("Logged", systemImage: "checkmark.circle.fill")
                    .font(.caslon(.subheadline))
                    .foregroundStyle(.green)
            } else {
                Button("Log") {
                    logStore.logSet(of: item)
                    logged[item.id, default: []].insert(setNumber)
                }
                .buttonStyle(.bordered)
                .tint(.red)
            }
        }
    }
}

#Preview {
    let exercises = ExerciseLibrary.all.prefix(2).map {
        PlannedExercise(exercise: $0, sets: 3, reps: 10, weightKg: 40)
    }
    return NavigationStack {
        ActiveWorkoutView(workout: CustomWorkout(exercises: exercises)) {}
            .environmentObject(WorkoutLogStore())
    }
}
