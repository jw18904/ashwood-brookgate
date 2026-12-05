import SwiftUI

/// The tabs along the bottom.
enum AppTab: Hashable {
    case workout, history, exercises, settings
}

/// Switches to another tab: call it like a function, `showTab(.history)`.
struct ShowTabAction {
    let perform: (AppTab) -> Void

    func callAsFunction(_ tab: AppTab) {
        perform(tab)
    }
}

extension EnvironmentValues {
    /// Switches to another tab (e.g. the streak badge opens History).
    @Entry var showTab = ShowTabAction { _ in }
    /// The tab showing, so each tab can go back to the top when it's left.
    @Entry var selectedTab = AppTab.workout
}

struct RootTabView: View {
    @AppStorage(UserProfile.completedKey) private var completedWelcome = false
    @State private var tab = AppTab.workout
    /// Set when the welcome finishes, so the tabs open on Workout when they come back.
    @State private var landOnWorkout = false

    var body: some View {
        Group {
            if completedWelcome {
                tabs
                    .transition(.opacity)
                    .onAppear {
                        // However the welcome was started (e.g. again from Settings), it ends on
                        // Workout. Set again once the tabs are back, in case the tab bar restores
                        // the tab it was last on.
                        guard landOnWorkout else { return }
                        landOnWorkout = false
                        tab = .workout
                        DispatchQueue.main.async { tab = .workout }
                    }
            } else {
                OnboardingView {
                    tab = .workout
                    landOnWorkout = true
                    withAnimation(.easeInOut(duration: 0.4)) { completedWelcome = true }
                }
                .transition(.opacity)
            }
        }
        // Starting the welcome again (from Settings) leaves the tab bar on Workout behind it.
        .onChange(of: completedWelcome) { _, done in
            if !done { tab = .workout }
        }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            Tab("Workout", systemImage: "dumbbell", value: .workout) {
                HomeView()
            }
            Tab("History", systemImage: "calendar", value: .history) {
                HistoryView()
            }
            Tab("Exercises", systemImage: "list.bullet.rectangle", value: .exercises) {
                ExerciseLibraryView()
            }
            Tab("Settings", systemImage: "gearshape", value: AppTab.settings) {
                NavigationStack {
                    SettingsView()
                }
            }
        }
        .environment(\.showTab, ShowTabAction { tab = $0 })
        .environment(\.selectedTab, tab)
        .appFont(.body)
        .tint(.white)
    }
}

#Preview {
    RootTabView()
        .environmentObject(WorkoutLogStore())
}
