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
        }
    }
}

#Preview {
    RootTabView()
        .environmentObject(WorkoutLogStore())
}
