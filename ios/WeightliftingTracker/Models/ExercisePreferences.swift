import Foundation

/// A favourite lift (a "preference lift"). Milo puts at least one in every workout he makes, and
/// they come up three times as often as other exercises. It can carry what the user remembers
/// doing last time, which sets their first suggestion before they've logged it in Milo.
struct PreferenceLift: Codable, Hashable, Identifiable {
    var exerciseID: String
    /// What they remember doing last time (nil if they don't). Timed exercises keep seconds in `reps`.
    var sets: Int?
    var reps: Int?
    /// nil means bodyweight.
    var weightKg: Double?

    var id: String { exerciseID }
    var exercise: LibraryExercise? { ExerciseLibrary.exercise(id: exerciseID) }
    var remembers: Bool { sets != nil && reps != nil }

    /// "3 × 10 at 18kg" (or "3 × 45 sec"), or nil if nothing's remembered.
    var rememberedText: String? {
        guard let sets, let reps else { return nil }
        let amount = exercise?.isTimed == true ? SetFormat.seconds(reps) : "\(reps)"
        let weight = weightKg.map { $0 > 0 ? " at \(SetFormat.kg($0))" : "" } ?? ""
        return "\(sets) × \(amount)\(weight)"
    }
}

/// The user's exercise likes and dislikes, kept in UserDefaults (views read them with @AppStorage):
/// preference lifts, and exercises Milo should never put in the workouts he makes.
/// An exercise can't be both: adding it to one list takes it off the other.
enum ExercisePreferences {
    /// The preference lifts, as JSON.
    static let liftsKey = "preferenceLifts"
    /// Exercise IDs, comma-separated.
    static let neverKey = "neverExerciseIDs"
    /// How many times as likely a preference lift is to come up in Milo's workouts.
    static let weight = 3.0

    static func lifts(from text: String) -> [PreferenceLift] {
        guard let data = text.data(using: .utf8),
              let lifts = try? JSONDecoder().decode([PreferenceLift].self, from: data) else { return [] }
        return lifts
    }

    static func never(from text: String) -> Set<String> {
        Set(text.split(separator: ",").map(String.init))
    }

    static var lifts: [PreferenceLift] { lifts(from: UserDefaults.standard.string(forKey: liftsKey) ?? "") }
    static var neverIDs: Set<String> { never(from: UserDefaults.standard.string(forKey: neverKey) ?? "") }

    static func isPreferred(_ exercise: LibraryExercise) -> Bool { lifts.contains { $0.exerciseID == exercise.id } }
    static func isNever(_ exercise: LibraryExercise) -> Bool { neverIDs.contains(exercise.id) }

    /// Only exercises from the main library can be preferred or banned (not stretches or cardio).
    static func applies(to name: String) -> Bool {
        !StretchLibrary.isStretch(name) && !CardioLibrary.isCardio(name) && ExerciseLibrary.exercise(named: name) != nil
    }

    static func saveLifts(_ lifts: [PreferenceLift]) {
        let data = (try? JSONEncoder().encode(lifts)) ?? Data()
        UserDefaults.standard.set(String(decoding: data, as: UTF8.self), forKey: liftsKey)
    }

    private static func saveNever(_ ids: Set<String>) {
        UserDefaults.standard.set(ids.sorted().joined(separator: ","), forKey: neverKey)
    }

    /// Adds or removes a preference lift (adding one takes it off the never list).
    static func setPreferred(_ on: Bool, _ exercise: LibraryExercise) {
        var current = lifts.filter { $0.exerciseID != exercise.id }
        if on {
            current.append(PreferenceLift(exerciseID: exercise.id))
            saveNever(neverIDs.subtracting([exercise.id]))
        }
        saveLifts(current)
    }

    /// Adds or removes an exercise from the never list (adding one takes it off the preference lifts).
    static func setNever(_ on: Bool, _ exercise: LibraryExercise) {
        var ids = neverIDs
        if on {
            ids.insert(exercise.id)
            saveLifts(lifts.filter { $0.exerciseID != exercise.id })
        } else {
            ids.remove(exercise.id)
        }
        saveNever(ids)
    }

    /// What the user remembers doing last time on a preference lift, if they said.
    static func remembered(_ name: String) -> PreferenceLift? {
        guard let exercise = ExerciseLibrary.exercise(named: name) else { return nil }
        return lifts.first { $0.exerciseID == exercise.id && $0.remembers }
    }
}
