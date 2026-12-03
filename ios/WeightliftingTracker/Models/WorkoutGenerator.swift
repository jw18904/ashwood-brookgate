import Foundation

/// Push, pull and legs: how the 7 muscle groups are tagged for "Give me a workout".
enum TrainingSplit: String, CaseIterable, Identifiable, Hashable {
    case push, pull, legs

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    /// The muscle groups in this split, and how much each counts towards the split's readiness
    /// (and its share of a generated workout).
    var groupWeights: [(group: MuscleGroup, weight: Double)] {
        switch self {
        case .push: return [(.chest, 0.4), (.shoulders, 0.3), (.triceps, 0.3)]
        case .pull: return [(.back, 0.6), (.biceps, 0.4)]
        case .legs: return [(.legs, 0.8), (.abs, 0.2)]
        }
    }
}

extension MuscleGroup {
    /// The push / pull / legs tag for this group.
    var split: TrainingSplit {
        switch self {
        case .chest, .shoulders, .triceps: return .push
        case .back, .biceps: return .pull
        case .legs, .abs: return .legs
        }
    }
}

/// How recovered each muscle group is, from 0 (just trained) to 1 (fully ready).
enum Readiness {
    /// A muscle group trained as the main target is fully ready again after 4 days.
    static let recoveryHours = 96.0

    @MainActor
    static func byGroup(store: WorkoutLogStore, now: Date = Date()) -> [MuscleGroup: Double] {
        var readiness = Dictionary(uniqueKeysWithValues: MuscleGroup.allCases.map { ($0, 1.0) })
        let since = now.addingTimeInterval(-recoveryHours * 3600)
        for log in store.logs where log.date > since && !StretchLibrary.isStretch(log.exerciseName)
            && !CardioLibrary.isCardio(log.exerciseName) {
            let recovered = min(1, max(0, now.timeIntervalSince(log.date) / 3600 / recoveryHours))
            var primary: Set<MuscleGroup> = []
            var secondary: Set<MuscleGroup> = []
            if let exercise = ExerciseLibrary.exercise(named: log.exerciseName) {
                primary = [exercise.muscleGroup]
                secondary = Set(exercise.secondaryMuscles.compactMap(\.group)).subtracting(primary)
            } else if let split = TrainingSplit(rawValue: log.workoutTypeRaw) {
                // Entries from before the exercise library were tagged push, pull or legs.
                primary = Set(split.groupWeights.map(\.group))
            }
            for group in primary {
                readiness[group] = min(readiness[group] ?? 1, recovered)
            }
            // Working a muscle as a helper only tires it half as much.
            for group in secondary {
                readiness[group] = min(readiness[group] ?? 1, 0.5 + recovered / 2)
            }
        }
        return readiness
    }

    /// Weighted average readiness of the split's muscle groups.
    static func of(_ split: TrainingSplit, groups: [MuscleGroup: Double]) -> Double {
        let weights = split.groupWeights
        let total = weights.reduce(0) { $0 + $1.weight }
        return weights.reduce(0) { $0 + $1.weight * (groups[$1.group] ?? 1) } / total
    }

    /// The readiest split (ties go to push, then pull, then legs).
    static func recommended(groups: [MuscleGroup: Double]) -> TrainingSplit {
        TrainingSplit.allCases.max { of($0, groups: groups) < of($1, groups: groups) - 0.0001 } ?? .push
    }

    static func percent(_ value: Double) -> String {
        "\(Int((value * 100).rounded()))%"
    }
}

/// What the user has to train with.
enum EquipmentKit: String, Codable, CaseIterable, Identifiable, Hashable {
    case barbell, dumbbells, bands, nothing, fullGym

    var id: String { rawValue }

    var title: String {
        switch self {
        case .barbell: return "Barbell"
        case .dumbbells: return "Dumbbells"
        case .bands: return "Resistance bands"
        case .nothing: return "Nothing"
        case .fullGym: return "Full gym"
        }
    }

    /// Library equipment this covers (a bench is assumed alongside a barbell or dumbbells).
    /// Must match KIT_COVERS in Tools/generate_exercises.py.
    var covers: Set<Equipment> {
        switch self {
        case .barbell: return [.barbell, .ezBar, .plate, .bench]
        case .dumbbells: return [.dumbbell, .bench]
        case .bands: return [.resistanceBand]
        case .nothing: return []
        case .fullGym: return Set(Equipment.allCases)
        }
    }
}

/// Builds a random workout for a split, the user's equipment and the time they have.
enum WorkoutGenerator {
    static let minutesPerSet = 2
    static let setsPerExercise = 3
    /// How often a preference lift is forced in when none was picked by chance. Not every time:
    /// with only a few preference lifts, always forcing one would make them come up far more
    /// than three times as often as other exercises.
    static var preferenceTopUpChance = 0.5

    static func exerciseCount(minutes: Int) -> Int {
        max(1, minutes / (minutesPerSet * setsPerExercise))
    }

    /// Exercises in a group that can be done with the chosen equipment (bodyweight ones always can),
    /// leaving out any the user never wants.
    static func available(in group: MuscleGroup, kits: Set<EquipmentKit>) -> [LibraryExercise] {
        let covered = kits.reduce(into: Set<Equipment>()) { $0.formUnion($1.covers) }
        let never = ExercisePreferences.neverIDs
        return ExerciseLibrary.exercises(in: group).filter {
            Set($0.equipment).isSubset(of: covered) && !never.contains($0.id)
        }
    }

    /// A random order in which preference lifts are three times as likely as other exercises to
    /// come early (and so be picked): each gets a key u^(1/weight), highest first.
    static func weightedShuffle<R: RandomNumberGenerator>(_ exercises: [LibraryExercise], preferred: Set<String>,
                                                          using rng: inout R) -> [LibraryExercise] {
        exercises.map { exercise -> (key: Double, exercise: LibraryExercise) in
            let weight = preferred.contains(exercise.id) ? ExercisePreferences.weight : 1
            return (pow(Double.random(in: Double.ulpOfOne..<1, using: &rng), 1 / weight), exercise)
        }
        .sorted { $0.key > $1.key }
        .map(\.exercise)
    }

    /// nil when no exercise in the split fits the equipment.
    @MainActor
    static func generate(split: TrainingSplit, kits: Set<EquipmentKit>, minutes: Int,
                         store: WorkoutLogStore, now: Date = Date()) -> WorkoutDraft? {
        var rng = SystemRandomNumberGenerator()
        let readiness = Readiness.byGroup(store: store, now: now)
        let preferred = Set(ExercisePreferences.lifts.map(\.exerciseID))

        var pools: [MuscleGroup: [LibraryExercise]] = [:]
        for (group, _) in split.groupWeights {
            pools[group] = pool(weightedShuffle(available(in: group, kits: kits), preferred: preferred, using: &rng),
                                for: group)
        }
        let total = pools.values.reduce(0) { $0 + $1.count }
        guard total > 0 else { return nil }

        // Share the exercises between the split's groups by weight, giving readier groups more,
        // and groups still short of this week's set target (from the goal) a little more again.
        let weekly = WeeklyVolume.sets(store: store, now: now)
        let target = Double(TrainingGoal.current.weeklySets.lowerBound)
        let shares = split.groupWeights.map { entry -> (group: MuscleGroup, share: Double) in
            let behind = max(0, target - (weekly[entry.group] ?? 0)) / target
            return (entry.group, entry.weight * max(readiness[entry.group] ?? 1, 0.15) * (0.75 + 0.5 * behind))
        }
        let allocation = allocate(min(exerciseCount(minutes: minutes), total), shares: shares,
                                  limits: pools.mapValues(\.count))

        var chosen: [MuscleGroup: [LibraryExercise]] = [:]
        for (group, _) in split.groupWeights {
            chosen[group] = Array((pools[group] ?? []).prefix(allocation[group] ?? 0))
        }
        // A preference lift in most workouts (when one fits the split and equipment): if none was
        // picked by chance, sometimes one takes the place of the last exercise picked in its group
        // (or in the biggest group).
        if !preferred.isEmpty, !chosen.values.joined().contains(where: { preferred.contains($0.id) }),
           Double.random(in: 0..<1, using: &rng) < preferenceTopUpChance {
            let candidates = split.groupWeights.flatMap { entry in
                (pools[entry.group] ?? []).filter { preferred.contains($0.id) }.map { (group: entry.group, lift: $0) }
            }
            if let pick = candidates.randomElement(using: &rng) {
                let target = chosen[pick.group]?.isEmpty == false
                    ? pick.group : chosen.max { $0.value.count < $1.value.count }?.key ?? pick.group
                if let picked = chosen[target], !picked.isEmpty {
                    chosen[target]?.remove(at: dropIndex(in: picked, makingRoomFor: pick.lift))
                }
                chosen[pick.group, default: []].append(pick.lift)
            }
        }

        var items: [PlanItem] = []
        for (group, _) in split.groupWeights {
            for exercise in chosen[group] ?? [] {
                let scheme = Progression.scheme(for: exercise)
                let advice = Progression.suggest(for: exercise.name, store: store)
                items.append(PlanItem(exerciseName: exercise.name, sets: advice?.sets ?? scheme.sets,
                                      reps: advice?.reps ?? exercise.durationSeconds ?? scheme.low,
                                      weightKg: advice?.weightKg))
            }
        }
        // Big lifts first, while you're fresh.
        let ordered = items.enumerated().sorted { a, b in
            let ra = ExerciseLibrary.exercise(named: a.element.exerciseName)?.role == .compound ? 0 : 1
            let rb = ExerciseLibrary.exercise(named: b.element.exerciseName)?.role == .compound ? 0 : 1
            return (ra, a.offset) < (rb, b.offset)
        }.map(\.element)
        return WorkoutDraft(name: "\(split.title) workout", items: ordered)
    }

    /// Proportional allocation (D'Hondt): each exercise goes to the group with the highest
    /// share ÷ (exercises it already has + 1), skipping groups that have run out of exercises.
    private static func allocate(_ count: Int, shares: [(group: MuscleGroup, share: Double)],
                                 limits: [MuscleGroup: Int]) -> [MuscleGroup: Int] {
        var result: [MuscleGroup: Int] = [:]
        for _ in 0..<count {
            let open = shares.filter { (result[$0.group] ?? 0) < (limits[$0.group] ?? 0) }
            guard let next = open.max(by: {
                $0.share / Double((result[$0.group] ?? 0) + 1) < $1.share / Double((result[$1.group] ?? 0) + 1)
            }) else { break }
            result[next.group, default: 0] += 1
        }
        return result
    }

    /// Leg workouts cover as many leg muscles as they can, in this order: a short one gets the
    /// big three and calves, a longer one adds inner thighs before doubling up on anything.
    static let legMusclePriority: [Muscle] = [.quads, .hamstrings, .glutes, .calves, .adductors]

    /// A group's exercises in the order they're picked: alternating between primary muscles,
    /// led by a big lift where there is one. Legs go round every leg muscle in turn
    /// (`legMusclePriority`); other groups take their muscles in whatever order the shuffle gave.
    static func pool(_ shuffled: [LibraryExercise], for group: MuscleGroup) -> [LibraryExercise] {
        if group == .legs {
            return interleaved(shuffled, priority: legMusclePriority)
        }
        var pool = interleaved(shuffled)
        if let first = pool.firstIndex(where: { $0.role == .compound }) { pool.insert(pool.remove(at: first), at: 0) }
        return pool
    }

    /// Which picked exercise gives way to a preference lift: one working the same muscle,
    /// else one doubling up on a muscle, else the last; so the workout keeps its spread.
    static func dropIndex(in picked: [LibraryExercise], makingRoomFor lift: LibraryExercise) -> Int {
        if let same = picked.lastIndex(where: { $0.primaryMuscle == lift.primaryMuscle }) { return same }
        let counts = Dictionary(picked.map { ($0.primaryMuscle, 1) }, uniquingKeysWith: +)
        if let doubled = picked.lastIndex(where: { (counts[$0.primaryMuscle] ?? 0) > 1 }) { return doubled }
        return picked.count - 1
    }

    /// Reorders exercises to alternate between primary muscles (e.g. quads, hamstrings, glutes, calves).
    /// With a `priority`, the muscles go round in that order (others after) and the first of them
    /// with a big lift leads with it.
    static func interleaved(_ exercises: [LibraryExercise], priority: [Muscle]? = nil) -> [LibraryExercise] {
        var buckets: [[LibraryExercise]] = []
        var index: [Muscle: Int] = [:]
        for exercise in exercises {
            if let i = index[exercise.primaryMuscle] {
                buckets[i].append(exercise)
            } else {
                index[exercise.primaryMuscle] = buckets.count
                buckets.append([exercise])
            }
        }
        if let priority {
            let rank = { (bucket: [LibraryExercise]) in
                priority.firstIndex(of: bucket[0].primaryMuscle) ?? priority.count
            }
            buckets = buckets.enumerated()
                .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
                .map(\.element)
            if let b = buckets.firstIndex(where: { $0.contains { $0.role == .compound } }),
               let i = buckets[b].firstIndex(where: { $0.role == .compound }) {
                buckets[b].insert(buckets[b].remove(at: i), at: 0)
            }
        }
        var out: [LibraryExercise] = []
        var round = 0
        while out.count < exercises.count {
            for bucket in buckets where round < bucket.count {
                out.append(bucket[round])
            }
            round += 1
        }
        return out
    }
}
