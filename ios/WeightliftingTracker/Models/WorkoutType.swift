import Foundation

enum WorkoutType: String, CaseIterable, Identifiable, Codable, Hashable {
    case push, pull, legs

    var id: String { rawValue }

    var title: String {
        switch self {
        case .push: return "Push"
        case .pull: return "Pull"
        case .legs: return "Legs"
        }
    }

    var exercises: [Exercise] {
        switch self {
        case .push:
            return [
                Exercise(name: "Press Ups", reps: 10),
                Exercise(name: "Tricep Dips", reps: 10),
                Exercise(name: "Incline Bench Press", reps: 10, weightKg: 40)
            ]
        case .pull:
            return [
                Exercise(name: "Pull Ups", reps: 5),
                Exercise(name: "Low Rows", reps: 10)
            ]
        case .legs:
            return [
                Exercise(name: "Machine Press", reps: 10)
            ]
        }
    }
}
