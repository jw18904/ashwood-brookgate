import Foundation

/// Exercises to do instead of one whose machine (or bar, cable stack, pull-up bar…) is taken,
/// and variations to try when a lift has stalled.
enum ExerciseSwap {
    /// Equipment that's never the thing that's "taken" on its own.
    private static let alwaysAround: Set<Equipment> = [.bench, .plate]

    /// Movement words, so a fly is swapped for a fly and a row for a row where possible.
    private static let movements = ["Fly", "Crossover", "Press", "Row", "Curl", "Raise", "Extension", "Pushdown",
                                    "Kickback", "Squat", "Lunge", "Pulldown", "Pull-Up", "Chin-Up", "Deadlift",
                                    "Hip Thrust", "Bridge", "Crunch", "Dip", "Pullover", "Shrug", "Skull Crusher"]

    /// Equipment words at the start of a name, so "Machine Lat Pulldown" and "Lat Pulldown",
    /// or "Dumbbell Bench Press" and "Barbell Bench Press", count as the same lift.
    private static let equipmentWords = ["Smith Machine ", "Resistance Band ", "Plate-Loaded ", "Barbell ",
                                         "Dumbbell ", "Kettlebell ", "EZ-Bar ", "Cable ", "Machine ", "Landmine ", " Machine"]

    private static func core(_ name: String) -> String {
        equipmentWords.reduce(name) { $0.replacingOccurrences(of: $1, with: "") }
    }

    /// Whether an exercise uses kit that could be taken (bodyweight moves can't be).
    static func canSwap(_ name: String) -> Bool {
        guard !StretchLibrary.isStretch(name), !CardioLibrary.isCardio(name),
              let exercise = ExerciseLibrary.exercise(named: name) else { return false }
        return !Set(exercise.equipment).subtracting(alwaysAround).isEmpty
    }

    /// The equipment that's busy, e.g. "Cable Machine" (nil for bodyweight).
    static func busyEquipment(for name: String) -> String? {
        guard let exercise = ExerciseLibrary.exercise(named: name) else { return nil }
        let busy = exercise.equipment.filter { !alwaysAround.contains($0) }
        return busy.isEmpty ? nil : busy.map(\.title).joined(separator: " or ")
    }

    /// Up to `limit` exercises for the same main muscle that don't need the busy equipment and
    /// aren't already in the workout: the same kind of movement first (a fly for a fly), then
    /// the same kind of lift, shared secondary muscles, and ones the user has done before.
    @MainActor
    static func alternatives(for name: String, avoiding planNames: [String] = [],
                             store: WorkoutLogStore?, limit: Int = 3) -> [LibraryExercise] {
        guard canSwap(name), let original = ExerciseLibrary.exercise(named: name) else { return [] }
        let busy = Set(original.equipment).subtracting(alwaysAround)
        let skip = Set(planNames).union([name])
        let originalMoves = movements.filter { original.name.contains($0) }
        let originalCore = core(original.name)

        func sameMovement(_ candidate: LibraryExercise) -> Bool {
            if originalMoves.contains(where: { candidate.name.contains($0) }) { return true }
            // Some movements go by different names: a crossover is a fly, a pull-up a pulldown.
            let families = [["Fly", "Crossover", "Pec Deck"], ["Pulldown", "Pull-Up", "Chin-Up"]]
            return families.contains { family in
                family.contains(where: original.name.contains) && family.contains(where: candidate.name.contains)
            }
        }

        func score(_ candidate: LibraryExercise) -> Int {
            var score = 0
            if sameMovement(candidate) { score += 4 }
            if core(candidate.name) == originalCore { score += 3 }   // the same lift on other kit
            if candidate.role == original.role { score += 3 }
            score += Set(candidate.secondaryMuscles).intersection(original.secondaryMuscles).count
            if let store, !store.entries(for: candidate.name).isEmpty { score += 2 }
            // In a gym, bodyweight-only, band and jump moves are a last resort.
            if Set(candidate.equipment).subtracting(alwaysAround).isEmpty
                || candidate.equipment.contains(.resistanceBand) { score -= 5 }
            return score
        }

        let candidates = ExerciseLibrary.exercises(in: original.muscleGroup).filter {
            $0.primaryMuscle == original.primaryMuscle && !skip.contains($0.name)
                && $0.isTimed == original.isTimed && busy.isDisjoint(with: $0.equipment)
        }
        return candidates.enumerated()
            .sorted { (score($0.element), -$0.offset) > (score($1.element), -$1.offset) }
            .prefix(limit)
            .map(\.element)
    }
}
