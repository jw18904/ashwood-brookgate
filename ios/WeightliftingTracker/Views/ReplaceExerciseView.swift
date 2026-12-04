import SwiftUI

/// "Change" on an exercise (workout setup, Milo's plan): the other exercises for the same muscle
/// group in one list, preference lifts first, then the most reps logged, then A to Z. Exercises
/// already in the workout and ones on the never list are left out. Tick one to swap it in.
struct ReplaceExerciseView: View {
    let current: String
    let exclude: Set<String>
    let onPick: (LibraryExercise) -> Void

    @EnvironmentObject private var store: WorkoutLogStore
    @State private var picked: String?
    @State private var detail: LibraryExercise?

    var body: some View {
        let original = ExerciseLibrary.exercise(named: current)
        let never = ExercisePreferences.neverIDs
        let pool = original.map { exercise in
            ExerciseLibrary.exercises(in: exercise.muscleGroup)
                .filter { !exclude.contains($0.name) && !never.contains($0.id) }
        } ?? []
        let ranked = ExerciseLibrary.ranked(pool, store: store)
        List {
            Group {
                Section {
                    Text("Instead of \(current). Tick one to swap it in; you'll go straight back.")
                        .appFont(.subheadline)
                }
                if let original, !ranked.isEmpty {
                    Section {
                        ForEach(ranked) { row($0) }
                    } header: {
                        Text("\(original.muscleGroup.title) exercises")
                    }
                }
            }
            .listRowBackground(Theme.panel)
        }
        .themedList()
        .navigationTitle("Change exercise")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .navigationDestination(item: $detail) { exercise in
            ExerciseDetailView(exercise: exercise)
        }
        .sensoryFeedback(.selection, trigger: picked)
    }

    private func row(_ exercise: LibraryExercise) -> some View {
        let isPicked = picked == exercise.name
        return HStack(spacing: 12) {
            Button {
                pick(exercise)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: isPicked ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(isPicked ? Color.black : Color.white)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(exercise.name)
                    }
                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Swap in \(exercise.name)")

            Button {
                detail = exercise
            } label: {
                Image(systemName: "info.circle")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.mainText.opacity(0.8))
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("How to do \(exercise.name)")
        }
    }

    private func pick(_ exercise: LibraryExercise) {
        guard picked == nil else { return }
        withAnimation(.snappy) { picked = exercise.name }
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            onPick(exercise)
        }
    }
}
