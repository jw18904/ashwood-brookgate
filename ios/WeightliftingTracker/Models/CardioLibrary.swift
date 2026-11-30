import Foundation

/// Cardio machines for the optional cardio block (before or after lifting). Like the cool-down
/// stretches, they're kept out of the main library so they never appear in generated workouts
/// or the exercise picker, but `ExerciseLibrary.exercise(named:)` finds them, so they log as
/// timed sets (seconds in `reps`) and get charts and records.
enum CardioLibrary {
    static let defaultMinutes = 20
    static let minuteRange = 1...180

    static let all: [LibraryExercise] = [
        machine("Treadmill", .legs, .quads, [.hamstrings, .glutes, .calves],
                "Run or walk at a steady pace. Stand tall, land under your hips and avoid holding the rails."),
        machine("Incline Treadmill Walk", .legs, .glutes, [.hamstrings, .calves, .quads],
                "Walk briskly on a steep incline (around 8–12%). Keep your hands off the rails so your legs do the work."),
        machine("Exercise Bike", .legs, .quads, [.hamstrings, .glutes, .calves],
                "Set the saddle so your knee is slightly bent at the bottom of each pedal stroke, then ride at a steady effort."),
        machine("Air Bike", .legs, .quads, [.shoulders, .chest, .back, .glutes],
                "Push and pull the handles while you pedal. The harder you go, the more the fan resists, so pace yourself."),
        machine("Rowing Machine", .back, .back, [.quads, .hamstrings, .glutes, .biceps, .core],
                "Drive with your legs first, then lean back slightly and pull the handle to your lower ribs. Reverse the order on the way back."),
        machine("SkiErg", .back, .back, [.triceps, .core, .shoulders, .glutes],
                "Reach the handles high, then pull them down and back in one motion, hinging at the hips as your arms pass your thighs."),
        machine("Elliptical Cross Trainer", .legs, .quads, [.glutes, .hamstrings, .shoulders, .chest],
                "Keep a smooth, steady stride and push and pull the handles to bring your upper body in."),
        machine("Stair Climber", .legs, .glutes, [.quads, .calves, .hamstrings],
                "Climb at a steady rhythm, standing tall with light hands on the rails, pushing through your whole foot."),
        machine("Jump Rope", .legs, .calves, [.shoulders, .forearms, .quads],
                "Stay on the balls of your feet with small, quick jumps, turning the rope from your wrists, not your shoulders."),
    ]

    private static let byName = Dictionary(uniqueKeysWithValues: all.map { ($0.name, $0) })
    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    static func machine(named name: String) -> LibraryExercise? { byName[name] }
    static func machine(id: String) -> LibraryExercise? { byID[id] }
    static func isCardio(_ name: String) -> Bool { byName[name] != nil }

    /// One timed set of the chosen machine for the chosen minutes.
    static func planItem(for machine: LibraryExercise, minutes: Int) -> PlanItem {
        PlanItem(exerciseName: machine.name, sets: 1, reps: max(1, minutes) * 60, weightKg: nil)
    }

    private static func machine(_ name: String, _ group: MuscleGroup, _ primary: Muscle, _ secondary: [Muscle],
                                _ instructions: String) -> LibraryExercise {
        LibraryExercise(
            id: "cardio-" + name.lowercased().filter { $0.isLetter || $0 == " " }.replacingOccurrences(of: " ", with: "-"),
            name: name, muscleGroup: group, primaryMuscle: primary, secondaryMuscles: secondary,
            equipment: [], kits: [.fullGym], durationSeconds: defaultMinutes * 60, instructions: instructions)
    }
}

/// Where the cardio block goes in a workout.
enum CardioPlacement: String, CaseIterable, Identifiable {
    case before, after

    var id: String { rawValue }
    var title: String { self == .before ? "Before lifting" : "After lifting" }
    var detail: String { self == .before ? "As a warm-up" : "To finish (before the cool-down)" }
}
