import Foundation

/// What the user is training for. Saved now; later it will shape the default sets, reps and weights.
enum TrainingGoal: String, CaseIterable, Identifiable {
    case volume, lean, strength

    var id: String { rawValue }

    var title: String {
        switch self {
        case .volume: return "Build volume"
        case .lean: return "Get lean"
        case .strength: return "Get stronger"
        }
    }

    var detail: String {
        switch self {
        case .volume: return "Bigger muscles: more sets and higher reps at a moderate weight."
        case .lean: return "Burn more, rest less: lighter weights, more reps, shorter rests."
        case .strength: return "Lift heavier: fewer reps at a heavier weight, longer rests."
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
    static let cooldownEnabledKey = "cooldownEnabled"
    /// The chosen cool-down stretches' IDs, comma-separated.
    static let cooldownKey = "cooldownStretchIDs"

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

    /// The cool-down stretches to add to the end of each workout (empty if turned off).
    static func cooldownItems(defaults: UserDefaults = .standard) -> [PlanItem] {
        guard defaults.bool(forKey: cooldownEnabledKey) else { return [] }
        let ids = (defaults.string(forKey: cooldownKey) ?? "").split(separator: ",").map(String.init)
        return StretchLibrary.planItems(for: ids.compactMap(StretchLibrary.stretch(id:)))
    }
}
