import Foundation

struct LogEntry: Identifiable, Codable {
    let id: UUID
    let exerciseName: String
    let workoutType: WorkoutType
    let date: Date

    init(exerciseName: String, workoutType: WorkoutType, date: Date = Date()) {
        self.id = UUID()
        self.exerciseName = exerciseName
        self.workoutType = workoutType
        self.date = date
    }
}
