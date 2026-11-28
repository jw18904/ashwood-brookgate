import SwiftData
import SwiftUI

@main
struct WeightliftingTrackerApp: App {
    private let container: ModelContainer
    @StateObject private var logStore: WorkoutLogStore

    init() {
        let container: ModelContainer
        do {
            container = try ModelContainer(for: ExerciseLog.self)
        } catch {
            fatalError("Could not open the workout database: \(error)")
        }
        self.container = container
        _logStore = StateObject(wrappedValue: WorkoutLogStore(container: container))
        #if canImport(UIKit)
        AppFont.applyToSystemBars()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(logStore)
        }
    }
}
