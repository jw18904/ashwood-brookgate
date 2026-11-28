import Combine
import Foundation
import SwiftData

@MainActor
final class WorkoutLogStore: ObservableObject {
    @Published private(set) var logs: [ExerciseLog] = []

    private let container: ModelContainer
    private let context: ModelContext

    /// Key the app used before the SwiftData database existed.
    private let legacyStorageKey = "workout_log_entries"

    init(container: ModelContainer) {
        self.container = container
        self.context = container.mainContext
        migrateLegacyLogsIfNeeded()
        reload()
    }

    /// In-memory store for SwiftUI previews.
    convenience init() {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try! ModelContainer(for: ExerciseLog.self, configurations: config)
        self.init(container: container)
    }

    // MARK: - Writing

    func log(exercise: Exercise, workoutType: WorkoutType) {
        context.insert(ExerciseLog(
            exerciseName: exercise.name,
            workoutTypeRaw: workoutType.rawValue,
            reps: exercise.reps,
            weightKg: exercise.weightKg
        ))
        saveAndReload()
    }

    /// Logs one set from a "Create my own workout" session.
    func logSet(of planned: PlannedExercise) {
        context.insert(ExerciseLog(
            exerciseName: planned.exercise.name,
            workoutTypeRaw: ExerciseLog.customWorkoutRaw,
            reps: planned.reps,
            weightKg: planned.weightKg
        ))
        saveAndReload()
    }

    func delete(_ entry: ExerciseLog) {
        context.delete(entry)
        saveAndReload()
    }

    // MARK: - Reading

    func countLoggedToday(exerciseName: String) -> Int {
        let calendar = Calendar.current
        return logs.filter {
            $0.exerciseName == exerciseName && calendar.isDateInToday($0.date)
        }.count
    }

    /// Entries logged on the same calendar day as `day`, earliest first.
    func entries(on day: Date) -> [ExerciseLog] {
        let calendar = Calendar.current
        return logs.filter { calendar.isDate($0.date, inSameDayAs: day) }
    }

    /// Start-of-day dates on which at least one exercise was logged.
    var loggedDays: Set<Date> {
        let calendar = Calendar.current
        return Set(logs.map { calendar.startOfDay(for: $0.date) })
    }

    // MARK: - Persistence

    private func saveAndReload() {
        try? context.save()
        reload()
    }

    private func reload() {
        let descriptor = FetchDescriptor<ExerciseLog>(sortBy: [SortDescriptor(\.date)])
        logs = (try? context.fetch(descriptor)) ?? []
    }

    /// Copies logs saved in UserDefaults by earlier versions into the database, once.
    private func migrateLegacyLogsIfNeeded() {
        let defaults = UserDefaults.standard
        guard let data = defaults.data(forKey: legacyStorageKey) else { return }

        if let legacy = try? JSONDecoder().decode([LogEntry].self, from: data) {
            for entry in legacy {
                let exercise = entry.workoutType.exercises.first { $0.name == entry.exerciseName }
                context.insert(ExerciseLog(
                    exerciseName: entry.exerciseName,
                    workoutTypeRaw: entry.workoutType.rawValue,
                    reps: exercise?.reps ?? 0,
                    weightKg: exercise?.weightKg,
                    date: entry.date
                ))
            }
            guard (try? context.save()) != nil else { return }
        }
        defaults.removeObject(forKey: legacyStorageKey)
    }
}
