import SwiftUI

/// Screens reachable from the Workout tab.
enum HomeRoute: Hashable {
    case chooseSplit
    case chooseEquipment(TrainingSplit)
    case chooseDuration(TrainingSplit, [EquipmentKit])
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
                    VStack(alignment: .leading, spacing: 12) {
                        Text(store.logs.isEmpty ? "Welcome to Milo" : "Welcome back")
                            .appFont(.largeTitle)
                            .accessibilityAddTraits(.isHeader)
                        Text(HomeSummary.text(store: store))
                            .font(.custom(AppFont.small, size: 25, relativeTo: .title3))
                            .foregroundStyle(Theme.smallText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 12)

                    if let active = store.activeSession {
                        ResumeWorkoutCard(session: active) {
                            path.append(.active(active))
                        }
                    }

                    VStack(spacing: 16) {
                        NavigationLink(value: HomeRoute.chooseSplit) {
                            BigButtonLabel(title: "Give me a workout", color: .black)
                        }
                        NavigationLink(value: HomeRoute.chooseMuscles) {
                            BigButtonLabel(title: "Create my own workout", color: .black)
                        }
                    }
                    .buttonStyle(SolidWhiteButtonStyle())

                    if !store.routines.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("My routines")
                                .appFont(.title3)
                            ForEach(store.routines) { routine in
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
            .navigationTitle("Home")
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            #endif
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .chooseSplit:
                    SplitChoiceView { split in
                        path.append(.chooseEquipment(split))
                    }
                case .chooseEquipment(let split):
                    EquipmentChoiceView(split: split) { kits in
                        path.append(.chooseDuration(split, kits))
                    }
                case .chooseDuration(let split, let kits):
                    DurationChoiceView(split: split, kits: kits) { draft in
                        path.append(.setup(draft))
                    }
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
                    ExerciseProgressView(exerciseName: name, chartFirst: true)
                }
            }
        }
    }
}

/// A solid white, capsule-shaped button (used on the home screen).
struct SolidWhiteButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(.white, in: Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.5)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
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
            Button(action: onResume) {
                Text("Resume")
                    .font(.appFont(.headline))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
            }
            .buttonStyle(SolidWhiteButtonStyle())
        }
        .padding()
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.6)))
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

/// Full-width label used for the big buttons. `color` overrides the usual white text.
struct BigButtonLabel: View {
    let title: String
    var color: Color? = nil

    var body: some View {
        Text(title)
            .font(.appFont(.headline))
            .foregroundStyle(color ?? AppFont.color(for: .headline))
            .frame(maxWidth: .infinity)
            .padding()
    }
}

#Preview {
    HomeView()
        .environmentObject(WorkoutLogStore())
        .environmentObject(RestTimer())
}
