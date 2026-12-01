import Foundation

// MARK: - Exercise roles

/// Big multi-joint lifts get heavier, lower-rep work; single-joint accessories get lighter, higher-rep work.
enum ExerciseRole {
    case compound, accessory
}

extension LibraryExercise {
    private static let accessoryWords = ["Fly", "Raise", "Curl", "Extension", "Kickback", "Pullover", "Svend",
                                         "Pushdown", "Crossover", "Shrug", "Calf", "Y-T-W", "Face Pull", "Abduct",
                                         "Adduct", "Crunch", "Plank", "Hold", "Carry", "Twist", "Straight-Arm",
                                         "Pallof", "Upright Row", "Tate", "Doorframe", "Pec Deck"]
    private static let compoundWords = ["Press", "Squat", "Deadlift", "Row", "Pull-Up", "Chin-Up", "Pulldown", "Dip",
                                        "Push-Up", "Lunge", "Step-Up", "Hip Thrust", "Clean", "Thruster",
                                        "Good Morning", "Rack Pull", "Swing", "Bridge"]

    var role: ExerciseRole {
        if isTimed || Self.accessoryWords.contains(where: name.contains) { return .accessory }
        return Self.compoundWords.contains(where: name.contains) ? .compound : .accessory
    }

    var isLowerBody: Bool { muscleGroup == .legs }

    /// The usual jump in weight for this exercise, in the given unit.
    func weightIncrement(in unit: WeightUnit) -> Double {
        let kg: Double
        let lb: Double
        let bars: Set<Equipment> = [.barbell, .ezBar, .trapBar, .smithMachine, .landmine]
        let stacks: Set<Equipment> = [.machine, .plate, .sled]
        if equipment.contains(where: bars.contains) {
            (kg, lb) = isLowerBody ? (5, 10) : (2.5, 5)
        } else if equipment.contains(.dumbbell) {
            (kg, lb) = (2, 5)
        } else if equipment.contains(.kettlebell) {
            (kg, lb) = (4, 10)
        } else if equipment.contains(where: stacks.contains) {
            (kg, lb) = (5, 10)
        } else {
            (kg, lb) = (2.5, 5)   // cables, added weight on bodyweight moves
        }
        return unit == .kg ? kg : lb
    }
}

// MARK: - Rep schemes

/// Sets, rep range and rest for one kind of exercise under a goal.
struct RepScheme {
    let sets: Int
    let range: ClosedRange<Int>
    let restSeconds: Int

    var low: Int { range.lowerBound }
    var high: Int { range.upperBound }
    var rangeText: String { "\(low)–\(high)" }
}

extension TrainingGoal {
    func scheme(for role: ExerciseRole, cutting: Bool = false) -> RepScheme {
        let base: RepScheme
        switch (self, role) {
        case (.strength, .compound): base = RepScheme(sets: 4, range: 4...6, restSeconds: 180)
        case (.strength, .accessory): base = RepScheme(sets: 3, range: 6...10, restSeconds: 120)
        case (.balanced, .compound): base = RepScheme(sets: 3, range: 6...8, restSeconds: 120)
        case (.balanced, .accessory): base = RepScheme(sets: 3, range: 8...12, restSeconds: 90)
        case (.size, .compound): base = RepScheme(sets: 3, range: 8...12, restSeconds: 105)
        case (.size, .accessory): base = RepScheme(sets: 3, range: 10...15, restSeconds: 75)
        }
        guard cutting else { return base }
        // Cutting: same weights and reps (to hold on to muscle), a quarter less rest.
        let rest = max(45, Int((Double(base.restSeconds) * 0.75 / 15).rounded()) * 15)
        return RepScheme(sets: base.sets, range: base.range, restSeconds: rest)
    }

    /// Hard sets per muscle group per week to aim for.
    var weeklySets: ClosedRange<Int> {
        switch self {
        case .strength: return 6...10
        case .balanced: return 8...14
        case .size: return 10...20
        }
    }
}

// MARK: - How a set felt

/// The 1–5 rating given after finishing an exercise.
enum Feel {
    static let range = 1...5

    static func label(_ value: Int) -> String {
        switch value {
        case 1: return "Easy"
        case 2: return "Comfortable"
        case 3: return "Solid"
        case 4: return "Hard"
        default: return "Max"
        }
    }

    /// Reps the user could still have done.
    static func repsLeft(_ value: Int) -> String {
        switch value {
        case 1: return "5+ reps left"
        case 2: return "3–4 reps left"
        case 3: return "2 reps left"
        case 4: return "1 rep left"
        default: return "Nothing left"
        }
    }
}

// MARK: - Suggestions

/// What to do next time on an exercise, and why.
struct Suggestion {
    enum Trend {
        case new, weightUp, repsUp, hold, weightDown, lighterWeek, topped
    }

    var sets: Int
    var reps: Int
    var weightKg: Double?
    var trend: Trend
    var reason: String

    /// SF Symbol for the trend badge.
    var symbol: String {
        switch trend {
        case .new: return "sparkles"
        case .weightUp: return "arrow.up.circle.fill"
        case .repsUp: return "plus.circle.fill"
        case .hold: return "equal.circle.fill"
        case .weightDown: return "arrow.down.circle.fill"
        case .lighterWeek: return "leaf.circle.fill"
        case .topped: return "star.circle.fill"
        }
    }
}

/// Double progression: work up through the goal's rep range at one weight; once every set
/// reaches the top, add a step of weight and start again at the bottom. Two sessions in a row
/// below the range drop the weight about 10%. The 1–5 "how did that feel" rating speeds up
/// (easy) or holds back (max) the next step.
enum Progression {
    static var isCutting: Bool { UserDefaults.standard.bool(forKey: UserProfile.cuttingKey) }

    static func scheme(for exercise: LibraryExercise) -> RepScheme {
        TrainingGoal.current.scheme(for: exercise.role, cutting: isCutting)
    }

    /// The suggestion for an exercise's next session (nil for cool-down stretches).
    @MainActor
    static func suggest(for name: String, store: WorkoutLogStore, excluding session: WorkoutSession? = nil,
                        plannedSets: Int? = nil) -> Suggestion? {
        guard !StretchLibrary.isStretch(name), !CardioLibrary.isCardio(name), let exercise = ExerciseLibrary.exercise(named: name) else { return nil }
        let unit = WeightUnit.current
        let scheme = Self.scheme(for: exercise)
        let sets = plannedSets ?? scheme.sets
        let history = store.recentPerformances(of: name, excluding: session, limit: 2)

        var suggestion: Suggestion
        if exercise.isTimed {
            suggestion = timed(exercise, history: history, sets: sets, store: store)
        } else if let last = history.first, !last.isEmpty {
            suggestion = progress(exercise, scheme: scheme, last: last, before: history.dropFirst().first,
                                  sets: sets, unit: unit, store: store)
        } else if let memory = ExercisePreferences.remembered(name) {
            suggestion = fromMemory(exercise, memory: memory, scheme: scheme, sets: sets, unit: unit)
        } else {
            suggestion = firstTime(exercise, scheme: scheme, sets: sets, unit: unit, store: store)
        }

        if Deload.isActive, suggestion.trend != .new {
            suggestion.sets = max(2, suggestion.sets - 1)
            suggestion.reps = exercise.isTimed ? suggestion.reps : scheme.low
            // 85% of what was actually lifted last time (not of this time's planned increase).
            let lastWeight = history.first?.compactMap(\.weightKg).filter { $0 > 0 }.max()
            if let kg = lastWeight ?? suggestion.weightKg {
                suggestion.weightKg = round(kg * 0.85, to: exercise.weightIncrement(in: unit), unit: unit)
            }
            suggestion.trend = .lighterWeek
            suggestion.reason = "Lighter week: one set fewer at about 85% of your usual weight, so you recover and come back stronger."
        }
        return suggestion
    }

    // MARK: Rules

    @MainActor
    private static func progress(_ exercise: LibraryExercise, scheme: RepScheme, last: [ExerciseLog],
                                 before: [ExerciseLog]?, sets: Int, unit: WeightUnit,
                                 store: WorkoutLogStore) -> Suggestion {
        let weight = last.compactMap(\.weightKg).filter { $0 > 0 }.max()
        let working = last.filter { ($0.weightKg ?? 0) == (weight ?? 0) || weight == nil }
        let minReps = working.map(\.reps).min() ?? 0
        let feel = last.compactMap(\.feel).max() ?? 3
        let lastText = last.setsSummary
        let increment = exercise.weightIncrement(in: unit)

        // Every working set reached the top of the range.
        if minReps >= scheme.high {
            guard let weight else {
                return Suggestion(sets: sets, reps: scheme.high, weightKg: nil, trend: .topped,
                                  reason: "You hit \(scheme.high)+ on every set at bodyweight. Time to add a little weight or try a harder version.")
            }
            let steps = feel <= 2 ? 2.0 : 1.0
            // The next point(s) up on the step grid: 60kg → 62.5kg, 132.3lb → 135lb, 135lb → 140lb.
            let gridSteps = (unit.fromKg(weight) / increment + 0.001).rounded(.down)
            let next = unit.toKg((gridSteps + steps) * increment)
            let why = feel <= 2 ? " and it felt easy, so a bigger jump" : ""
            return Suggestion(sets: sets, reps: scheme.low, weightKg: next, trend: .weightUp,
                              reason: "You hit \(working.count) × \(scheme.high) at \(SetFormat.kg(weight)) last time\(why). Up to \(SetFormat.kg(next)); aim for \(scheme.low)+ reps.")
        }

        // Below the range.
        if minReps < scheme.low, let weight {
            let missedBefore = (before ?? []).filter { ($0.weightKg ?? 0) == weight }.map(\.reps).min().map { $0 < scheme.low } ?? false
            if missedBefore {
                let next = round(weight * 0.9, to: increment, unit: unit)
                return Suggestion(sets: sets, reps: scheme.low, weightKg: next, trend: .weightDown,
                                  reason: "Under \(scheme.low) reps two sessions running at \(SetFormat.kg(weight)). Dropping to \(SetFormat.kg(next)) to build back up.")
            }
            if minReps < scheme.low - 1, let e1rm = working.compactMap(\.estimatedOneRepMax).max() {
                // Well short (or the goal changed): pick the weight that fits the range, with ~2 reps to spare.
                let next = min(weight, round(e1rm / (1 + Double(scheme.low + 2) / 30), to: increment, unit: unit))
                return Suggestion(sets: sets, reps: scheme.low, weightKg: next, trend: .weightDown,
                                  reason: "Last time \(lastText). \(SetFormat.kg(next)) should let you reach \(scheme.low)–\(scheme.high) reps.")
            }
            return Suggestion(sets: sets, reps: scheme.low, weightKg: weight, trend: .hold,
                              reason: "You got \(minReps) reps last time. Same \(SetFormat.kg(weight)); aim for \(scheme.low).")
        }

        // In the range: add reps at the same weight.
        if feel >= 5 {
            return Suggestion(sets: sets, reps: max(scheme.low, minReps), weightKg: weight, trend: .hold,
                              reason: "Last time (\(lastText)) felt like a max effort. Same again; aim to make every rep smoother.")
        }
        let target = min(scheme.high, minReps + (feel <= 2 ? 2 : 1))
        let at = weight.map { " at \(SetFormat.kg($0))" } ?? ""
        return Suggestion(sets: sets, reps: target, weightKg: weight, trend: .repsUp,
                          reason: "Last time \(lastText). Same weight; aim for \(target) reps\(at). At \(scheme.high) on every set, the weight goes up.")
    }

    @MainActor
    private static func timed(_ exercise: LibraryExercise, history: [[ExerciseLog]], sets: Int,
                              store: WorkoutLogStore) -> Suggestion {
        let base = exercise.durationSeconds ?? 30
        guard let last = history.first, !last.isEmpty else {
            if let memory = ExercisePreferences.remembered(exercise.name), let seconds = memory.reps {
                return Suggestion(sets: sets, reps: seconds, weightKg: memory.weightKg, trend: .hold,
                                  reason: "You told Milo you last held \(seconds) seconds. Same again to start.")
            }
            return Suggestion(sets: sets, reps: base, weightKg: nil, trend: .new,
                              reason: "First time: hold for \(base) seconds a set.")
        }
        let shortest = last.map(\.reps).min() ?? base
        let feel = last.compactMap(\.feel).max() ?? 3
        let weight = last.compactMap(\.weightKg).max()
        if feel <= 4 && shortest >= base && shortest < 120 {
            let next = min(120, shortest + 5)
            return Suggestion(sets: sets, reps: next, weightKg: weight, trend: .repsUp,
                              reason: "You held \(shortest)s on every set last time. Up to \(next)s.")
        }
        return Suggestion(sets: sets, reps: max(base, shortest), weightKg: weight, trend: .hold,
                          reason: "Last time \(last.setsSummary). Same again.")
    }

    /// Not logged in Milo yet, but it's a preference lift and the user said what they last did
    /// (e.g. 3 × 10 at 18kg): progress from that as if it had been logged.
    private static func fromMemory(_ exercise: LibraryExercise, memory: PreferenceLift, scheme: RepScheme,
                                   sets: Int, unit: WeightUnit) -> Suggestion {
        let reps = memory.reps ?? scheme.low
        let lastText = memory.rememberedText ?? "\(reps) reps"
        let increment = exercise.weightIncrement(in: unit)
        guard let weight = memory.weightKg, weight > 0 else {
            let target = min(reps + 1, 50)
            return Suggestion(sets: sets, reps: target, weightKg: nil, trend: .repsUp,
                              reason: "You told Milo you last did \(lastText). Aim for \(target) reps.")
        }
        if reps >= scheme.high {
            let gridSteps = (unit.fromKg(weight) / increment + 0.001).rounded(.down)
            let next = unit.toKg((gridSteps + 1) * increment)
            return Suggestion(sets: sets, reps: scheme.low, weightKg: next, trend: .weightUp,
                              reason: "You told Milo you last did \(lastText). Up to \(SetFormat.kg(next)); aim for \(scheme.low)+ reps.")
        }
        if reps < scheme.low {
            // Pick the weight that fits the goal's range, with about 2 reps to spare.
            let e1rm = SetFormat.estimatedOneRepMax(reps: reps, weightKg: weight)
            let next = min(weight, round(e1rm / (1 + Double(scheme.low + 2) / 30), to: increment, unit: unit))
            return Suggestion(sets: sets, reps: scheme.low, weightKg: next, trend: next < weight ? .weightDown : .hold,
                              reason: "You told Milo you last did \(lastText). \(SetFormat.kg(next)) should let you reach \(scheme.rangeText) reps.")
        }
        let target = min(scheme.high, reps + 1)
        return Suggestion(sets: sets, reps: target, weightKg: weight, trend: .repsUp,
                          reason: "You told Milo you last did \(lastText). Same weight; aim for \(target) reps.")
    }

    /// No history: estimate from a similar lift the user has done, otherwise ask them to pick a weight.
    @MainActor
    private static func firstTime(_ exercise: LibraryExercise, scheme: RepScheme, sets: Int, unit: WeightUnit,
                                  store: WorkoutLogStore) -> Suggestion {
        if !exercise.equipment.isEmpty, let (relative, e1rm) = relatedOneRepMax(for: exercise, store: store) {
            let weight = round(e1rm / (1 + Double(scheme.low + 2) / 30), to: exercise.weightIncrement(in: unit), unit: unit)
            if weight > 0 {
                return Suggestion(sets: sets, reps: scheme.low, weightKg: weight, trend: .new,
                                  reason: "First time: \(SetFormat.kg(weight)) is estimated from your \(relative). Adjust if it feels off.")
            }
        }
        let reason = exercise.equipment.isEmpty
            ? "First time: aim for \(scheme.rangeText) reps."
            : "First time: pick a weight you could lift about \(scheme.high + 2) times, and aim for \(scheme.rangeText) reps."
        return Suggestion(sets: sets, reps: scheme.low, weightKg: nil, trend: .new, reason: reason)
    }

    /// A one-rep-max estimate for an exercise the user hasn't done, from what they lift on others
    /// for the same muscle group: the most similar one (same main muscle, then same kind of lift,
    /// then same kit), converted between kit (a dumbbell is about 40% of a barbell, per hand) and
    /// between big and small lifts, and trimmed 10%, so a first go starts on the safe side.
    @MainActor
    private static func relatedOneRepMax(for exercise: LibraryExercise, store: WorkoutLogStore) -> (String, Double)? {
        guard let targetLoad = loadFactor(exercise) else { return nil }
        var best: (name: String, e1rm: Double, score: Int)?
        for name in store.loggedExerciseNames where name != exercise.name {
            guard !StretchLibrary.isStretch(name), !CardioLibrary.isCardio(name),
                  let other = ExerciseLibrary.exercise(named: name), other.muscleGroup == exercise.muscleGroup,
                  let otherLoad = loadFactor(other),
                  let e1rm = store.lastPerformance(of: name).compactMap(\.estimatedOneRepMax).max(), e1rm > 0
            else { continue }
            let sameMuscle = other.primaryMuscle == exercise.primaryMuscle
            let sameRole = other.role == exercise.role
            let sameKit = other.equipment.first == exercise.equipment.first
            let score = (sameMuscle ? 4 : 0) + (sameRole ? 2 : 0) + (sameKit ? 1 : 0)
            var estimate = e1rm / otherLoad * targetLoad * roleFactor(exercise.role) / roleFactor(other.role)
            estimate *= 0.9
            if let current = best, current.score > score || (current.score == score && current.e1rm >= estimate) {
                continue
            }
            best = (other.name, estimate, score)
        }
        return best.map { ($0.name, $0.e1rm) }
    }

    /// Roughly how much weight each kind of kit takes for the same effort, against a barbell
    /// (dumbbells and kettlebells per hand). nil for bodyweight and band exercises.
    static func loadFactor(_ exercise: LibraryExercise) -> Double? {
        let kit = Set(exercise.equipment)
        if kit.contains(.dumbbell) || kit.contains(.kettlebell) { return 0.4 }
        if kit.contains(.barbell) || kit.contains(.ezBar) || kit.contains(.trapBar) { return 1 }
        if kit.contains(.smithMachine) { return 0.95 }
        // Leg presses, hack squats and sleds move far more than a squat; upper-body machines about the same.
        if kit.contains(.machine) || kit.contains(.sled) {
            return exercise.isLowerBody && exercise.role == .compound ? 1.6 : 1.1
        }
        // A pulldown or cable row takes about the stack a barbell lift would; a fly or crossover, per handle, less.
        if kit.contains(.cable) { return exercise.role == .compound ? 1 : 0.65 }
        if kit.contains(.landmine) { return 0.6 }
        if kit.contains(.plate) { return 0.35 }
        return nil
    }

    /// Smaller, single-joint lifts take about half the weight of the big lifts for the same muscles.
    static func roleFactor(_ role: ExerciseRole) -> Double {
        role == .compound ? 1 : 0.5
    }

    /// Rounds a weight in kg to the nearest step in the user's unit.
    static func round(_ kg: Double, to step: Double, unit: WeightUnit) -> Double {
        let value = unit.fromKg(kg)
        let rounded = max(0, (value / step).rounded() * step)
        return unit.toKg(rounded)
    }
}

// MARK: - Weekly volume

enum WeeklyVolume {
    /// Hard sets per muscle group in the last 7 days (helper muscles count half; stretches don't count).
    @MainActor
    static func sets(store: WorkoutLogStore, now: Date = Date()) -> [MuscleGroup: Double] {
        var totals: [MuscleGroup: Double] = [:]
        let since = now.addingTimeInterval(-7 * 86_400)
        for log in store.logs where log.date > since && !StretchLibrary.isStretch(log.exerciseName)
            && !CardioLibrary.isCardio(log.exerciseName) {
            guard let exercise = ExerciseLibrary.exercise(named: log.exerciseName) else { continue }
            totals[exercise.muscleGroup, default: 0] += 1
            for group in Set(exercise.secondaryMuscles.compactMap(\.group)).subtracting([exercise.muscleGroup]) {
                totals[group, default: 0] += 0.5
            }
        }
        return totals
    }
}

// MARK: - Lighter weeks

/// A lighter week every so often: offered after five weeks of regular training, or sooner when
/// two or more exercises have stalled.
enum Deload {
    static let untilKey = "deloadUntil"
    static let endedKey = "deloadEnded"
    static let snoozedKey = "deloadSnoozedUntil"

    static var isActive: Bool { Date().timeIntervalSince1970 < UserDefaults.standard.double(forKey: untilKey) }

    static func start(now: Date = Date()) {
        let end = now.addingTimeInterval(7 * 86_400)
        UserDefaults.standard.set(end.timeIntervalSince1970, forKey: untilKey)
        UserDefaults.standard.set(end.timeIntervalSince1970, forKey: endedKey)
    }

    static func snooze(now: Date = Date()) {
        UserDefaults.standard.set(now.addingTimeInterval(7 * 86_400).timeIntervalSince1970, forKey: snoozedKey)
    }

    /// Why a lighter week is due, or nil.
    @MainActor
    static func dueReason(store: WorkoutLogStore, now: Date = Date()) -> String? {
        let defaults = UserDefaults.standard
        guard !isActive, now.timeIntervalSince1970 >= defaults.double(forKey: snoozedKey) else { return nil }
        let since = Date(timeIntervalSince1970: defaults.double(forKey: endedKey))
        let calendar = Calendar(identifier: .iso8601)

        // Weeks with at least two workouts since the last lighter week.
        let finished = store.sessions.filter { !$0.isActive && $0.startedAt > since && !($0.sets ?? []).isEmpty }
        let perWeek = Dictionary(grouping: finished) { calendar.dateInterval(of: .weekOfYear, for: $0.startedAt)?.start ?? $0.startedAt }
        let solidWeeks = perWeek.values.filter { $0.count >= 2 }.count
        if solidWeeks >= 5 {
            return "You've trained hard for \(solidWeeks) weeks. A lighter week now helps you recover and keep progressing."
        }

        // Exercises below their range two sessions running.
        var stalled = 0
        for name in store.loggedExerciseNames.prefix(30) {
            guard let exercise = ExerciseLibrary.exercise(named: name), !exercise.isTimed,
                  !StretchLibrary.isStretch(name), !CardioLibrary.isCardio(name) else { continue }
            let low = Progression.scheme(for: exercise).low
            let recent = store.recentPerformances(of: name, limit: 2)
            if recent.count == 2, recent.allSatisfy({ sets in (sets.map(\.reps).min() ?? low) < low }),
               recent.first?.first?.date ?? .distantPast > since {
                stalled += 1
            }
        }
        if stalled >= 2 {
            return "\(stalled) exercises have stalled. A lighter week often gets things moving again."
        }
        return nil
    }
}
