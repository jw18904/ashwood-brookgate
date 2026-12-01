import Foundation

/// What the user is training for: a point on the strength–size scale. It sets each exercise's
/// rep range and rest (see `TrainingGoal.scheme(for:)`).
enum TrainingGoal: String, CaseIterable, Identifiable {
    case strength, balanced, size

    var id: String { rawValue }

    var title: String {
        switch self {
        case .strength: return "Strength"
        case .balanced: return "Balanced"
        case .size: return "Size"
        }
    }

    var detail: String {
        switch self {
        case .strength: return "Lift heavier: 4–6 reps on big lifts, longer rests."
        case .balanced: return "A bit of both: 6–8 reps on big lifts, 8–12 on the rest."
        case .size: return "Build muscle: 8–12 reps on big lifts, up to 15 on the rest."
        }
    }

    /// The saved goal. Older answers map across ("Build volume" → Size, "Get lean" → Balanced).
    static var current: TrainingGoal { from(UserDefaults.standard.string(forKey: UserProfile.goalKey) ?? "") }

    static func from(_ raw: String) -> TrainingGoal {
        switch raw {
        case "strength": return .strength
        case "size", "volume": return .size
        default: return .balanced
        }
    }
}

/// Answers from the welcome flow, kept in UserDefaults (read in views with @AppStorage).
enum UserProfile {
    static let completedKey = "hasCompletedOnboarding"
    static let firstNameKey = "userFirstName"
    static let daysPerWeekKey = "trainingDaysPerWeek"
    /// Calendar weekday numbers, comma-separated (1 = Sunday, 2 = Monday … 7 = Saturday).
    static let trainingDaysKey = "trainingDays"
    static let goalKey = "trainingGoal"
    /// Losing fat: weights stay heavy, rests a little shorter.
    static let cuttingKey = "isCutting"
    static let cooldownEnabledKey = "cooldownEnabled"
    /// The chosen cool-down stretches' IDs, comma-separated.
    static let cooldownKey = "cooldownStretchIDs"
    static let cardioEnabledKey = "cardioEnabled"
    /// The chosen machine's ID (see CardioLibrary).
    static let cardioMachineKey = "cardioMachine"
    static let cardioMinutesKey = "cardioMinutes"
    /// "before" or "after" the lifting.
    static let cardioPlacementKey = "cardioPlacement"

    /// Launch argument that shows the welcome flow again (tick it in Xcode: Product > Scheme >
    /// Edit Scheme > Run > Arguments). Your workouts and routines are kept.
    static let showWelcomeArgument = "-MiloShowWelcome"

    /// Monday first.
    static let weekdayOrder = [2, 3, 4, 5, 6, 7, 1]

    /// Sensible, spread-out days for a number of sessions a week.
    static func defaultDays(perWeek count: Int) -> Set<Int> {
        switch count {
        case 1: return [2]
        case 2: return [2, 5]
        case 3: return [2, 4, 6]
        case 4: return [2, 3, 5, 6]
        case 5: return [2, 3, 4, 5, 6]
        case 6: return [2, 3, 4, 5, 6, 7]
        default: return Set(weekdayOrder)
        }
    }

    static func encodeDays(_ days: Set<Int>) -> String {
        weekdayOrder.filter(days.contains).map(String.init).joined(separator: ",")
    }

    /// The cardio block to add to each workout, and where (nil if turned off).
    static func cardioItem(defaults: UserDefaults = .standard) -> (item: PlanItem, placement: CardioPlacement)? {
        guard defaults.bool(forKey: cardioEnabledKey) else { return nil }
        let machine = CardioLibrary.machine(id: defaults.string(forKey: cardioMachineKey) ?? "") ?? CardioLibrary.all[0]
        let minutes = defaults.object(forKey: cardioMinutesKey) as? Int ?? CardioLibrary.defaultMinutes
        let placement = CardioPlacement(rawValue: defaults.string(forKey: cardioPlacementKey) ?? "") ?? .after
        return (CardioLibrary.planItem(for: machine, minutes: minutes), placement)
    }

    /// The cool-down stretches to add to the end of each workout (empty if turned off).
    static func cooldownItems(defaults: UserDefaults = .standard) -> [PlanItem] {
        guard defaults.bool(forKey: cooldownEnabledKey) else { return [] }
        let ids = (defaults.string(forKey: cooldownKey) ?? "").split(separator: ",").map(String.init)
        return StretchLibrary.planItems(for: ids.compactMap { StretchLibrary.stretch(id: $0) })
    }
}
