import Foundation
import SwiftData

/// One completed exercise, stored in the on-device SwiftData database.
@Model
final class ExerciseLog {
    var exerciseName: String = ""
    var workoutTypeRaw: String = WorkoutType.push.rawValue
    var reps: Int = 0
    var weightKg: Double?
    var date: Date = Date()

    init(exerciseName: String, workoutType: WorkoutType, reps: Int, weightKg: Double? = nil, date: Date = Date()) {
        self.exerciseName = exerciseName
        self.workoutTypeRaw = workoutType.rawValue
        self.reps = reps
        self.weightKg = weightKg
        self.date = date
    }

    var workoutType: WorkoutType {
        WorkoutType(rawValue: workoutTypeRaw) ?? .push
    }

    var displayText: String {
        Exercise(name: exerciseName, reps: reps, weightKg: weightKg).displayText
    }
}
