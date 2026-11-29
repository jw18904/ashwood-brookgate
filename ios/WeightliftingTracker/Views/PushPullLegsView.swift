import SwiftUI

struct PushPullLegsView: View {
    @EnvironmentObject private var store: WorkoutLogStore

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ForEach(store.pushPullLegsRoutines) { routine in
                    NavigationLink(value: HomeRoute.setup(WorkoutDraft(routine: routine))) {
                        VStack(spacing: 4) {
                            Text(routine.name)
                                .font(.appFont(.headline))
                            Text(routine.exerciseSummary)
                                .font(.appFont(.caption))
                                .multilineTextAlignment(.center)
                                .opacity(0.85)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)

                Text("Pick a workout to check the sets and weights, then start it. To change a workout for next time, edit it on the next screen and tap Save routine.")
                    .font(.appFont(.footnote))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)
            }
            .padding()
        }
        .navigationTitle("Push / Pull / Legs")
    }
}

#Preview {
    NavigationStack {
        PushPullLegsView()
            .environmentObject(WorkoutLogStore())
    }
}
