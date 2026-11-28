import Foundation
import SwiftData

/// One completed exercise (or set), stored in the on-device SwiftData database.
@Model
final class ExerciseLog {
    /// Value of `workoutTypeRaw` for sets logged from a "Create my own workout" session.
    static let customWorkoutRaw = "custom"

    var exerciseName: String = ""
    /// A `WorkoutType` raw value ("push", "pull", "legs") or `customWorkoutRaw`.
    var workoutTypeRaw: String = WorkoutType.push.rawValue
    var reps: Int = 0
    var weightKg: Double?
    var date: Date = Date()

    init(exerciseName: String, workoutTypeRaw: String, reps: Int, weightKg: Double? = nil, date: Date = Date()) {
        self.exerciseName = exerciseName
        self.workoutTypeRaw = workoutTypeRaw
        self.reps = reps
        self.weightKg = weightKg
        self.date = date
    }

    /// "Push", "Pull", "Legs" or "Custom workout".
    var workoutLabel: String {
        WorkoutType(rawValue: workoutTypeRaw)?.title ?? "Custom workout"
    }

    var displayText: String {
        Exercise(name: exerciseName, reps: reps, weightKg: weightKg).displayText
    }
}
