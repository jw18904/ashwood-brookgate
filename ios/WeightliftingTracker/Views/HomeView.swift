import SwiftUI

struct HomeView: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Text("What are you training today?")
                    .font(.caslon(.title2))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                VStack(spacing: 16) {
                    ForEach(WorkoutType.allCases) { type in
                        NavigationLink(value: type) {
                            Text(type.title)
                                .font(.caslon(.headline))
                                .frame(maxWidth: .infinity)
                                .padding()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                    }
                }
                .padding(.horizontal)

                Spacer()
            }
            .padding(.top, 60)
            .navigationTitle("Workout")
            .navigationDestination(for: WorkoutType.self) { type in
                WorkoutListView(workoutType: type)
            }
        }
    }
}

#Preview {
    HomeView()
        .environmentObject(WorkoutLogStore())
}
