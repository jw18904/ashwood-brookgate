import SwiftUI

struct RootTabView: View {
    var body: some View {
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
        }
        .appFont(.body)
        .tint(.white)
    }
}

#Preview {
    RootTabView()
        .environmentObject(WorkoutLogStore())
}
