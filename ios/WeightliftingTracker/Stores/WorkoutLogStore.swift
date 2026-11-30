import Combine
import CoreData
import Foundation
import SwiftData

/// Personal bests for one exercise.
struct ExerciseRecords {
    var heaviest: ExerciseLog?
    var bestOneRepMax: ExerciseLog?
    var mostReps: ExerciseLog?
    var totalSets = 0
}

/// One day's performance on an exercise, for progress charts.
struct ProgressPoint: Identifiable {
    var id: Date { day }
    let day: Date
    let topWeight: Double?
    let bestOneRepMax: Double?
    let bestReps: Int
    let summary: String
}

@MainActor
final class WorkoutLogStore: ObservableObject {
    @Published private(set) var logs: [ExerciseLog] = []
    @Published private(set) var sessions: [WorkoutSession] = []
    @Published private(set) var routines: [Routine] = []
    /// Sets that beat the previous best for their exercise.
    @Published private(set) var personalRecordIDs: Set<PersistentIdentifier> = []

    private let container: ModelContainer
    private let context: ModelContext
    private let calendar = Calendar.current

    /// Key the app used before the SwiftData database existed.
    private let legacyStorageKey = "workout_log_entries"

    /// The on-device database. When the app has the iCloud (CloudKit) capability, SwiftData syncs it
    /// to the user's private iCloud database automatically; without it (or when signed out of
    /// iCloud) everything simply stays on the device.
    static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: inMemory,
                                        cloudKitDatabase: inMemory ? .none : .automatic)
        return try ModelContainer(for: ExerciseLog.self, WorkoutSession.self, Routine.self,
                                  configurations: config)
    }

    private var remoteChanges: AnyCancellable?

    init(container: ModelContainer) {
        self.container = container
        self.context = container.mainContext
        migrateLegacyLogsIfNeeded()
        seedPushPullLegsIfNeeded()
        reload()

        // Workouts synced in from the user's other devices: refresh what's on screen.
        remoteChanges = NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange)
            .debounce(for: .milliseconds(500), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                self?.removeDuplicatePushPullLegs()
                self?.reload()
            }
    }

    /// In-memory store for SwiftUI previews.
    convenience init() {
        self.init(container: try! Self.makeContainer(inMemory: true))
    }

    // MARK: - Workouts

    var activeSession: WorkoutSession? { sessions.first { $0.isActive } }

    @discardableResult
    func startWorkout(_ draft: WorkoutDraft) -> WorkoutSession {
        let session = WorkoutSession(name: draft.name, plan: draft.items)
        context.insert(session)
        saveAndReload()
        return session
    }

    func logSet(in session: WorkoutSession, exerciseName: String, setNumber: Int, reps: Int, weightKg: Double?) {
        let log = ExerciseLog(exerciseName: exerciseName, workoutTypeRaw: ExerciseLog.customWorkoutRaw,
                              reps: reps, weightKg: weightKg, setNumber: setNumber)
        context.insert(log)
        log.session = session
        saveAndReload()
    }

    func update(_ log: ExerciseLog, reps: Int, weightKg: Double?) {
        log.reps = reps
        log.weightKg = weightKg
        saveAndReload()
    }

    func delete(_ entry: ExerciseLog) {
        context.delete(entry)
        saveAndReload()
    }

    /// Replaces a workout's plan (after reordering or changing supersets); logged sets are kept.
    func setPlan(_ plan: [PlanItem], for session: WorkoutSession) {
        session.plan = plan.normalizedSupersets()
        saveAndReload()
    }

    func addSet(to session: WorkoutSession, exerciseName: String) {
        var plan = session.plan
        guard let index = plan.firstIndex(where: { $0.exerciseName == exerciseName }) else { return }
        plan[index].sets += 1
        session.plan = plan
        saveAndReload()
    }

    func addExercises(_ exercises: [LibraryExercise], to session: WorkoutSession) {
        let existing = Set(session.plan.map(\.exerciseName))
        session.plan += exercises.filter { !existing.contains($0.name) }.map { exercise in
            var item = PlanItem(exercise: exercise)
            if let advice = Progression.suggest(for: exercise.name, store: self, excluding: session) {
                item.sets = advice.sets
                item.reps = advice.reps
                item.weightKg = advice.weightKg
            }
            return item
        }
        saveAndReload()
    }

    /// Ends a workout. A workout with no logged sets is removed rather than kept empty.
    func finish(_ session: WorkoutSession) {
        if (session.sets ?? []).isEmpty {
            context.delete(session)
        } else {
            session.finishedAt = Date()
        }
        saveAndReload()
    }

    /// Swaps an exercise in a workout for another (e.g. its machine is taken), keeping its place,
    /// set count and superset, with a fresh suggestion for reps and weight.
    func swap(_ exerciseName: String, for exercise: LibraryExercise, in session: WorkoutSession) {
        var plan = session.plan
        guard let index = plan.firstIndex(where: { $0.exerciseName == exerciseName }) else { return }
        var item = PlanItem(exercise: exercise)
        item.sets = plan[index].sets
        item.supersetID = plan[index].supersetID
        if let advice = Progression.suggest(for: exercise.name, store: self, excluding: session,
                                            plannedSets: item.sets) {
            item.sets = advice.sets
            item.reps = advice.reps
            item.weightKg = advice.weightKg
        }
        plan[index] = item
        session.plan = plan
        saveAndReload()
    }

    /// Saves Milo's diary entry for a finished workout.
    func setDiary(_ text: String, for session: WorkoutSession) {
        session.diary = text
        saveAndReload()
    }

    /// Deletes a workout and all its sets.
    func delete(_ session: WorkoutSession) {
        context.delete(session)
        saveAndReload()
    }

    // MARK: - Routines

    var pushPullLegsRoutines: [Routine] { routines.filter(\.isPushPullLegs) }
    var customRoutines: [Routine] { routines.filter { !$0.isPushPullLegs } }

    @discardableResult
    func saveRoutine(name: String, items: [PlanItem]) -> Routine {
        let order = (routines.map(\.sortOrder).max() ?? 0) + 1
        let routine = Routine(name: name, items: items, sortOrder: order)
        context.insert(routine)
        saveAndReload()
        return routine
    }

    func update(_ routine: Routine, items: [PlanItem]) {
        routine.items = items
        saveAndReload()
    }

    func delete(_ routine: Routine) {
        context.delete(routine)
        saveAndReload()
    }

    // MARK: - History

    /// Start-of-day dates on which at least one set was logged.
    var loggedDays: Set<Date> {
        Set(logs.map { calendar.startOfDay(for: $0.date) })
    }

    func sessions(on day: Date) -> [WorkoutSession] {
        sessions.filter { calendar.isDate($0.startedAt, inSameDayAs: day) && !($0.sets ?? []).isEmpty }
            .sorted { $0.startedAt < $1.startedAt }
    }

    /// Entries on `day` that aren't part of a workout session (logged by older versions).
    func looseEntries(on day: Date) -> [ExerciseLog] {
        logs.filter { $0.session == nil && calendar.isDate($0.date, inSameDayAs: day) }
    }

    func isPersonalRecord(_ log: ExerciseLog) -> Bool {
        personalRecordIDs.contains(log.persistentModelID)
    }

    // MARK: - Progress

    /// Every set of an exercise, oldest first.
    func entries(for exerciseName: String) -> [ExerciseLog] {
        logs.filter { $0.exerciseName == exerciseName }
    }

    /// Exercises the user has logged, most recent first.
    var loggedExerciseNames: [String] {
        var seen = Set<String>()
        return logs.reversed().compactMap { seen.insert($0.exerciseName).inserted ? $0.exerciseName : nil }
    }

    /// The sets from the most recent previous time this exercise was done.
    func lastPerformance(of exerciseName: String, excluding session: WorkoutSession? = nil) -> [ExerciseLog] {
        let excluded = session?.persistentModelID
        guard let latest = logs.last(where: {
            $0.exerciseName == exerciseName && ($0.session == nil || $0.session?.persistentModelID != excluded)
        }) else { return [] }
        if let previous = latest.session {
            return previous.sets(for: exerciseName)
        }
        return logs.filter {
            $0.exerciseName == exerciseName && $0.session == nil && calendar.isDate($0.date, inSameDayAs: latest.date)
        }
    }

    /// The sets from the most recent sessions (or, for older entries, days) that included an
    /// exercise, newest first.
    func recentPerformances(of exerciseName: String, excluding session: WorkoutSession? = nil,
                            limit: Int = 2) -> [[ExerciseLog]] {
        let excluded = session?.persistentModelID
        var seen = Set<AnyHashable>()
        var result: [[ExerciseLog]] = []
        for log in logs.reversed() where log.exerciseName == exerciseName {
            if let owner = log.session, owner.persistentModelID == excluded { continue }
            let key: AnyHashable = log.session.map { AnyHashable($0.persistentModelID) }
                ?? AnyHashable(calendar.startOfDay(for: log.date))
            guard seen.insert(key).inserted else { continue }
            result.append(log.session?.sets(for: exerciseName) ?? logs.filter {
                $0.exerciseName == exerciseName && $0.session == nil && calendar.isDate($0.date, inSameDayAs: log.date)
            })
            if result.count == limit { break }
        }
        return result
    }

    /// Saves how an exercise felt (1–5) on its last logged set in a workout.
    func setFeel(_ value: Int, in session: WorkoutSession, exerciseName: String) {
        let sets = session.sets(for: exerciseName)
        guard let last = sets.last else { return }
        for log in sets { log.feel = nil }
        last.feel = value
        saveAndReload()
    }

    /// The heaviest weight used for an exercise in the most recent previous session
    /// (nil if it's never been done, or only with bodyweight).
    func lastWeight(of exerciseName: String, excluding session: WorkoutSession? = nil) -> Double? {
        lastPerformance(of: exerciseName, excluding: session).compactMap(\.weightKg).filter { $0 > 0 }.max()
    }

    /// "Last time (12 Nov): 3 × 10 at 40kg", or nil if never done.
    func lastTimeText(for exerciseName: String, excluding session: WorkoutSession? = nil) -> String? {
        let sets = lastPerformance(of: exerciseName, excluding: session)
        guard let date = sets.first?.date else { return nil }
        return "Last time (\(date.formatted(.dateTime.day().month()))): \(sets.setsSummary)"
    }

    func records(for exerciseName: String) -> ExerciseRecords {
        let entries = entries(for: exerciseName)
        var records = ExerciseRecords(totalSets: entries.count)
        for log in entries {
            if let weight = log.weightKg, weight > 0,
               weight > (records.heaviest?.weightKg ?? 0)
                || (weight == records.heaviest?.weightKg && log.reps > (records.heaviest?.reps ?? 0)) {
                records.heaviest = log
            }
            if let e1rm = log.estimatedOneRepMax, e1rm > (records.bestOneRepMax?.estimatedOneRepMax ?? 0) {
                records.bestOneRepMax = log
            }
            if log.reps > (records.mostReps?.reps ?? 0) {
                records.mostReps = log
            }
        }
        return records
    }

    func progressPoints(for exerciseName: String) -> [ProgressPoint] {
        let byDay = Dictionary(grouping: entries(for: exerciseName)) { calendar.startOfDay(for: $0.date) }
        return byDay.keys.sorted().map { day in
            let sets = byDay[day]!.sorted { ($0.date, $0.setNumber) < ($1.date, $1.setNumber) }
            let weights = sets.compactMap(\.weightKg).filter { $0 > 0 }
            return ProgressPoint(
                day: day,
                topWeight: weights.max(),
                bestOneRepMax: sets.compactMap(\.estimatedOneRepMax).max(),
                bestReps: sets.map(\.reps).max() ?? 0,
                summary: sets.setsSummary
            )
        }
    }

    // MARK: - Persistence

    private func saveAndReload() {
        try? context.save()
        reload()
    }

    private func reload() {
        logs = (try? context.fetch(FetchDescriptor<ExerciseLog>(sortBy: [SortDescriptor(\.date)]))) ?? []
        sessions = (try? context.fetch(FetchDescriptor<WorkoutSession>(
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]))) ?? []
        routines = (try? context.fetch(FetchDescriptor<Routine>(
            sortBy: [SortDescriptor(\.sortOrder), SortDescriptor(\.createdAt)]))) ?? []
        computePersonalRecords()
    }

    /// A set is a PR when it beats every earlier set of the same exercise: heavier weight or a
    /// higher estimated one-rep max (weighted), or more reps (bodyweight). The very first set isn't.
    private func computePersonalRecords() {
        struct Best { var weight = 0.0, oneRepMax = 0.0, bodyweightReps = 0, hasWeighted = false, hasBodyweight = false }
        var bests: [String: Best] = [:]
        var ids = Set<PersistentIdentifier>()
        for log in logs {
            var best = bests[log.exerciseName] ?? Best()
            if let weight = log.weightKg, weight > 0, let e1rm = log.estimatedOneRepMax {
                if best.hasWeighted && (weight > best.weight || e1rm > best.oneRepMax + 0.01) {
                    ids.insert(log.persistentModelID)
                }
                best.weight = max(best.weight, weight)
                best.oneRepMax = max(best.oneRepMax, e1rm)
                best.hasWeighted = true
            } else {
                if best.hasBodyweight && log.reps > best.bodyweightReps {
                    ids.insert(log.persistentModelID)
                }
                best.bodyweightReps = max(best.bodyweightReps, log.reps)
                best.hasBodyweight = true
            }
            bests[log.exerciseName] = best
        }
        personalRecordIDs = ids
    }

    /// Each device creates the built-in Push, Pull and Legs routines on first launch, so after
    /// syncing with another device there can be two of each. Keep the oldest of each name.
    private func removeDuplicatePushPullLegs() {
        let builtIn = ((try? context.fetch(FetchDescriptor<Routine>())) ?? []).filter(\.isPushPullLegs)
        var seen = Set<String>()
        var removed = false
        for routine in builtIn.sorted(by: { $0.createdAt < $1.createdAt }) {
            if seen.insert(routine.name).inserted { continue }
            context.delete(routine)
            removed = true
        }
        if removed { try? context.save() }
    }

    /// Creates the Push, Pull and Legs routines on first launch, from the original
    /// hard-coded workouts (mapped to their exercise-library equivalents).
    /// Only ever once, so routines the user deletes stay deleted.
    private func seedPushPullLegsIfNeeded() {
        let defaults = UserDefaults.standard
        let seededKey = "didSeedPushPullLegsRoutines"
        guard !defaults.bool(forKey: seededKey) else { return }
        defaults.set(true, forKey: seededKey)

        let existing = (try? context.fetch(FetchDescriptor<Routine>())) ?? []
        guard !existing.contains(where: \.isPushPullLegs) else { return }
        let seeds: [(String, [PlanItem])] = [
            ("Push", [
                PlanItem(exerciseName: "Weighted Push-Up", sets: 3, reps: 10, weightKg: nil),
                PlanItem(exerciseName: "Upright Weighted Dip", sets: 3, reps: 10, weightKg: nil),
                PlanItem(exerciseName: "Incline Barbell Bench Press", sets: 3, reps: 10, weightKg: 40),
            ]),
            ("Pull", [
                PlanItem(exerciseName: "Weighted Pull-Up", sets: 3, reps: 5, weightKg: nil),
                PlanItem(exerciseName: "Seated Cable Row", sets: 3, reps: 10, weightKg: nil),
            ]),
            ("Legs", [
                PlanItem(exerciseName: "Leg Press", sets: 3, reps: 10, weightKg: nil),
            ]),
        ]
        for (index, seed) in seeds.enumerated() {
            context.insert(Routine(name: seed.0, items: seed.1, isPushPullLegs: true, sortOrder: index - 100))
        }
        try? context.save()
    }

    /// Copies logs saved in UserDefaults by the earliest version into the database, once.
    private func migrateLegacyLogsIfNeeded() {
        let defaults = UserDefaults.standard
        guard let data = defaults.data(forKey: legacyStorageKey) else { return }

        if let legacy = try? JSONDecoder().decode([LogEntry].self, from: data) {
            for entry in legacy {
                let exercise = entry.workoutType.exercises.first { $0.name == entry.exerciseName }
                context.insert(ExerciseLog(
                    exerciseName: entry.exerciseName,
                    workoutTypeRaw: entry.workoutType.rawValue,
                    reps: exercise?.reps ?? 0,
                    weightKg: exercise?.weightKg,
                    date: entry.date
                ))
            }
            guard (try? context.save()) != nil else { return }
        }
        defaults.removeObject(forKey: legacyStorageKey)
    }
}
