import SwiftUI

struct ExerciseRowView: View {
    @EnvironmentObject private var logStore: WorkoutLogStore

    let workoutType: WorkoutType
    let exercise: Exercise

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(exercise.displayText)
                .font(.caslon(.body))

            HStack {
                let count = logStore.countLoggedToday(exerciseName: exercise.name)
                if count > 0 {
                    Text("Logged \(count)x today")
                        .font(.caslon(.caption))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("Log") {
                    logStore.log(exercise: exercise, workoutType: workoutType)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(.vertical, 8)
    }
}

#Preview {
    ExerciseRowView(workoutType: .push, exercise: Exercise(name: "Press Ups", reps: 10))
        .environmentObject(WorkoutLogStore())
        .padding()
}
