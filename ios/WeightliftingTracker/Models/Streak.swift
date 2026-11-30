import Foundation

/// How many days in a row something has been logged.
///
/// The streak counts back day by day from the most recent logged set. It's lost (zero) once
/// nothing has been logged for 24 hours.
enum Streak {
    static let graceInterval: TimeInterval = 24 * 60 * 60

    static func days(logDates: [Date], now: Date = .now, calendar: Calendar = .current) -> Int {
        guard let last = logDates.max(), now.timeIntervalSince(last) < graceInterval else { return 0 }
        let loggedDays = Set(logDates.map(calendar.startOfDay))
        var day = calendar.startOfDay(for: last)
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
