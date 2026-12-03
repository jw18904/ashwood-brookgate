import Foundation

enum Muscle: String, Codable, CaseIterable, Identifiable, Hashable {
    case chest, back, shoulders, biceps, triceps, quads, hamstrings, glutes, calves, core
    case forearms, traps, lowerBack, adductors, abductors

    var id: String { rawValue }

    var title: String {
        switch self {
        case .core: return "Abs"
        case .lowerBack: return "Lower Back"
        default: return rawValue.capitalized
        }
    }

    /// The muscle group this muscle belongs to (nil for forearms, which aren't in a group).
    var group: MuscleGroup? {
        switch self {
        case .shoulders: return .shoulders
        case .chest: return .chest
        case .core: return .abs
        case .quads, .hamstrings, .glutes, .calves, .adductors, .abductors: return .legs
        case .biceps: return .biceps
        case .triceps: return .triceps
        case .back, .traps, .lowerBack: return .back
        case .forearms: return nil
        }
    }
}

/// The groups used to choose and browse exercises.
enum MuscleGroup: String, Codable, CaseIterable, Identifiable, Hashable {
    case shoulders, chest, abs, legs, biceps, triceps, back

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum Equipment: String, Codable, CaseIterable, Identifiable, Hashable {
    case barbell, dumbbell, kettlebell, ezBar, trapBar, cable, machine
    case smithMachine, bench, plate, landmine, pullUpBar, dipStation, resistanceBand, sled, abWheel

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ezBar: return "EZ Bar"
        case .trapBar: return "Trap Bar"
        case .smithMachine: return "Smith Machine"
        case .pullUpBar: return "Pull-Up Bar"
        case .dipStation: return "Dip Station"
        case .cable: return "Cable Machine"
        case .plate: return "Weight Plate"
        case .resistanceBand: return "Resistance Band"
        case .abWheel: return "Ab Wheel"
        default: return rawValue.capitalized
        }
    }
}

/// One exercise from the built-in library (Resources/exercises.json).
struct LibraryExercise: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    /// The group this exercise is listed under (from its primary muscle).
    let muscleGroup: MuscleGroup
    let primaryMuscle: Muscle
    let secondaryMuscles: [Muscle]
    let equipment: [Equipment]
    /// The equipment setups this exercise can be done with on their own ("works with").
    let kits: [EquipmentKit]
    /// For exercises done for time (planks, wall sits, carries): the default seconds per set.
    let durationSeconds: Int?
    let instructions: String

    var isTimed: Bool { durationSeconds != nil }

    /// "Barbell · Bench", or "Bodyweight" when no equipment is needed.
    var equipmentSummary: String {
        if id.hasPrefix("cardio-") { return "Cardio" }
        return equipment.isEmpty ? "Bodyweight" : equipment.map(\.title).joined(separator: " · ")
    }

    func matches(_ query: String) -> Bool {
        searchRank(query) != nil
    }

    /// How well this exercise matches a search, lower is better; nil if it doesn't match.
    /// Every word typed must match somewhere. Matches in the name come first (the name starting
    /// with the search, then the search as a phrase inside the name, then each word starting a
    /// word in the name, then anywhere in the name), then
    /// matches on the muscles worked, then matches only on the equipment (e.g. "machine" finds
    /// Machine Chest Press before Cable Crossover, which uses a cable machine).
    func searchRank(_ query: String) -> Int? {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return 0 }
        let words = q.split(whereSeparator: \.isWhitespace).map(String.init)

        let muscles = [muscleGroup.title, primaryMuscle.title] + secondaryMuscles.map(\.title)
        let equipmentWords = equipment.isEmpty ? ["Bodyweight"] : equipment.map(\.title)
        func inName(_ word: String) -> Bool { name.localizedCaseInsensitiveContains(word) }
        func inMuscles(_ word: String) -> Bool { muscles.contains { $0.localizedCaseInsensitiveContains(word) } }
        func inEquipment(_ word: String) -> Bool { equipmentWords.contains { $0.localizedCaseInsensitiveContains(word) } }

        if words.allSatisfy(inName) {
            let lowerName = name.lowercased(), phrase = words.joined(separator: " ").lowercased()
            if lowerName.hasPrefix(phrase) { return 0 }
            // The words typed, together and in order, at the start of a word: "leg raise"
            // finds Hanging Leg Raise before Single-Leg Calf Raise.
            if lowerName.contains(" " + phrase) || lowerName.contains("-" + phrase) { return 1 }
            let nameWords = lowerName.split { !$0.isLetter && !$0.isNumber }
            let atWordStart = words.allSatisfy { word in nameWords.contains { $0.hasPrefix(word.lowercased()) } }
            return atWordStart ? 2 : 3
        }
        if words.allSatisfy({ inName($0) || inMuscles($0) }) { return 4 }
        if words.allSatisfy({ inName($0) || inMuscles($0) || inEquipment($0) }) { return 5 }
        return nil
    }
}

enum ExerciseLibrary {
    /// The exercises that match a search, best matches first (see `searchRank`); ties keep
    /// their library order.
    static func search(_ query: String, in exercises: [LibraryExercise]) -> [LibraryExercise] {
        exercises.enumerated()
            .compactMap { index, exercise in exercise.searchRank(query).map { (rank: $0, index: index, exercise: exercise) } }
            .sorted { ($0.rank, $0.index) < ($1.rank, $1.index) }
            .map(\.exercise)
    }

    static let all: [LibraryExercise] = load()

    private static let byID: [String: LibraryExercise] =
        Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    private static let byName: [String: LibraryExercise] =
        Dictionary(uniqueKeysWithValues: all.map { ($0.name, $0) })

    /// Also finds the cool-down stretches (kept out of `all`, so they're never suggested as exercises).
    static func exercise(id: String) -> LibraryExercise? { byID[id] ?? StretchLibrary.stretch(id: id) ?? CardioLibrary.machine(id: id) }

    static func exercise(named name: String) -> LibraryExercise? { byName[name] ?? StretchLibrary.stretch(named: name) ?? CardioLibrary.machine(named: name) }

    static func exercises(in group: MuscleGroup) -> [LibraryExercise] {
        all.filter { $0.muscleGroup == group }
    }

    /// Exercises in the order to browse them: preference lifts first, then the ones done most
    /// (total reps logged; for timed exercises each set counts as one), then A to Z. With no
    /// preference lifts or history, that's simply A to Z.
    @MainActor
    static func ranked(_ exercises: [LibraryExercise], store: WorkoutLogStore) -> [LibraryExercise] {
        let preferred = Set(ExercisePreferences.lifts.map(\.exerciseID))
        var done: [String: Int] = [:]
        for log in store.logs {
            done[log.exerciseName, default: 0] += log.isTimed ? 1 : log.reps
        }
        return exercises.sorted { a, b in
            let aPreferred = preferred.contains(a.id), bPreferred = preferred.contains(b.id)
            if aPreferred != bPreferred { return aPreferred }
            let aDone = done[a.name] ?? 0, bDone = done[b.name] ?? 0
            if aDone != bDone { return aDone > bDone }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    private static func load() -> [LibraryExercise] {
        guard let url = Bundle.main.url(forResource: "exercises", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([LibraryExercise].self, from: data) else {
            assertionFailure("exercises.json is missing or invalid")
            return []
        }
        return list
    }
}
