import SwiftData
import SwiftUI

/// Screens reachable from the Workout tab.
enum HomeRoute: Hashable {
    /// Today's Optimized Workout: how long and what equipment, then Milo's plan.
    case optimisedSetup
    case optimisedPlan(Int, [EquipmentKit])
    case chooseSplit
    case chooseEquipment(TrainingSplit)
    case chooseDuration(TrainingSplit, [EquipmentKit])
    case chooseMuscles
    case pickExercises([MuscleGroup])
    case setup(WorkoutDraft)
    case active(WorkoutSession)
    case progress(String)
    /// An exercise's page (how to do it, muscles, history), from its name in a live workout.
    case exerciseInfo(String)
}

struct HomeView: View {
    /// "Welcome back, Jack" (or "Welcome, Jack" before the first workout).
    private var greeting: String {
        let name = firstName.trimmingCharacters(in: .whitespaces)
        if name.isEmpty { return store.logs.isEmpty ? "Welcome to Milo" : "Welcome back" }
        return store.logs.isEmpty ? "Welcome, \(name)" : "Welcome back, \(name)"
    }

    @EnvironmentObject private var store: WorkoutLogStore
    @Environment(\.showTab) private var showTab
    @Environment(\.selectedTab) private var selectedTab
    /// Changed when leaving this tab, so its page starts at the top again next time.
    @State private var scrollReset = UUID()
    @State private var path: [HomeRoute] = []
    /// The routine being held down to delete.
    @State private var routineToDelete: Routine?
    /// The routine swiped open to show Edit and Delete.
    @State private var openRoutine: Routine.ID?
    @AppStorage(UserProfile.firstNameKey) private var firstName = ""
    /// Bumped to refresh the lighter-week card after a choice.
    @State private var deloadTick = 0
    /// Bumped to refresh the plateau card after one is dismissed.
    @State private var plateauTick = 0

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 24) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .top) {
                            Text(greeting)
                                .appFont(.largeTitle)
                                .accessibilityAddTraits(.isHeader)
                            Spacer(minLength: 12)
                        }
                        Text(HomeSummary.text(store: store))
                            .font(.custom(AppFont.small, size: 25, relativeTo: .title3))
                            .foregroundStyle(Theme.smallText)
                        // Tap the streak to see the days behind it in History.
                        Button {
                            showTab(.history)
                        } label: {
                            StreakBadge(days: Streak.days(logDates: store.logs.map(\.date)))
                        }
                        .buttonStyle(PopupButtonStyle())
                        .accessibilityHint("Opens History")
                        .padding(.top, 2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 12)

                    if let active = store.activeSession {
                        ResumeWorkoutCard(session: active) {
                            path.append(.active(active))
                        }
                    }

                    VStack(spacing: 16) {
                        NavigationLink(value: HomeRoute.optimisedSetup) {
                            // "BETA" sits up by the last T of "Workout".
                            HStack(alignment: .top, spacing: 3) {
                                Text("Today's Optimized Workout")
                                    .font(.appFont(.headline))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                Text("BETA")
                                    .font(.custom(AppFont.main, size: 9, relativeTo: .caption2))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(.white))
                                    .offset(y: -5)
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Today's Optimized Workout, beta")
                        }
                        .buttonStyle(SolidBlackButtonStyle())
                        NavigationLink(value: HomeRoute.chooseSplit) {
                            BigButtonLabel(title: "Traditional Splits", color: .black)
                        }
                        .buttonStyle(SolidWhiteButtonStyle())
                        NavigationLink(value: HomeRoute.chooseMuscles) {
                            BigButtonLabel(title: "Create my own workout", color: .black)
                        }
                        .buttonStyle(SolidWhiteButtonStyle())
                    }

                    if deloadTick >= 0, Deload.isActive {
                        LighterWeekBanner(until: Date(timeIntervalSince1970: UserDefaults.standard.double(forKey: Deload.untilKey))) {
                            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Deload.untilKey)
                            withAnimation { deloadTick += 1 }
                        }
                    } else if deloadTick >= 0, let reason = Deload.dueReason(store: store) {
                        DeloadCard(reason: reason, onStart: {
                            Deload.start()
                            withAnimation { deloadTick += 1 }
                        }, onSnooze: {
                            Deload.snooze()
                            withAnimation { deloadTick += 1 }
                        })
                    }

                    if plateauTick >= 0 {
                        let plateaus = Plateau.alerts(store: store)
                        if !plateaus.isEmpty {
                            PlateauCard(alerts: plateaus, onOpen: { name in
                                path.append(.progress(name))
                            }, onDismiss: { name in
                                Plateau.snooze(name)
                                withAnimation { plateauTick += 1 }
                            })
                        }
                    }

                    NavigationLink(value: HomeRoute.chooseSplit) {
                        ReadinessCard()
                    }
                    .buttonStyle(PopupButtonStyle())
                    .accessibilityHint("Opens Traditional Splits")

                    if !store.routines.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("My routines")
                                .appFont(.title3)
                            ForEach(store.routines) { routine in
                                // Swipe left for Edit (the routine's page, to change, rename or save it)
                                // and Delete (after a "you sure?").
                                MiloSwipeRow(id: routine.id, openID: $openRoutine, actions: [
                                    .init(title: "Edit", systemImage: "pencil", fill: .white, iconColor: .black) {
                                        path.append(.setup(WorkoutDraft(routine: routine)))
                                    },
                                    .init(title: "Delete", systemImage: "trash", fill: MiloMuscleMap.primaryColor, iconColor: .white) {
                                        withoutAnimation { routineToDelete = routine }
                                    },
                                ]) {
                                    Button {
                                        path.append(.setup(WorkoutDraft(routine: routine)))
                                    } label: {
                                        RoutineCard(routine: routine)
                                    }
                                    .buttonStyle(PopupButtonStyle())
                                }
                                .accessibilityAction(named: "Edit routine") {
                                    path.append(.setup(WorkoutDraft(routine: routine)))
                                }
                                .accessibilityAction(named: "Delete routine") {
                                    withoutAnimation { routineToDelete = routine }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    // The Milo figure as a sign-off at the bottom, as on History. Tap him: he turns round.
                    MiloLogo()
                        .frame(height: 76)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                }
                .padding()
            }
            .id(scrollReset)
            .onChange(of: selectedTab) { old, _ in if old == .workout { scrollReset = UUID() } }
            .background(Theme.background)
            .sensoryFeedback(.impact(weight: .medium), trigger: routineToDelete)
            .fullScreenCover(item: $routineToDelete) { routine in
                ConfirmPopup(
                    title: "Delete routine?",
                    message: "\u{201C}\(routine.name)\u{201D} will be removed from your routines. Workouts you've done with it stay in your history.",
                    confirmTitle: "Delete",
                    cancelTitle: "Keep",
                    onConfirm: {
                        withoutAnimation { routineToDelete = nil }
                        store.delete(routine)
                    },
                    onResume: { withoutAnimation { routineToDelete = nil } }
                )
                .presentationBackground(.ultraThinMaterial)
            }
            .navigationTitle("Home")
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            #endif
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .optimisedSetup:
                    OptimisedSetupView { minutes, kits in
                        path.append(.optimisedPlan(minutes, kits))
                    }
                case .optimisedPlan(let minutes, let kits):
                    OptimisedPlanView(minutes: minutes, kits: kits) { draft in
                        path.append(.setup(draft))
                    }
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
                    ExercisePickerView(muscleGroups: groups, stepsThroughGroups: true) { selected in
                        path.append(.setup(WorkoutDraft(name: "Custom workout",
                                                        items: selected.map { PlanItem(exercise: $0) })))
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
                case .exerciseInfo(let name):
                    if let exercise = ExerciseLibrary.exercise(named: name) {
                        ExerciseDetailView(exercise: exercise, chartFirst: false)
                    }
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
