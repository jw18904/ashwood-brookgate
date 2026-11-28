import SwiftUI

struct WorkoutListView: View {
    let workoutType: WorkoutType

    var body: some View {
        List(workoutType.exercises) { exercise in
            ExerciseRowView(workoutType: workoutType, exercise: exercise)
        }
        .listStyle(.plain)
        .navigationTitle(workoutType.title)
    }
}

#Preview {
    NavigationStack {
        WorkoutListView(workoutType: .push)
            .environmentObject(WorkoutLogStore())
    }
}
