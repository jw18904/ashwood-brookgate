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
