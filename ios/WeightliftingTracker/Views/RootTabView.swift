import SwiftUI

struct RootTabView: View {
    @AppStorage(UserProfile.completedKey) private var completedWelcome = false

    var body: some View {
        if completedWelcome {
            tabs
                .transition(.opacity)
        } else {
            OnboardingView {
                withAnimation(.easeInOut(duration: 0.4)) { completedWelcome = true }
            }
            .transition(.opacity)
        }
    }

    private var tabs: some View {
        TabView {
            Tab("Workout", systemImage: "dumbbell") {
                HomeView()
            }
            Tab("History", systemImage: "calendar") {
                HistoryView()
            }
            Tab("Exercises", systemImage: "list.bullet.rectangle") {
                ExerciseLibraryView()
            }
            Tab("Settings", systemImage: "gearshape") {
                NavigationStack {
                    SettingsView()
                }
            }
        }
        .appFont(.body)
        .tint(.white)
    }
}

#Preview {
    RootTabView()
        .environmentObject(WorkoutLogStore())
}
