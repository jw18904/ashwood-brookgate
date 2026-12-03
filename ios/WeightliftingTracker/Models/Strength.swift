import Foundation

/// Strength from the workout log, for the charts on History:
/// - an estimated one-rep max (e1RM) per lift per session: the Epley formula on the best set,
///   counting the reps the user had left (from their "how did that feel" rating) on the last set;
/// - a strength score per muscle group: the strongest recent lift for it, converted to a barbell
///   equivalent so dumbbell, cable and machine lifts count too;
/// - relative strength: either one divided by the user's bodyweight.
enum Strength {
    /// The user's bodyweight in kg (0 when not given).
    static let bodyweightKey = "bodyweightKg"

    static var bodyweightKg: Double? {
        let kg = UserDefaults.standard.double(forKey: bodyweightKey)
        return kg > 0 ? kg : nil
    }

    // MARK: Bodyweight over time

    /// Every bodyweight given, with its date (one per day), as JSON: relative strength on a past
    /// day uses the bodyweight then.
    static let bodyweightHistoryKey = "bodyweightHistory"

    struct BodyweightEntry: Codable {
        let date: Date
        let kg: Double
    }

    static var bodyweightHistory: [BodyweightEntry] {
        guard let data = UserDefaults.standard.data(forKey: bodyweightHistoryKey),
              let entries = try? JSONDecoder().decode([BodyweightEntry].self, from: data) else { return [] }
        return entries
    }

    /// Saves the current bodyweight (0 clears it) and adds it to the history.
    static func setBodyweight(_ kg: Double, on date: Date = .now) {
        UserDefaults.standard.set(kg, forKey: bodyweightKey)
        guard kg > 0 else { return }
        var history = bodyweightHistory
        if let last = history.last, Calendar.current.isDate(last.date, inSameDayAs: date) { history.removeLast() }
        history.append(BodyweightEntry(date: date, kg: kg))
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: bodyweightHistoryKey)
        }
    }

    /// Bodyweight on a day: the latest given by then, else the earliest known, else the current one.
    static func bodyweight(on day: Date) -> Double? {
        let history = bodyweightHistory
        let endOfDay = Calendar.current.startOfDay(for: day).addingTimeInterval(86_399)
        return (history.last { $0.date <= endOfDay } ?? history.first)?.kg ?? bodyweightKg
    }

    /// Reps left in the tank for a 1–5 feel rating (1: 5+ left … 5: nothing left). Unrated: none.
    static func repsInReserve(feel: Int?) -> Double {
        switch feel {
        case 1: return 5
        case 2: return 3.5
        case 3: return 2
        case 4: return 1
        default: return 0
        }
    }

    /// Epley: the most you could likely lift once, from a weight lifted for some reps.
    static func epley(_ kg: Double, reps: Double) -> Double {
        reps <= 1 ? kg : kg * (1 + reps / 30)
    }

    /// The e1RM from one session's sets of an exercise (nil for bodyweight or timed sets). Sets of
    /// more than 12 reps only count if there's nothing lower: the estimate gets unreliable past that.
    static func oneRepMax(of sets: [ExerciseLog]) -> Double? {
        let weighted = sets.filter { ($0.weightKg ?? 0) > 0 }
        guard !weighted.isEmpty, !(sets.first?.isTimed ?? false) else { return nil }
        let reserve = repsInReserve(feel: sets.compactMap(\.feel).last)
        let lastSet = sets.max { ($0.setNumber, $0.date) < ($1.setNumber, $1.date) }
        let usable = weighted.filter { $0.reps <= 12 }
        return (usable.isEmpty ? weighted : usable).map { set in
            epley(set.weightKg ?? 0, reps: Double(set.reps) + (set === lastSet ? reserve : 0))
        }.max()
    }

    struct Point: Identifiable, Hashable {
        let day: Date
        let kg: Double
        var id: Date { day }
    }

    /// A lift's e1RM for each day it was done, oldest first.
    @MainActor
    static func trend(for name: String, store: WorkoutLogStore) -> [Point] {
        let calendar = Calendar.current
        let byDay = Dictionary(grouping: store.entries(for: name)) { calendar.startOfDay(for: $0.date) }
        return byDay.compactMap { day, sets in oneRepMax(of: sets).map { Point(day: day, kg: $0) } }
            .sorted { $0.day < $1.day }
    }

    /// Weighted lifts done on at least two days, most-done first.
    @MainActor
    static func trackedLifts(store: WorkoutLogStore) -> [String] {
        var days: [(name: String, count: Int)] = []
        for name in store.loggedExerciseNames where !StretchLibrary.isStretch(name) && !CardioLibrary.isCardio(name) {
            let count = trend(for: name, store: store).count
            if count >= 2 { days.append((name, count)) }
        }
        days.sort { a, b in a.count != b.count ? a.count > b.count : a.name < b.name }
        return days.map { $0.name }
    }

    struct GroupScore: Identifiable {
        let group: MuscleGroup
        /// Barbell-equivalent e1RM in kg: the best in the last 8 weeks.
        let kg: Double
        /// Against the best in the 8 weeks before that, as a fraction (0.06 = 6% stronger).
        let change: Double?
        /// The lift the score comes from.
        let lift: String
        var id: MuscleGroup { group }
    }

    static let window: TimeInterval = 56 * 86_400

    // MARK: Strength index per muscle group

    struct IndexPoint: Identifiable, Hashable {
        let day: Date
        let value: Double
        var id: Date { day }
    }

    struct GroupIndex: Identifiable {
        let group: MuscleGroup
        /// 100 at the group's first session, then moving with its lifts.
        let points: [IndexPoint]
        var id: MuscleGroup { group }
    }

    /// How much each muscle counts in its group's index: for legs and back, bigger muscles count
    /// more; other groups have one main muscle.
    static func muscleWeight(_ muscle: Muscle) -> Double {
        switch muscle {
        case .quads: return 0.30
        case .glutes, .hamstrings: return 0.25
        case .calves: return 0.10
        case .adductors, .abductors: return 0.05
        case .back: return 0.60
        case .traps, .lowerBack: return 0.20
        default: return 1
        }
    }

    /// A strength index for each muscle group: 100 at its first session. Each lift is measured by
    /// its estimated one-rep max relative to bodyweight on the day (or as it is, with no bodyweight).
    /// The index is chain-linked: each day the group is trained, it moves by the weighted average
    /// change (a geometric mean) of the lifts done that day since each was last done. A muscle's
    /// weight (see `muscleWeight`) is shared between its lifts that day. A lift done for the first
    /// time just joins in, so adding new exercises doesn't move the index.
    @MainActor
    static func groupIndices(store: WorkoutLogStore) -> [GroupIndex] {
        let relative = bodyweightKg != nil || !bodyweightHistory.isEmpty
        var series: [(exercise: LibraryExercise, points: [Point])] = []
        for name in store.loggedExerciseNames where !StretchLibrary.isStretch(name) && !CardioLibrary.isCardio(name) {
            guard let exercise = ExerciseLibrary.exercise(named: name) else { continue }
            var points = trend(for: name, store: store)
            if relative {
                points = points.compactMap { point in
                    bodyweight(on: point.day).map { Point(day: point.day, kg: point.kg / $0) }
                }
            }
            if !points.isEmpty { series.append((exercise, points)) }
        }
        return MuscleGroup.allCases.compactMap { group in
            let inGroup = series.filter { $0.exercise.muscleGroup == group }
            guard !inGroup.isEmpty else { return nil }
            let days = Set(inGroup.flatMap { $0.points.map(\.day) }).sorted()
            var index = 100.0
            var last: [String: Double] = [:]
            var points: [IndexPoint] = []
            for day in days {
                var today: [(exercise: LibraryExercise, value: Double)] = []
                for entry in inGroup {
                    if let point = entry.points.first(where: { $0.day == day }) {
                        today.append((entry.exercise, point.kg))
                    }
                }
                let comparable = today.filter { (last[$0.exercise.name] ?? 0) > 0 && $0.value > 0 }
                var perMuscle: [Muscle: Int] = [:]
                for entry in comparable { perMuscle[entry.exercise.primaryMuscle, default: 0] += 1 }
                var totalWeight = 0.0
                var weightedLogChange = 0.0
                for entry in comparable {
                    let muscle = entry.exercise.primaryMuscle
                    let weight = muscleWeight(muscle) / Double(perMuscle[muscle] ?? 1)
                    totalWeight += weight
                    weightedLogChange += weight * log(entry.value / (last[entry.exercise.name] ?? entry.value))
                }
                if totalWeight > 0 { index *= exp(weightedLogChange / totalWeight) }
                for entry in today { last[entry.exercise.name] = entry.value }
                points.append(IndexPoint(day: day, value: index))
            }
            return GroupIndex(group: group, points: points)
        }
    }

    /// A score for each muscle group trained with weights in the last 8 weeks.
    @MainActor
    static func groupScores(store: WorkoutLogStore, now: Date = .now) -> [GroupScore] {
        var best: [MuscleGroup: (kg: Double, lift: String)] = [:]
        var before: [MuscleGroup: Double] = [:]
        for name in store.loggedExerciseNames {
            guard !StretchLibrary.isStretch(name), !CardioLibrary.isCardio(name),
                  let exercise = ExerciseLibrary.exercise(named: name),
                  let load = Progression.loadFactor(exercise) else { continue }
            let toBarbell = 1 / (load * Progression.roleFactor(exercise.role))
            for point in trend(for: name, store: store) {
                let age = now.timeIntervalSince(point.day)
                let kg = point.kg * toBarbell
                if age <= window {
                    if kg > best[exercise.muscleGroup]?.kg ?? 0 { best[exercise.muscleGroup] = (kg, name) }
                } else if age <= 2 * window {
                    before[exercise.muscleGroup] = max(before[exercise.muscleGroup] ?? 0, kg)
                }
            }
        }
        return MuscleGroup.allCases.compactMap { group in
            guard let recent = best[group] else { return nil }
            return GroupScore(group: group, kg: recent.kg,
                              change: before[group].map { (recent.kg - $0) / $0 }, lift: recent.lift)
        }
    }
}
