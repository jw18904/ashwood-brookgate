import Combine
import Foundation
import UserNotifications

/// Counts down rest between sets. Starts automatically when a set is logged,
/// and sends a notification when rest is over if the app is in the background.
@MainActor
final class RestTimer: ObservableObject {
    static let durationOptions = [30, 60, 90, 120, 150, 180, 240, 300]

    @Published private(set) var endDate: Date?
    /// Increments each time a rest period runs out (drives the haptic).
    @Published private(set) var finishedCount = 0
    @Published var durationSeconds: Int {
        didSet { UserDefaults.standard.set(durationSeconds, forKey: Self.durationKey) }
    }

    private static let durationKey = "rest_timer_seconds"
    private static let notificationID = "milo.rest-timer"
    private var task: Task<Void, Never>?
    private var hasRequestedPermission = false

    init() {
        let saved = UserDefaults.standard.integer(forKey: Self.durationKey)
        durationSeconds = saved > 0 ? saved : 90
    }

    var isRunning: Bool { endDate != nil }

    func start() {
        schedule(until: Date().addingTimeInterval(TimeInterval(durationSeconds)))
    }

    func add(seconds: Int) {
        guard let endDate else { return }
        schedule(until: endDate.addingTimeInterval(TimeInterval(seconds)))
    }

    func skip() {
        task?.cancel()
        endDate = nil
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
    }

    static func label(for seconds: Int) -> String {
        seconds < 60 ? "\(seconds) sec" : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private func schedule(until end: Date) {
        endDate = end
        task?.cancel()
        task = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)))
            guard !Task.isCancelled, let self else { return }
            self.endDate = nil
            self.finishedCount += 1
        }
        scheduleNotification(at: end)
    }

    private func scheduleNotification(at end: Date) {
        let center = UNUserNotificationCenter.current()
        let askPermission = !hasRequestedPermission
        hasRequestedPermission = true
        Task {
            if askPermission {
                _ = try? await center.requestAuthorization(options: [.alert, .sound])
            }
            center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
            let interval = end.timeIntervalSinceNow
            guard interval > 1 else { return }
            let content = UNMutableNotificationContent()
            content.title = "Rest over"
            content.body = "Time for your next set."
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: trigger))
        }
    }
}

/// Shows the rest-over notification as a banner even while the app is open.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationPresenter()

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        // The hold timer rings its bell in the app itself, so don't double up.
        notification.request.identifier == "milo.hold-timer" ? [] : [.banner, .sound]
    }
}
