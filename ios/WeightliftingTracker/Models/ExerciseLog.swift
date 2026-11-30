import Foundation
import SwiftData

/// One completed set (or, from older versions, one logged exercise),
/// stored in the on-device SwiftData database.
@Model
final class ExerciseLog {
    /// Value of `workoutTypeRaw` for sets logged in a workout session.
    static let customWorkoutRaw = "custom"

    var exerciseName: String = ""
    /// A `WorkoutType` raw value ("push", "pull", "legs") from older versions, or `customWorkoutRaw`.
    var workoutTypeRaw: String = WorkoutType.push.rawValue
    var reps: Int = 0
    var weightKg: Double?
    var date: Date = Date()
    /// The workout this set belongs to (nil for entries logged before sessions existed).
    var session: WorkoutSession?
    /// 1-based set number within the session's exercise (0 for older entries).
    var setNumber: Int = 0
    /// How the exercise felt, 1 (easy) to 5 (max effort); saved on its last set in a workout.
    var feel: Int?

    init(exerciseName: String, workoutTypeRaw: String, reps: Int, weightKg: Double? = nil,
         date: Date = Date(), setNumber: Int = 0) {
        self.exerciseName = exerciseName
        self.workoutTypeRaw = workoutTypeRaw
        self.reps = reps
        self.weightKg = weightKg
        self.date = date
        self.setNumber = setNumber
    }

    /// The workout's name, or "Push", "Pull", "Legs" for older entries.
    var workoutLabel: String {
        session?.name ?? WorkoutType(rawValue: workoutTypeRaw)?.title ?? "Custom workout"
    }

    /// Timed exercises (planks, carries) store seconds in `reps`.
    var isTimed: Bool { ExerciseLibrary.exercise(named: exerciseName)?.isTimed ?? false }

    var displayText: String {
        isTimed ? "\(exerciseName) · \(setSummary)"
            : Exercise(name: exerciseName, reps: reps, weightKg: weightKg).displayText
    }

    var setSummary: String { SetFormat.summary(reps: reps, weightKg: weightKg, timed: isTimed) }

    /// Not meaningful for timed sets, which are compared by time held instead.
    var estimatedOneRepMax: Double? {
        guard !isTimed, let weightKg, weightKg > 0 else { return nil }
        return SetFormat.estimatedOneRepMax(reps: reps, weightKg: weightKg)
    }
}
