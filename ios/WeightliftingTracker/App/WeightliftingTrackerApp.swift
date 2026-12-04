import SwiftData
import SwiftUI
import UserNotifications

@main
struct WeightliftingTrackerApp: App {
    private let container: ModelContainer
    @StateObject private var logStore: WorkoutLogStore
    @StateObject private var restTimer = RestTimer()
    @StateObject private var holdTimer = HoldTimer()

    init() {
        let container: ModelContainer
        do {
            container = try WorkoutLogStore.makeContainer()
        } catch {
            fatalError("Could not open the workout database: \(error)")
        }
        self.container = container
        _logStore = StateObject(wrappedValue: WorkoutLogStore(container: container))
        UNUserNotificationCenter.current().delegate = NotificationPresenter.shared
        if ProcessInfo.processInfo.arguments.contains(UserProfile.showWelcomeArgument) {
            UserDefaults.standard.set(false, forKey: UserProfile.completedKey)
        }
        #if canImport(UIKit)
        AppFont.applyToSystemBars()
        // Pages stop dead at the top and bottom instead of stretching to show more orange.
        UIScrollView.appearance().bounces = false
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(logStore)
                .environmentObject(restTimer)
                .environmentObject(holdTimer)
                // No scroll bars anywhere: every list and scrolling page (and the sheets they open) inherits this.
                .scrollIndicators(.hidden)
        }
    }
}
