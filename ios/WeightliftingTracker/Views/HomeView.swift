import SwiftUI

/// Screens reachable from the Workout tab.
enum HomeRoute: Hashable {
    case pushPullLegs
    case chooseMuscles
    case pickExercises([MuscleGroup])
    case setup(WorkoutDraft)
    case active(WorkoutSession)
    case progress(String)
}

struct HomeView: View {
    @EnvironmentObject private var store: WorkoutLogStore
    @State private var path: [HomeRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 24) {
                    if let active = store.activeSession {
                        ResumeWorkoutCard(session: active) {
                            path.append(.active(active))
                        }
                    }

                    Text("What are you training today?")
                        .appFont(.title2)
                        .multilineTextAlignment(.center)
                        .padding(.top, store.activeSession == nil ? 28 : 0)

                    VStack(spacing: 16) {
                        NavigationLink(value: HomeRoute.pushPullLegs) {
                            BigButtonLabel(title: "Push / Pull / Legs")
                        }
                        NavigationLink(value: HomeRoute.chooseMuscles) {
                            BigButtonLabel(title: "Create my own workout")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)

                    if !store.customRoutines.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("My routines")
                                .appFont(.title3)
                            ForEach(store.customRoutines) { routine in
                                NavigationLink(value: HomeRoute.setup(WorkoutDraft(routine: routine))) {
                                    RoutineCard(routine: routine)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button("Delete routine", systemImage: "trash", role: .destructive) {
                                        store.delete(routine)
                                    }
                                }
                            }
                            Text("Touch and hold a routine to delete it.")
                                .appFont(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle("Workout")
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .pushPullLegs:
                    PushPullLegsView()
                case .chooseMuscles:
                    MuscleSelectView { groups in
                        path.append(.pickExercises(groups))
                    }
                case .pickExercises(let groups):
                    ExercisePickerView(muscleGroups: groups) { selected in
                        path.append(.setup(WorkoutDraft(name: "Custom workout",
                                                        items: selected.map(PlanItem.init(exercise:)))))
                    }
                case .setup(let draft):
                    WorkoutSetupView(draft: draft) { session in
                        // Replace the setup screens so Back from the workout goes home.
                        path = [.active(session)]
                    }
                case .active(let session):
                    ActiveWorkoutView(session: session) {
                        path.removeAll()
                    }
                case .progress(let name):
                    ExerciseProgressView(exerciseName: name)
                }
            }
        }
    }
}

struct ResumeWorkoutCard: View {
    let session: WorkoutSession
    let onResume: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Workout in progress")
                    .appFont(.caption)
                    .foregroundStyle(.secondary)
                Text(session.name)
                    .appFont(.headline)
                Text("\(session.loggedSets.count) of \(session.plannedSetCount) sets · started \(session.startedAt.formatted(date: .omitted, time: .shortened))")
                    .appFont(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Resume", action: onResume)
                .appFont(.headline)
                .buttonStyle(.borderedProminent)
                .tint(.red)
        }
        .padding()
        .background(.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(.red.opacity(0.4)))
    }
}

struct RoutineCard: View {
    let routine: Routine

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(routine.name)
                    .appFont(.headline)
                Text(routine.exerciseSummary)
                    .appFont(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundStyle(Theme.mainText)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
        .contentShape(RoundedRectangle(cornerRadius: 16))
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
            .appFont(.headline)
            .frame(maxWidth: .infinity)
            .padding()
    }
}

#Preview {
    HomeView()
        .environmentObject(WorkoutLogStore())
        .environmentObject(RestTimer())
}
