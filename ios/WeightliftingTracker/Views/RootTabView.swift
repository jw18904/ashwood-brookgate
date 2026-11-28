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
        .font(.caslon(.body))
    }
}

#Preview {
    RootTabView()
        .environmentObject(WorkoutLogStore())
}
