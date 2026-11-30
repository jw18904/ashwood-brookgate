import Foundation

/// The friendly line on the home screen that sums up your last workout,
/// e.g. "Yesterday you smashed legs and set 2 new PRs. What's the plan today?"
enum HomeSummary {
    @MainActor
    static func text(store: WorkoutLogStore, now: Date = Date(), calendar: Calendar = .current) -> String {
        guard let (date, sets) = lastWorkout(store: store) else {
            return "Your first workout starts here. What are we training?"
        }

        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                           to: calendar.startOfDay(for: now)).day ?? 0
        let when: String
        switch days {
        case ...0: when = "Earlier today"
        case 1: when = "Yesterday"
        case 2...6: when = "On \(date.formatted(.dateTime.weekday(.wide)))"
        case 7...30: when = "\(days) days ago"
        default: when = "Back on \(date.formatted(.dateTime.day().month(.wide)))"
        }

        // A different verb from day to day, but stable for the same workout.
        let verbs = ["smashed", "crushed", "hammered", "owned", "torched", "conquered"]
        let dayNumber = calendar.ordinality(of: .day, in: .era, for: date) ?? 0
        let verb = verbs[dayNumber % verbs.count]

        let prs = sets.filter(store.isPersonalRecord).count
        let prText = prs == 0 ? "" : " and set \(prs == 1 ? "a new PR" : "\(prs) new PRs")"

        let followUp: String
        switch days {
        case ...0: followUp = "Going again?"
        case 1...2: followUp = "What's the plan today?"
        case 3...6: followUp = "Ready for the next one?"
        default: followUp = "Time to get back under the bar?"
        }

        return "\(when) you \(verb) \(trainedText(sets))\(prText). \(followUp)"
    }

    /// The most recent finished workout (or, for older entries, the most recent day of logging).
    @MainActor
    private static func lastWorkout(store: WorkoutLogStore) -> (Date, [ExerciseLog])? {
        let session = store.sessions.first { !$0.isActive && !($0.sets ?? []).isEmpty }
        let loose = store.logs.last { $0.session == nil }
        if let session, session.startedAt >= (loose?.date ?? .distantPast) {
            return (session.startedAt, session.loggedSets)
        }
        if let loose {
            return (loose.date, store.looseEntries(on: loose.date))
        }
        return nil
    }

    /// "legs", "chest and triceps": the one or two groups with the most sets.
    private static func trainedText(_ sets: [ExerciseLog]) -> String {
        var counts: [String: Int] = [:]
        var order: [String] = []
        for log in sets where !StretchLibrary.isStretch(log.exerciseName) && !CardioLibrary.isCardio(log.exerciseName) {
            let name: String
            if let group = ExerciseLibrary.exercise(named: log.exerciseName)?.muscleGroup {
                name = group.title.lowercased()
            } else if let type = WorkoutType(rawValue: log.workoutTypeRaw) {
                name = "\(type.title.lowercased()) day"   // entries from before the exercise library
            } else {
                name = log.exerciseName.lowercased()
            }
            if counts[name] == nil { order.append(name) }
            counts[name, default: 0] += 1
        }
        let top = order.sorted { counts[$0]! > counts[$1]! }.prefix(2)
        return top.joined(separator: " and ")
    }
}
