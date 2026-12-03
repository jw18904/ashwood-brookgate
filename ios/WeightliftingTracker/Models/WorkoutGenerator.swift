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

    /// How recovered each individual muscle is, 0 to 1, worked out the same way as `byGroup`
    /// (a muscle helping out tires half as much). Muscles not trained lately are left out (fully ready).
    @MainActor
    static func byMuscle(store: WorkoutLogStore, now: Date = Date()) -> [Muscle: Double] {
        var readiness: [Muscle: Double] = [:]
        let since = now.addingTimeInterval(-recoveryHours * 3600)
        for log in store.logs where log.date > since && !StretchLibrary.isStretch(log.exerciseName)
            && !CardioLibrary.isCardio(log.exerciseName) {
            guard let exercise = ExerciseLibrary.exercise(named: log.exerciseName) else { continue }
            let recovered = min(1, max(0, now.timeIntervalSince(log.date) / 3600 / recoveryHours))
            readiness[exercise.primaryMuscle] = min(readiness[exercise.primaryMuscle] ?? 1, recovered)
            for muscle in exercise.secondaryMuscles where muscle != exercise.primaryMuscle {
                readiness[muscle] = min(readiness[muscle] ?? 1, 0.5 + recovered / 2)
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

    /// Exercises given to each muscle before moving on to the next-freshest one.
    static let exercisesPerMuscle = 2

    /// Which muscle comes first when two are equally fresh: big muscles before small ones.
    static let musclePriority: [Muscle] = [.quads, .hamstrings, .glutes, .chest, .back, .shoulders,
                                           .calves, .adductors, .abductors, .triceps, .biceps, .traps, .lowerBack,
                                           .core, .forearms]

    /// The split's muscles, freshest first: the most recovered; then, between equally recovered
    /// ones, the fewest sets in the last week; then the longest since it was last trained;
    /// then big muscles before small.
    @MainActor
    static func musclesByFreshness(split: TrainingSplit, store: WorkoutLogStore, now: Date = Date()) -> [Muscle] {
        let groups = Set(split.groupWeights.map(\.group))
        let readiness = Readiness.byMuscle(store: store, now: now)
        let weekAgo = now.addingTimeInterval(-7 * 86_400)
        var weeklySets: [Muscle: Int] = [:]
        var lastTrained: [Muscle: Date] = [:]
        for log in store.logs where !StretchLibrary.isStretch(log.exerciseName) && !CardioLibrary.isCardio(log.exerciseName) {
            guard let muscle = ExerciseLibrary.exercise(named: log.exerciseName)?.primaryMuscle else { continue }
            if log.date > weekAgo { weeklySets[muscle, default: 0] += 1 }
            lastTrained[muscle] = max(lastTrained[muscle] ?? .distantPast, log.date)
        }
        func rank(_ muscle: Muscle) -> Int { musclePriority.firstIndex(of: muscle) ?? musclePriority.count }
        return Muscle.allCases
            .filter { muscle in muscle.group.map { groups.contains($0) } ?? false }
            .sorted { a, b in
                let ra = readiness[a] ?? 1, rb = readiness[b] ?? 1
                if abs(ra - rb) > 0.01 { return ra > rb }
                let wa = weeklySets[a] ?? 0, wb = weeklySets[b] ?? 0
                if wa != wb { return wa < wb }
                let la = lastTrained[a] ?? .distantPast, lb = lastTrained[b] ?? .distantPast
                if la != lb { return la < lb }
                return rank(a) < rank(b)
            }
    }

    /// nil when no exercise in the split fits the equipment.
    ///
    /// The freshest muscle in the split gets two exercises, then the next-freshest two, and so on
    /// down the list until the time's used up (going round again if every muscle has had its two).
    /// The workout runs in that order, freshest muscle first, each muscle's big lift before its others.
    @MainActor
    static func generate(split: TrainingSplit, kits: Set<EquipmentKit>, minutes: Int,
                         store: WorkoutLogStore, now: Date = Date()) -> WorkoutDraft? {
        var rng = SystemRandomNumberGenerator()
        let preferred = Set(ExercisePreferences.lifts.map(\.exerciseID))

        // Each muscle's exercises in a random order (preference lifts more likely early), big lift first.
        var pools: [Muscle: [LibraryExercise]] = [:]
        for (group, _) in split.groupWeights {
            for exercise in weightedShuffle(available(in: group, kits: kits), preferred: preferred, using: &rng) {
                pools[exercise.primaryMuscle, default: []].append(exercise)
            }
        }
        for (muscle, pool) in pools {
            if let i = pool.firstIndex(where: { $0.role == .compound }) {
                var reordered = pool
                reordered.insert(reordered.remove(at: i), at: 0)
                pools[muscle] = reordered
            }
        }
        let total = pools.values.reduce(0) { $0 + $1.count }
        guard total > 0 else { return nil }
        let count = min(exerciseCount(minutes: minutes), total)

        let order = musclesByFreshness(split: split, store: store, now: now).filter { !(pools[$0] ?? []).isEmpty }
        var chosen: [LibraryExercise] = []
        var taken: [Muscle: Int] = [:]
        while chosen.count < count {
            let before = chosen.count
            for muscle in order where chosen.count < count {
                let pool = pools[muscle] ?? []
                let start = taken[muscle] ?? 0
                let n = min(exercisesPerMuscle, pool.count - start, count - chosen.count)
                guard n > 0 else { continue }
                chosen += pool[start..<(start + n)]
                taken[muscle] = start + n
            }
            if chosen.count == before { break }
        }

        // A preference lift in most workouts (when one fits the split and equipment): if none was
        // picked by chance, sometimes one takes the place of another exercise for the same muscle,
        // else of the least fresh muscle's second exercise, else of the last one.
        if !preferred.isEmpty, !chosen.contains(where: { preferred.contains($0.id) }),
           Double.random(in: 0..<1, using: &rng) < preferenceTopUpChance,
           let pick = pools.values.joined().filter({ preferred.contains($0.id) }).randomElement(using: &rng),
           !chosen.isEmpty {
            chosen.remove(at: dropIndex(in: chosen, makingRoomFor: pick))
            chosen.append(pick)
        }

        // Freshest muscle first; within a muscle, big lifts first. Abs always come last.
        var position = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        position[.core] = order.count + 1
        let ordered = chosen.enumerated().sorted { a, b in
            let ma = position[a.element.primaryMuscle] ?? order.count
            let mb = position[b.element.primaryMuscle] ?? order.count
            let ra = a.element.role == .compound ? 0 : 1
            let rb = b.element.role == .compound ? 0 : 1
            return (ma, ra, a.offset) < (mb, rb, b.offset)
        }.map(\.element)

        let items = ordered.map { exercise -> PlanItem in
            let scheme = Progression.scheme(for: exercise)
            let advice = Progression.suggest(for: exercise.name, store: store)
            return PlanItem(exerciseName: exercise.name, sets: advice?.sets ?? scheme.sets,
                            reps: advice?.reps ?? exercise.durationSeconds ?? scheme.low,
                            weightKg: advice?.weightKg)
        }
        return WorkoutDraft(name: "\(split.title) workout", items: items)
    }

    /// Which picked exercise gives way to a preference lift: one working the same muscle,
    /// else the last one of a muscle that has two, else the last.
    static func dropIndex(in picked: [LibraryExercise], makingRoomFor lift: LibraryExercise) -> Int {
        if let same = picked.lastIndex(where: { $0.primaryMuscle == lift.primaryMuscle }) { return same }
        let counts = Dictionary(picked.map { ($0.primaryMuscle, 1) }, uniquingKeysWith: +)
        if let doubled = picked.lastIndex(where: { (counts[$0.primaryMuscle] ?? 0) > 1 }) { return doubled }
        return picked.count - 1
    }
}
