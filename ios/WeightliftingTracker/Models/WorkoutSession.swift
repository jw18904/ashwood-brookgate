import Foundation
import SwiftData

/// One workout: its plan, when it started and finished, and the sets logged in it.
/// A session with no `finishedAt` is in progress and can be resumed.
@Model
final class WorkoutSession {
    var name: String = ""
    var startedAt: Date = Date()
    var finishedAt: Date?
    /// Milo's diary entry, written when the workout is finished.
    var diary: String?
    var plan: [PlanItem] = []

    @Relationship(deleteRule: .cascade, inverse: \ExerciseLog.session)
    var sets: [ExerciseLog]? = []

    init(name: String, plan: [PlanItem], startedAt: Date = Date()) {
        self.name = name
        self.plan = plan
        self.startedAt = startedAt
    }

    var isActive: Bool { finishedAt == nil }

    var loggedSets: [ExerciseLog] {
        (sets ?? []).sorted { $0.date < $1.date }
    }

    func sets(for exerciseName: String) -> [ExerciseLog] {
        (sets ?? []).filter { $0.exerciseName == exerciseName }.sorted { $0.setNumber < $1.setNumber }
    }

    /// Exercise names with logged sets, in plan order, then any others.
    var loggedExerciseNames: [String] {
        let logged = Set(loggedSets.map(\.exerciseName))
        var names = plan.map(\.exerciseName).filter { logged.contains($0) }
        for name in loggedSets.map(\.exerciseName) where !names.contains(name) {
            names.append(name)
        }
        return names
    }

    var duration: TimeInterval {
        (finishedAt ?? Date()).timeIntervalSince(startedAt)
    }

    var plannedSetCount: Int { plan.reduce(0) { $0 + $1.sets } }

    /// "45 min · 12 sets · 3,240kg"
    var statsSummary: String {
        let logged = loggedSets
        var parts = [SetFormat.duration(duration), "\(logged.count) \(logged.count == 1 ? "set" : "sets")"]
        let volume = logged.volumeKg
        if volume > 0 { parts.append(SetFormat.kg(volume)) }
        return parts.joined(separator: " · ")
    }
}
