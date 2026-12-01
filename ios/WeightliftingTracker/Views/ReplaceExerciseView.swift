import SwiftUI

/// "Change" on an exercise in workout setup: other exercises for the same muscle group, the most
/// similar first (same main muscle and kind of lift, then same main muscle), then the rest of the
/// group, each ranked like the other lists (preference lifts, most done, A to Z). Exercises already
/// in the workout and ones on the never list are left out. Tick one to swap it in.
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
        let sameMuscle = ranked.filter { $0.primaryMuscle == original?.primaryMuscle }
        let similar = sameMuscle.filter { $0.role == original?.role } + sameMuscle.filter { $0.role != original?.role }
        let rest = ranked.filter { $0.primaryMuscle != original?.primaryMuscle }
        List {
            Group {
                Section {
                    Text("Instead of \(current). Tick one to swap it in; you'll go straight back.")
                        .appFont(.subheadline)
                }
                if let original, !similar.isEmpty {
                    Section {
                        ForEach(similar) { row($0) }
                    } header: {
                        Text("Similar: \(original.primaryMuscle.title)")
                    }
                }
                if let original, !rest.isEmpty {
                    Section {
                        ForEach(rest) { row($0) }
                    } header: {
                        Text("More \(original.muscleGroup.title.lowercased())")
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
                        Text(exercise.equipmentSummary)
                            .appFont(.caption)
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
