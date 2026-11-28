import Foundation

@MainActor
final class WorkoutLogStore: ObservableObject {
    @Published private(set) var logs: [LogEntry] = []

    private let storageKey = "workout_log_entries"

    init() {
        load()
    }

    func log(exerciseName: String, workoutType: WorkoutType) {
        logs.append(LogEntry(exerciseName: exerciseName, workoutType: workoutType))
        save()
    }

    func countLoggedToday(exerciseName: String) -> Int {
        let calendar = Calendar.current
        return logs.filter {
            $0.exerciseName == exerciseName && calendar.isDateInToday($0.date)
        }.count
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(logs) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([LogEntry].self, from: data) else { return }
        logs = decoded
    }
}
