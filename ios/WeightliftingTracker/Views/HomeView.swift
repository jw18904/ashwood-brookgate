import SwiftUI

/// Screens reachable from the Workout tab.
enum HomeRoute: Hashable {
    case pushPullLegs
    case workout(WorkoutType)
    case pickExercises
    case setup([LibraryExercise])
    case active(CustomWorkout)
}

struct HomeView: View {
    @State private var path: [HomeRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 24) {
                Text("What are you training today?")
                    .font(.caslon(.title2))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                VStack(spacing: 16) {
                    NavigationLink(value: HomeRoute.pushPullLegs) {
                        BigButtonLabel(title: "Push / Pull / Legs")
                    }
                    NavigationLink(value: HomeRoute.pickExercises) {
                        BigButtonLabel(title: "Create my own workout")
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .padding(.horizontal)

                Spacer()
            }
            .padding(.top, 60)
            .navigationTitle("Workout")
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .pushPullLegs:
                    PushPullLegsView()
                case .workout(let type):
                    WorkoutListView(workoutType: type)
                case .pickExercises:
                    ExercisePickerView { selected in
                        path.append(.setup(selected))
                    }
                case .setup(let exercises):
                    WorkoutSetupView(exercises: exercises) { workout in
                        path.append(.active(workout))
                    }
                case .active(let workout):
                    ActiveWorkoutView(workout: workout) {
                        path.removeAll()
                    }
                }
            }
        }
    }
}

extension View {
    /// Hides the tab bar while building or doing a workout, to give the screen more room.
    func hidesTabBar() -> some View {
        #if os(iOS)
        return toolbar(.hidden, for: .tabBar)
        #else
        return self
        #endif
    }
}

/// Full-width label used for the big red buttons.
struct BigButtonLabel: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.caslon(.headline))
            .frame(maxWidth: .infinity)
            .padding()
    }
}

#Preview {
    HomeView()
        .environmentObject(WorkoutLogStore())
}
