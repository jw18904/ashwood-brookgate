import Foundation

/// Twenty static-hold stretches for the cool-down. They're kept apart from the main
/// exercise library (so they never turn up in generated workouts or the exercise picker),
/// but `ExerciseLibrary.exercise(named:)` finds them, so they log and chart like holds.
enum StretchLibrary {
    /// Default hold for every stretch.
    static let holdSeconds = 30
    /// Stretches in a cool-down.
    static let cooldownCount = 5

    static let all: [LibraryExercise] = [
        stretch("Cross-Body Shoulder Stretch", .shoulders, .shoulders, [.traps], kits: [.nothing],
                "Bring one arm straight across your chest and hug it in with the other forearm just above the elbow. Keep the shoulder down, away from your ear. One set per side."),
        stretch("Doorway Chest Stretch", .chest, .chest, [.shoulders, .biceps], kits: [.nothing],
                "Rest your forearms on either side of a doorway, elbows at shoulder height, then step one foot through until you feel the stretch across your chest. Keep your ribs down."),
        stretch("Behind-the-Back Chest Opener", .chest, .chest, [.shoulders, .biceps], kits: [.nothing],
                "Stand tall, clasp your hands behind your lower back and straighten your arms. Gently lift your hands away from you and open your chest without arching your lower back."),
        stretch("Overhead Triceps Stretch", .triceps, .triceps, [.shoulders, .back], kits: [.nothing],
                "Reach one arm overhead, bend the elbow so your hand drops behind your head, and use the other hand to ease the elbow back. One set per side."),
        stretch("Standing Side Stretch", .back, .back, [.core, .triceps], kits: [.nothing],
                "Stand with feet hip-width apart, reach one arm overhead and lean slowly to the opposite side, lengthening from hip to fingertips. One set per side."),
        stretch("Wall Biceps Stretch", .biceps, .biceps, [.chest, .shoulders], kits: [.nothing],
                "Place your palm flat on a wall behind you at shoulder height, thumb up, arm straight. Slowly turn your body away from the wall until you feel it along the front of your arm. One set per side."),
        stretch("Wrist Flexor Stretch", .biceps, .forearms, [.biceps], kits: [.nothing],
                "Hold one arm straight out, palm up. With the other hand, gently pull the fingers down and back toward you. Keep the elbow straight. One set per side."),
        stretch("Child's Pose", .back, .back, [.shoulders, .glutes, .lowerBack], kits: [.nothing],
                "Kneel, sit back on your heels and walk your hands forward until your forehead rests on the floor. Reach long through your arms and let your back relax."),
        stretch("Thread the Needle", .back, .traps, [.shoulders, .back], kits: [.nothing],
                "From hands and knees, slide one arm under your body along the floor, palm up, lowering that shoulder and ear to the mat. One set per side."),
        stretch("Upper Trap Neck Stretch", .back, .traps, [.shoulders], kits: [.nothing],
                "Sit tall, tilt your ear toward one shoulder and rest that hand lightly on your head. Let the opposite shoulder drop. Don't pull. One set per side."),
        stretch("Cobra Stretch", .abs, .core, [.chest, .lowerBack], kits: [.nothing],
                "Lie face down with hands under your shoulders and press up, straightening your arms as far as is comfortable while your hips stay on the floor. Look forward, shoulders down."),
        stretch("Cat Stretch", .back, .lowerBack, [.core, .back], kits: [.nothing],
                "On hands and knees, round your back up toward the ceiling and tuck your chin and tailbone. Hold the arch and breathe into your upper back."),
        stretch("Supine Spinal Twist", .back, .lowerBack, [.glutes, .core, .chest], kits: [.nothing],
                "Lie on your back, bring one knee across your body toward the floor and stretch the opposite arm out to the side. Look toward the outstretched hand. One set per side."),
        stretch("Standing Quad Stretch", .legs, .quads, [.core], kits: [.nothing],
                "Stand on one leg, hold the other foot behind you and draw the heel toward your glutes, knees together and hips tucked. Hold a wall for balance. One set per side."),
        stretch("Kneeling Hip Flexor Stretch", .legs, .quads, [.core, .glutes], kits: [.nothing],
                "Kneel on one knee with the other foot forward. Squeeze the glute of the back leg and shift your hips forward until you feel the front of the hip open. One set per side."),
        stretch("Seated Hamstring Stretch", .legs, .hamstrings, [.lowerBack, .calves], kits: [.nothing],
                "Sit with legs straight out in front of you. Hinge from the hips, keeping your back long, and reach toward your toes until you feel the backs of your legs."),
        stretch("Figure-Four Glute Stretch", .legs, .glutes, [.lowerBack, .hamstrings], kits: [.nothing],
                "Lie on your back, cross one ankle over the opposite knee and pull that thigh toward your chest. One set per side."),
        stretch("Pigeon Pose", .legs, .glutes, [.quads, .lowerBack], kits: [.nothing],
                "From hands and knees, bring one knee forward behind your wrist and stretch the other leg straight back. Square your hips and sink down. One set per side."),
        stretch("Butterfly Stretch", .legs, .adductors, [.glutes, .lowerBack], kits: [.nothing],
                "Sit with the soles of your feet together and let your knees fall open. Hold your feet, sit tall and gently lean forward from the hips."),
        stretch("Wall Calf Stretch", .legs, .calves, [.hamstrings], kits: [.nothing],
                "Hands on a wall, step one foot back with the leg straight and heel down, and bend the front knee until you feel the back calf. One set per side."),
    ]

    private static let byName: [String: LibraryExercise] =
        Dictionary(uniqueKeysWithValues: all.map { ($0.name, $0) })
    private static let byID: [String: LibraryExercise] =
        Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    static func stretch(named name: String) -> LibraryExercise? { byName[name] }
    static func stretch(id: String) -> LibraryExercise? { byID[id] }
    static func isStretch(_ name: String) -> Bool { byName[name] != nil }

    /// Stretches done on one side at a time get two sets (one per side).
    static func isPerSide(_ stretch: LibraryExercise) -> Bool {
        stretch.instructions.contains("One set per side")
    }

    /// The muscle groups a stretch reaches (its group plus its muscles' groups).
    static func groups(of stretch: LibraryExercise) -> Set<MuscleGroup> {
        var groups: Set<MuscleGroup> = [stretch.muscleGroup]
        if let group = stretch.primaryMuscle.group { groups.insert(group) }
        groups.formUnion(stretch.secondaryMuscles.compactMap(\.group))
        return groups
    }

    /// Five stretches picked at random that between them reach every muscle group.
    static func randomCooldown() -> [LibraryExercise] {
        let everyGroup = Set(MuscleGroup.allCases)
        for _ in 0..<2000 {
            let pick = Array(all.shuffled().prefix(cooldownCount))
            if pick.reduce(Set<MuscleGroup>(), { $0.union(groups(of: $1)) }).isSuperset(of: everyGroup) {
                return pick
            }
        }
        // Practically unreachable: cover the groups greedily, then fill up at random.
        var pick: [LibraryExercise] = []
        var missing = everyGroup
        for stretch in all.shuffled().sorted(by: { groups(of: $0).count > groups(of: $1).count })
        where !groups(of: stretch).isDisjoint(with: missing) && pick.count < cooldownCount {
            pick.append(stretch)
            missing.subtract(groups(of: stretch))
        }
        pick += all.shuffled().filter { s in !pick.contains { $0.id == s.id } }.prefix(cooldownCount - pick.count)
        return pick
    }

    /// The cool-down as workout items: one hold per stretch (two for one-sided stretches).
    static func planItems(for stretches: [LibraryExercise]) -> [PlanItem] {
        stretches.map {
            PlanItem(exerciseName: $0.name, sets: isPerSide($0) ? 2 : 1,
                     reps: $0.durationSeconds ?? holdSeconds, weightKg: nil)
        }
    }

    private static func stretch(_ name: String, _ group: MuscleGroup, _ primary: Muscle, _ secondary: [Muscle],
                                kits: [EquipmentKit], _ instructions: String) -> LibraryExercise {
        LibraryExercise(
            id: "stretch-" + name.lowercased().filter { $0.isLetter || $0 == " " }.replacingOccurrences(of: " ", with: "-"),
            name: name, muscleGroup: group, primaryMuscle: primary, secondaryMuscles: secondary,
            equipment: [], kits: kits, durationSeconds: holdSeconds, instructions: instructions)
    }
}
