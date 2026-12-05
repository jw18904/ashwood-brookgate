import Foundation

/// How many days in a row something has been logged, by calendar day.
///
/// The streak counts back day by day from the most recent day with a logged set. It stays alive
/// as long as that day is today or yesterday, so training on Friday keeps it going all of
/// Saturday; it's only lost (zero) once a whole calendar day has passed with nothing logged,
/// i.e. at midnight at the end of the day after the last workout.
enum Streak {
    static func days(logDates: [Date], now: Date = .now, calendar: Calendar = .current) -> Int {
        guard let last = logDates.max() else { return 0 }
        let today = calendar.startOfDay(for: now)
        let lastDay = calendar.startOfDay(for: last)
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
              lastDay >= yesterday else { return 0 }
        let loggedDays = Set(logDates.map(calendar.startOfDay))
        var day = lastDay
        var count = 0
        while loggedDays.contains(day) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }

    /// "Streak: 1 day", "Streak: 5 days".
    static func label(_ days: Int) -> String {
        "Streak: \(days) \(days == 1 ? "day" : "days")"
    }
}
