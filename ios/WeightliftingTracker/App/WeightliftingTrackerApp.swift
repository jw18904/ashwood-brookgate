import SwiftUI

@main
struct WeightliftingTrackerApp: App {
    @StateObject private var logStore = WorkoutLogStore()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(logStore)
        }
    }
}
