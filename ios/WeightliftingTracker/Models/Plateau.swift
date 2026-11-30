import Foundation

/// A lift that has stopped improving, or looks about to.
struct PlateauAlert: Identifiable {
    enum Kind { case stalled, stalling }

    let exerciseName: String
    let kind: Kind
    /// Sessions since the last new best.
    let sessions: Int
    let message: String
    let idea: String

    var id: String { exerciseName }
}

/// Spots plateaus from the user's own history. Each session is scored by its best estimated
/// one-rep max (or most reps, for bodyweight moves):
/// - stalled: no new best (a gain of over 1%) in the last 3 or more sessions;
/// - stalling: no new best in the last 2, and both felt hard (4 or 5 out of 5), so it's likely
///   to stall next.
/// Only lifts done at least 4 times in the last 8 weeks, and in the last 3 weeks, are checked.
enum Plateau {
    static let snoozePrefix = "plateauSnoozedUntil."
    private static let day: TimeInterval = 24 * 60 * 60

    @MainActor
    static func alerts(store: WorkoutLogStore, limit: Int = 2, now: Date = .now) -> [PlateauAlert] {
        guard !Deload.isActive else { return [] }
        return Array(store.loggedExerciseNames.lazy.compactMap { check($0, store: store, now: now) }.prefix(limit))
    }

    @MainActor
    static func check(_ name: String, store: WorkoutLogStore, now: Date = .now) -> PlateauAlert? {
        guard !StretchLibrary.isStretch(name), !CardioLibrary.isCardio(name),
              let exercise = ExerciseLibrary.exercise(named: name), !exercise.isTimed else { return nil }
        if let until = UserDefaults.standard.object(forKey: snoozePrefix + name) as? Date, until > now { return nil }

        let performances = Array(store.recentPerformances(of: name, limit: 12)
            .filter { now.timeIntervalSince($0.first?.date ?? .distantPast) < 56 * day }
            .reversed())   // oldest first
        guard performances.count >= 4, let latest = performances.last?.first?.date,
              now.timeIntervalSince(latest) < 21 * day else { return nil }

        let scores = performances.map(score)
        var best = scores[0]
        var sinceBest = 0
        for value in scores.dropFirst() {
            if value > best * 1.01 {
                sinceBest = 0
            } else {
                sinceBest += 1
            }
            best = max(best, value)
        }

        let lastFeels = performances.suffix(2).compactMap { $0.compactMap(\.feel).last }
        let feelingHard = lastFeels.count == 2 && lastFeels.allSatisfy { $0 >= 4 }

        if sinceBest >= 3 {
            let variation = ExerciseSwap.alternatives(for: name, store: store, limit: 1).first
            return PlateauAlert(
                exerciseName: name, kind: .stalled, sessions: sinceBest,
                message: "No new best on \(name) in your last \(sinceBest) sessions.",
                idea: variation.map { "Swap it for \($0.name) for 3–4 weeks, then come back to it fresh." }
                    ?? "Try a different rep range for a few weeks, like heavier sets of 5–6, then come back to it.")
        }
        if sinceBest >= 2 && feelingHard {
            return PlateauAlert(
                exerciseName: name, kind: .stalling, sessions: sinceBest,
                message: "\(name) has felt hard two sessions running without moving up.",
                idea: "Hold the weight and chase one more rep next time, rather than adding weight. Sleep and food count too.")
        }
        return nil
    }

    /// Hides an exercise's alert for two weeks.
    static func snooze(_ name: String, now: Date = .now) {
        UserDefaults.standard.set(now.addingTimeInterval(14 * day), forKey: snoozePrefix + name)
    }

    private static func score(_ sets: [ExerciseLog]) -> Double {
        if let best = sets.compactMap(\.estimatedOneRepMax).max() { return best }
        return Double(sets.map(\.reps).max() ?? 0)
    }
}
