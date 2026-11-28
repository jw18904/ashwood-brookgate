import Foundation

/// One exercise in a user-built workout, with the sets, reps and weight they chose.
struct PlannedExercise: Identifiable, Hashable {
    let id = UUID()
    let exercise: LibraryExercise
    let sets: Int
    let reps: Int
    /// nil means bodyweight / no added weight.
    let weightKg: Double?

    var setSummary: String {
        let repsText = "\(reps) reps"
        guard let weightKg else { return repsText }
        return "\(repsText) × \(Exercise.formatKg(weightKg))"
    }
}

/// A workout the user put together with "Create my own workout".
struct CustomWorkout: Identifiable, Hashable {
    let id = UUID()
    let exercises: [PlannedExercise]
}
