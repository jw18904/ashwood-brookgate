import Foundation

/// One exercise in a routine or workout plan: what you intend to do.
struct PlanItem: Codable, Hashable, Identifiable {
    var id = UUID()
    var exerciseName: String
    var sets: Int
    var reps: Int
    /// nil means bodyweight / no added weight.
    var weightKg: Double?
    /// Neighbouring items with the same ID are done as a superset (see Supersets.swift).
    var supersetID: UUID? = nil

    /// Timed exercises (planks, carries) store seconds in `reps`.
    var isTimed: Bool { ExerciseLibrary.exercise(named: exerciseName)?.isTimed ?? false }

    var setSummary: String { SetFormat.summary(reps: reps, weightKg: weightKg, timed: isTimed) }
}

extension PlanItem {
    /// A new item with sensible defaults (3 sets of 10, no weight).
    init(exercise: LibraryExercise) {
        self.init(exerciseName: exercise.name, sets: 3, reps: exercise.durationSeconds ?? 10, weightKg: nil)
    }
}

/// A workout being set up before it starts.
struct WorkoutDraft: Hashable, Identifiable {
    let id = UUID()
    var name: String
    var items: [PlanItem]
    /// The routine this came from, if any, so changes can be saved back to it.
    var routine: Routine?

    init(name: String, items: [PlanItem]) {
        self.name = name
        self.items = items
        self.routine = nil
    }

    init(routine: Routine) {
        self.name = routine.name
        self.items = routine.items
        self.routine = routine
    }
}

enum SetFormat {
    /// A weight stored in kg, shown in the unit chosen in Settings: "40kg", "88.2lb".
    static func kg(_ kg: Double) -> String {
        let unit = WeightUnit.current
        return unit.fromKg(kg).formatted(.number.precision(.fractionLength(0...unit.maxFractionDigits))) + unit.symbol
    }

    /// "10 reps × 40kg" or "10 reps"; for timed sets "45 sec" or "45 sec × 10kg".
    /// "45 sec", "20 min", "2 min 30 sec".
    static func seconds(_ seconds: Int) -> String {
        guard seconds >= 120 else { return "\(seconds) sec" }
        return seconds % 60 == 0 ? "\(seconds / 60) min" : "\(seconds / 60) min \(seconds % 60) sec"
    }

    /// "45s", "20m", "2m30s".
    static func shortSeconds(_ seconds: Int) -> String {
        guard seconds >= 120 else { return "\(seconds)s" }
        return seconds % 60 == 0 ? "\(seconds / 60)m" : "\(seconds / 60)m\(seconds % 60)s"
    }

    static func summary(reps: Int, weightKg: Double?, timed: Bool = false) -> String {
        let amount = timed ? seconds(reps) : "\(reps) reps"
        guard let weightKg, weightKg > 0 else { return amount }
        return "\(amount) × \(kg(weightKg))"
    }

    /// "10×40kg" or "10"; for timed sets "45s" or "45s×10kg".
    static func short(reps: Int, weightKg: Double?, timed: Bool = false) -> String {
        let amount = timed ? shortSeconds(reps) : "\(reps)"
        guard let weightKg, weightKg > 0 else { return amount }
        return "\(amount)×\(kg(weightKg))"
    }

    /// Epley estimate of the most you could lift for one rep.
    static func estimatedOneRepMax(reps: Int, weightKg: Double) -> Double {
        reps <= 1 ? weightKg : weightKg * (1 + Double(reps) / 30)
    }

    /// Parses a weight typed in the chosen unit, returning kg; empty, zero or invalid means bodyweight (nil).
    static func parseKg(_ text: String) -> Double? {
        guard let value = Double(text.replacingOccurrences(of: ",", with: ".")), value > 0 else { return nil }
        return WeightUnit.current.toKg(value)
    }

    /// Text for a weight field, in the chosen unit: "" for bodyweight, otherwise "42.5".
    static func editable(_ kg: Double?) -> String {
        guard let kg, kg > 0 else { return "" }
        let unit = WeightUnit.current
        return unit.fromKg(kg).formatted(.number.precision(.fractionLength(0...unit.maxFractionDigits)).grouping(.never))
    }

    /// "45 min", "1 hr 5 min".
    static func duration(_ seconds: TimeInterval) -> String {
        Duration.seconds(max(seconds, 60))
            .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }
}

extension Array where Element == ExerciseLog {
    /// "3 × 10 at 40kg" when every set matches, otherwise "10×40kg, 8×42.5kg".
    var setsSummary: String {
        guard let first else { return "" }
        let timed = first.isTimed
        if allSatisfy({ $0.reps == first.reps && $0.weightKg == first.weightKg }) {
            let weight = first.weightKg.map { $0 > 0 ? " at \(SetFormat.kg($0))" : "" } ?? ""
            return "\(count) × \(timed ? SetFormat.shortSeconds(first.reps) : "\(first.reps)")\(weight)"
        }
        return map { SetFormat.short(reps: $0.reps, weightKg: $0.weightKg, timed: timed) }.joined(separator: ", ")
    }

    /// Reps × weight across every set (timed sets, measured in seconds, aren't counted).
    var volumeKg: Double {
        reduce(0) { $0 + ($1.isTimed ? 0 : Double($1.reps) * ($1.weightKg ?? 0)) }
    }
}
