import Foundation
import SwiftData

/// The traditional splits (push, pull, legs and full body): how the 7 muscle groups are tagged
/// for "Traditional Splits".
enum TrainingSplit: String, CaseIterable, Identifiable, Hashable {
    case push, pull, legs, fullBody

    var id: String { rawValue }
    var title: String { self == .fullBody ? "Full Body" : rawValue.capitalized }

    /// The muscle groups in this split, and how much each counts towards the split's readiness
    /// (and its share of a generated workout).
    var groupWeights: [(group: MuscleGroup, weight: Double)] {
        switch self {
        case .push: return [(.chest, 0.4), (.shoulders, 0.3), (.triceps, 0.3)]
        case .pull: return [(.back, 0.6), (.biceps, 0.4)]
        case .legs: return [(.legs, 0.8), (.abs, 0.2)]
        case .fullBody: return [(.legs, 0.3), (.back, 0.2), (.chest, 0.15), (.abs, 0.15), (.shoulders, 0.1),
                                (.biceps, 0.05), (.triceps, 0.05)]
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
///
/// Every set adds recovery time to what it works: 16 hours for its main muscle (group) and 8 for
/// each helper, scaled by how hard the exercise felt (its 1-5 rating), up to 4 days in all.
/// Workouts close together stack: new recovery time is added to whatever is still left, still
/// capped at 4 days. Readiness is then 1 - (hours still to go / 96).
enum Readiness {
    /// The most recovery a muscle group can need: 4 days.
    static let recoveryHours = 96.0
    /// Recovery one set adds for its main muscle, at effort 3 (a helper gets half).
    static let hoursPerSet = 16.0
    /// How far back to look, so a run of workouts close together still counts.
    private static let lookBackHours = 14.0 * 24

    /// How much more (or less) a set counts, from how hard its exercise felt (1-5; unrated is 3).
    static func effortMultiplier(_ feel: Int?) -> Double {
        switch feel {
        case 1: return 0.6
        case 2: return 0.8
        case 4: return 1.15
        case 5: return 1.3
        default: return 1.0
        }
    }

    @MainActor
    static func byGroup(store: WorkoutLogStore, now: Date = Date()) -> [MuscleGroup: Double] {
        var result = Dictionary(uniqueKeysWithValues: MuscleGroup.allCases.map { ($0, 1.0) })
        let found: [MuscleGroup: Double] = readiness(store: store, now: now) { log in
            if let exercise = ExerciseLibrary.exercise(named: log.exerciseName) {
                // Counted once per group: squats are legs (main), not legs three times over.
                let main = exercise.muscleGroup
                let helpers = Set(exercise.secondaryMuscles.compactMap(\.group)).subtracting([main])
                return [(main, 1.0)] + helpers.map { ($0, 0.5) }
            }
            // Entries from before the exercise library were tagged push, pull or legs.
            if let split = TrainingSplit(rawValue: log.workoutTypeRaw) {
                return split.groupWeights.map { ($0.group, 1.0) }
            }
            return []
        }
        for (group, value) in found { result[group] = value }
        return result
    }

    /// How recovered each individual muscle is, 0 to 1, worked out the same way as `byGroup`.
    /// Muscles not trained lately are left out (fully ready).
    @MainActor
    static func byMuscle(store: WorkoutLogStore, now: Date = Date()) -> [Muscle: Double] {
        readiness(store: store, now: now) { log in
            guard let exercise = ExerciseLibrary.exercise(named: log.exerciseName) else { return [] }
            let helpers = Set(exercise.secondaryMuscles).subtracting([exercise.primaryMuscle])
            return [(exercise.primaryMuscle, 1.0)] + helpers.map { ($0, 0.5) }
        }
    }

    /// The shared calculation, for muscle groups or single muscles. `worked` says what one set
    /// works and how much (1 for its main muscle, 0.5 for a helper).
    @MainActor
    private static func readiness<Key: Hashable>(store: WorkoutLogStore, now: Date,
                                                  worked: (ExerciseLog) -> [(Key, Double)]) -> [Key: Double] {
        let since = now.addingTimeInterval(-lookBackHours * 3600)
        let calendar = Calendar.current
        // The sets of each workout (sets logged outside a workout are grouped by day).
        var workouts: [AnyHashable: [ExerciseLog]] = [:]
        for log in store.logs where log.date > since
            && !StretchLibrary.isStretch(log.exerciseName) && !CardioLibrary.isCardio(log.exerciseName) {
            let key = log.session.map { AnyHashable($0.persistentModelID) }
                ?? AnyHashable(calendar.startOfDay(for: log.date))
            workouts[key, default: []].append(log)
        }

        // Each workout's effective sets for everything it worked, timed at its last set.
        let sessions: [(time: Date, sets: [Key: Double])] = workouts.values.map { logs in
            // The rating is saved on one set of each exercise; it applies to all of them.
            var feel: [String: Int] = [:]
            for log in logs { if let rating = log.feel { feel[log.exerciseName] = rating } }
            var sets: [Key: Double] = [:]
            for log in logs {
                let effort = effortMultiplier(feel[log.exerciseName])
                for (key, weight) in worked(log) { sets[key, default: 0] += weight * effort }
            }
            return (logs.map(\.date).max() ?? now, sets)
        }
        .sorted { $0.time < $1.time }

        // When each thing is fully recovered: each workout adds its time on top of what's left,
        // but never more than 4 days from that workout.
        var readyAt: [Key: Date] = [:]
        for session in sessions {
            for (key, sets) in session.sets {
                let start = max(readyAt[key] ?? session.time, session.time)
                let end = min(session.time.addingTimeInterval(recoveryHours * 3600),
                              start.addingTimeInterval(sets * hoursPerSet * 3600))
                readyAt[key] = end
            }
        }

        var result: [Key: Double] = [:]
        for (key, date) in readyAt {
            let hoursLeft = date.timeIntervalSince(now) / 3600
            if hoursLeft > 0 { result[key] = 1 - min(recoveryHours, hoursLeft) / recoveryHours }
        }
        return result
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
    /// than five times as often as other exercises.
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

    /// A random order in which preference lifts are five times as likely as other exercises to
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

    /// Which muscle group comes first when two are equally ready: big groups before small ones.
    static let groupPriority: [MuscleGroup] = [.legs, .back, .chest, .shoulders, .abs, .biceps, .triceps]

    /// The split's muscles, freshest first (see `musclesByFreshness(groups:)`).
    @MainActor
    static func musclesByFreshness(split: TrainingSplit, store: WorkoutLogStore, now: Date = Date()) -> [Muscle] {
        musclesByFreshness(groups: Set(split.groupWeights.map(\.group)), store: store, now: now)
    }

    /// The groups' muscles, freshest first: the most recovered; then, between equally recovered
    /// ones, the fewest sets in the last week; then the longest since it was last trained;
    /// then big muscles before small.
    @MainActor
    static func musclesByFreshness(groups: Set<MuscleGroup>, store: WorkoutLogStore, now: Date = Date()) -> [Muscle] {
        let readiness = Readiness.byMuscle(store: store, now: now)
        let history = recentHistory(store: store, now: now)
        func rank(_ muscle: Muscle) -> Int { musclePriority.firstIndex(of: muscle) ?? musclePriority.count }
        return Muscle.allCases
            .filter { muscle in muscle.group.map { groups.contains($0) } ?? false }
            .sorted { a, b in
                let ra = readiness[a] ?? 1, rb = readiness[b] ?? 1
                if abs(ra - rb) > 0.01 { return ra > rb }
                let wa = history.weeklySets[a] ?? 0, wb = history.weeklySets[b] ?? 0
                if wa != wb { return wa < wb }
                let la = history.lastTrained[a] ?? .distantPast, lb = history.lastTrained[b] ?? .distantPast
                if la != lb { return la < lb }
                return rank(a) < rank(b)
            }
    }

    /// Sets in the last 7 days for each muscle (as the main target), and when each was last trained.
    @MainActor
    private static func recentHistory(store: WorkoutLogStore, now: Date) -> (weeklySets: [Muscle: Int], lastTrained: [Muscle: Date]) {
        let weekAgo = now.addingTimeInterval(-7 * 86_400)
        var weeklySets: [Muscle: Int] = [:]
        var lastTrained: [Muscle: Date] = [:]
        for log in store.logs where !StretchLibrary.isStretch(log.exerciseName) && !CardioLibrary.isCardio(log.exerciseName) {
            guard let muscle = ExerciseLibrary.exercise(named: log.exerciseName)?.primaryMuscle else { continue }
            if log.date > weekAgo { weeklySets[muscle, default: 0] += 1 }
            lastTrained[muscle] = max(lastTrained[muscle] ?? .distantPast, log.date)
        }
        return (weeklySets, lastTrained)
    }

    /// The muscle groups, readiest first: the most recovered; then the fewest sets in the last week;
    /// then the longest since last trained; then big groups before small.
    @MainActor
    static func groupsByReadiness(store: WorkoutLogStore, now: Date = Date()) -> [MuscleGroup] {
        let readiness = Readiness.byGroup(store: store, now: now)
        let history = recentHistory(store: store, now: now)
        var weeklySets: [MuscleGroup: Int] = [:]
        var lastTrained: [MuscleGroup: Date] = [:]
        for (muscle, sets) in history.weeklySets {
            if let group = muscle.group { weeklySets[group, default: 0] += sets }
        }
        for (muscle, date) in history.lastTrained {
            if let group = muscle.group { lastTrained[group] = max(lastTrained[group] ?? .distantPast, date) }
        }
        func rank(_ group: MuscleGroup) -> Int { groupPriority.firstIndex(of: group) ?? groupPriority.count }
        return MuscleGroup.allCases.sorted { a, b in
            let ra = readiness[a] ?? 1, rb = readiness[b] ?? 1
            if abs(ra - rb) > 0.01 { return ra > rb }
            let wa = weeklySets[a] ?? 0, wb = weeklySets[b] ?? 0
            if wa != wb { return wa < wb }
            let la = lastTrained[a] ?? .distantPast, lb = lastTrained[b] ?? .distantPast
            if la != lb { return la < lb }
            return rank(a) < rank(b)
        }
    }

    /// Muscles dealt out a group at a time, in the groups' order, each group's muscles in
    /// `freshness` order: the first muscle of every group, then the second of every group, and so on.
    /// So muscles next to each other come from different groups where possible.
    static func dealt(groups: [MuscleGroup], freshness: [Muscle]) -> [Muscle] {
        var lists = groups.map { group in freshness.filter { $0.group == group } }
        var out: [Muscle] = []
        while lists.contains(where: { !$0.isEmpty }) {
            for i in lists.indices where !lists[i].isEmpty {
                out.append(lists[i].removeFirst())
            }
        }
        return out
    }

    /// Each muscle's exercises for the groups and equipment, in a random order (preference lifts
    /// more likely early), with a big lift first where there is one.
    private static func pools<R: RandomNumberGenerator>(groups: [MuscleGroup], kits: Set<EquipmentKit>,
                                                        preferred: Set<String>, using rng: inout R) -> [Muscle: [LibraryExercise]] {
        var pools: [Muscle: [LibraryExercise]] = [:]
        for group in groups {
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
        return pools
    }

    /// Goes down the muscles in order giving each `perMuscle` exercises, round again if there's
    /// time left, until `count` are picked or the pools run dry.
    private static func pick(order: [Muscle], pools: [Muscle: [LibraryExercise]], count: Int, perMuscle: Int) -> [LibraryExercise] {
        var chosen: [LibraryExercise] = []
        var taken: [Muscle: Int] = [:]
        while chosen.count < count {
            let before = chosen.count
            for muscle in order where chosen.count < count {
                let pool = pools[muscle] ?? []
                let start = taken[muscle] ?? 0
                let n = min(perMuscle, pool.count - start, count - chosen.count)
                guard n > 0 else { continue }
                chosen += pool[start..<(start + n)]
                taken[muscle] = start + n
            }
            if chosen.count == before { break }
        }
        return chosen
    }

    /// A preference lift in most workouts (when one fits the groups and equipment): if none was
    /// picked by chance, sometimes one takes the place of another exercise for the same muscle,
    /// else of a muscle's second exercise, else of the last one.
    private static func withPreferenceLift<R: RandomNumberGenerator>(_ chosen: [LibraryExercise], pools: [Muscle: [LibraryExercise]],
                                                                    preferred: Set<String>, using rng: inout R) -> [LibraryExercise] {
        guard !preferred.isEmpty, !chosen.isEmpty, !chosen.contains(where: { preferred.contains($0.id) }),
              Double.random(in: 0..<1, using: &rng) < preferenceTopUpChance,
              let pick = pools.values.joined().filter({ preferred.contains($0.id) }).randomElement(using: &rng) else {
            return chosen
        }
        var result = chosen
        result.remove(at: dropIndex(in: result, makingRoomFor: pick))
        result.append(pick)
        return result
    }

    /// Plan items with reps and weight from the progression advice.
    @MainActor
    static func planItems(_ exercises: [LibraryExercise], store: WorkoutLogStore) -> [PlanItem] {
        exercises.map { exercise in
            let scheme = Progression.scheme(for: exercise)
            let advice = Progression.suggest(for: exercise.name, store: store)
            return PlanItem(exerciseName: exercise.name, sets: advice?.sets ?? scheme.sets,
                            reps: advice?.reps ?? exercise.durationSeconds ?? scheme.low,
                            weightKg: advice?.weightKg)
        }
    }

    /// nil when no exercise in the split fits the equipment.
    ///
    /// Push, pull and legs: the freshest muscle in the split gets two exercises, then the
    /// next-freshest two, and so on down the list until the time's used up (going round again if
    /// every muscle has had its two). Full body goes round one muscle from each group at a time,
    /// one exercise each, so every group gets a turn. The workout runs in that order, each
    /// muscle's big lift before its others, with abs always last.
    @MainActor
    static func generate(split: TrainingSplit, kits: Set<EquipmentKit>, minutes: Int,
                         store: WorkoutLogStore, now: Date = Date()) -> WorkoutDraft? {
        var rng = SystemRandomNumberGenerator()
        let preferred = Set(ExercisePreferences.lifts.map(\.exerciseID))
        let groups = split.groupWeights.map(\.group)
        let pools = pools(groups: groups, kits: kits, preferred: preferred, using: &rng)
        let total = pools.values.reduce(0) { $0 + $1.count }
        guard total > 0 else { return nil }
        let count = min(exerciseCount(minutes: minutes), total)

        let freshness = musclesByFreshness(split: split, store: store, now: now)
        var order: [Muscle]
        if split == .fullBody {
            // Groups in the order of their freshest muscle, then dealt out a muscle at a time.
            var groupOrder: [MuscleGroup] = []
            for muscle in freshness {
                if let group = muscle.group, !groupOrder.contains(group) { groupOrder.append(group) }
            }
            order = dealt(groups: groupOrder, freshness: freshness)
        } else {
            order = freshness
        }
        order = order.filter { !(pools[$0] ?? []).isEmpty }
        let perMuscle = split == .fullBody ? 1 : exercisesPerMuscle
        let chosen = withPreferenceLift(pick(order: order, pools: pools, count: count, perMuscle: perMuscle),
                                        pools: pools, preferred: preferred, using: &rng)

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

        return WorkoutDraft(name: "\(split.title) workout", items: planItems(ordered, store: store))
    }

    // MARK: - Today's Optimized Workout

    /// Milo's suggestion: the muscle groups to train, readiest first, and the exercises for them.
    struct OptimisedPlan: Hashable {
        var groups: [MuscleGroup]
        var exercises: [LibraryExercise]
    }

    /// The big muscle groups, one of which always leads Milo's plan.
    static let bigGroups: Set<MuscleGroup> = [.legs, .back, .chest, .shoulders]

    /// How many muscle groups to train in the time: one for a short workout, up to three for a long one.
    static func optimisedGroupCount(minutes: Int) -> Int {
        max(1, min(3, Int((Double(exerciseCount(minutes: minutes)) / 3).rounded())))
    }

    /// The readiest big muscle group, then the next readiest groups for the time (only ones the
    /// equipment has exercises for), and their
    /// exercises: the groups' muscles dealt out a group at a time, freshest first, two exercises each,
    /// going round again if there's time left. nil when nothing fits the equipment.
    @MainActor
    static func optimised(kits: Set<EquipmentKit>, minutes: Int, store: WorkoutLogStore, now: Date = Date()) -> OptimisedPlan? {
        var rng = SystemRandomNumberGenerator()
        let preferred = Set(ExercisePreferences.lifts.map(\.exerciseID))
        let allPools = pools(groups: MuscleGroup.allCases, kits: kits, preferred: preferred, using: &rng)
        let ranked = groupsByReadiness(store: store, now: now).filter { group in
            allPools.contains { $0.key.group == group && !$0.value.isEmpty }
        }
        // Lead with the readiest big group (legs, back, chest or shoulders), so a workout is never
        // only small muscles; then the next readiest of any size.
        var lead = ranked
        if let big = ranked.first(where: { bigGroups.contains($0) }) {
            lead.removeAll { $0 == big }
            lead.insert(big, at: 0)
        }
        let groups = Array(lead.prefix(optimisedGroupCount(minutes: minutes)))
        guard !groups.isEmpty else { return nil }
        let pools = allPools.filter { entry in entry.key.group.map { groups.contains($0) } ?? false }
        let total = pools.values.reduce(0) { $0 + $1.count }
        let freshness = musclesByFreshness(groups: Set(groups), store: store, now: now)
        let order = dealt(groups: groups, freshness: freshness).filter { !(pools[$0] ?? []).isEmpty }
        let chosen = withPreferenceLift(pick(order: order, pools: pools, count: min(exerciseCount(minutes: minutes), total),
                                             perMuscle: exercisesPerMuscle),
                                        pools: pools, preferred: preferred, using: &rng)
        return OptimisedPlan(groups: groups, exercises: chosen)
    }

    /// The workout order for Milo's plan: round the muscles in turn, one exercise each (their
    /// big lift first), the muscles dealt out a group at a time so the work keeps moving around
    /// the body, e.g. glutes, abs, quads, glutes, abs, quads.
    @MainActor
    static func alternated(_ exercises: [LibraryExercise], groups: [MuscleGroup], store: WorkoutLogStore,
                           now: Date = Date()) -> [LibraryExercise] {
        var allGroups = groups
        for exercise in exercises where !allGroups.contains(exercise.muscleGroup) {
            allGroups.append(exercise.muscleGroup)
        }
        let freshness = musclesByFreshness(groups: Set(allGroups), store: store, now: now)
        var buckets = dealt(groups: allGroups, freshness: freshness).map { muscle in
            let mine = exercises.filter { $0.primaryMuscle == muscle }
            return mine.filter { $0.role == .compound } + mine.filter { $0.role != .compound }
        }.filter { !$0.isEmpty }
        var out: [LibraryExercise] = []
        while buckets.contains(where: { !$0.isEmpty }) {
            for i in buckets.indices where !buckets[i].isEmpty {
                out.append(buckets[i].removeFirst())
            }
        }
        return out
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
