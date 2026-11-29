import AVFoundation
import Combine
import Foundation
import UserNotifications

/// Counts down a timed set (planks, wall sits, carries) and rings a bell when time's up.
/// If the app is in the background, a notification rings the same bell.
@MainActor
final class HoldTimer: ObservableObject {
    struct Hold: Equatable {
        let exerciseName: String
        let setNumber: Int
        let seconds: Int
        let startDate: Date

        var endDate: Date { startDate.addingTimeInterval(TimeInterval(seconds)) }
    }

    /// Also used by NotificationPresenter, which doesn't show this one while the app is open.
    static let notificationID = "milo.hold-timer"

    @Published private(set) var current: Hold?
    /// Increments each time a hold ends (drives the haptic).
    @Published private(set) var finishedCount = 0

    private var task: Task<Void, Never>?
    private var onFinish: ((Int) -> Void)?

    /// Starts the countdown; `onFinish` gets the seconds actually held.
    func start(exerciseName: String, setNumber: Int, seconds: Int, onFinish: @escaping (Int) -> Void) {
        cancel()
        let hold = Hold(exerciseName: exerciseName, setNumber: setNumber, seconds: seconds, startDate: Date())
        current = hold
        self.onFinish = onFinish
        task = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self else { return }
            // If the app was in the background, the notification has already rung.
            self.finish(held: seconds, ring: Date().timeIntervalSince(hold.endDate) < 3)
        }
        scheduleNotification(for: hold)
    }

    /// Ends early, keeping the time held so far.
    func stopEarly() {
        guard let hold = current else { return }
        task?.cancel()
        removeNotification()
        let held = Int(Date().timeIntervalSince(hold.startDate).rounded())
        finish(held: max(1, min(hold.seconds, held)), ring: false)
    }

    /// Abandons the set without logging it.
    func cancel() {
        task?.cancel()
        task = nil
        current = nil
        onFinish = nil
        removeNotification()
    }

    private func finish(held: Int, ring: Bool) {
        if ring { Bell.ring() }
        finishedCount += 1
        let callback = onFinish
        current = nil
        onFinish = nil
        task = nil
        callback?(held)
    }

    private func scheduleNotification(for hold: Hold) {
        let center = UNUserNotificationCenter.current()
        Task {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
            let content = UNMutableNotificationContent()
            content.title = "Time's up"
            content.body = "\(hold.exerciseName), set \(hold.setNumber) done."
            content.sound = UNNotificationSound(named: UNNotificationSoundName("bell.wav"))
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(max(hold.seconds, 1)), repeats: false)
            try? await center.add(UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: trigger))
        }
    }

    private func removeNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
    }
}

/// Plays the bell (Resources/bell.wav), over any music that's playing.
enum Bell {
    private static var player: AVAudioPlayer?

    static func ring() {
        guard let url = Bundle.main.url(forResource: "bell", withExtension: "wav") else { return }
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
    }
}
