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
    /// The user's first name, kept on this device.
    @AppStorage("userFirstName") private var firstName = ""
    @State private var nameDraft = ""
    @State private var editingName = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 24) {
                    if firstName.isEmpty {
                        NameCard(name: $nameDraft) { saveName() }
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            Button {
                                nameDraft = firstName
                                editingName = true
                            } label: {
                                Text("Welcome, \(firstName)")
                                    .appFont(.largeTitle)
                                    .multilineTextAlignment(.leading)
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Change your name")

                            Text(HomeSummary.text(store: store))
                                .appFont(.title3)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 12)
                    }

                    if let active = store.activeSession {
                        ResumeWorkoutCard(session: active) {
                            path.append(.active(active))
                        }
                    }

                    VStack(spacing: 16) {
                        NavigationLink(value: HomeRoute.pushPullLegs) {
                            BigButtonLabel(title: "Push / Pull / Legs", color: .black)
                        }
                        NavigationLink(value: HomeRoute.chooseMuscles) {
                            BigButtonLabel(title: "Create my own workout", color: .black)
                        }
                    }
                    .buttonStyle(SolidWhiteButtonStyle())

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
            .navigationTitle("Home")
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            #endif
            .alert("Your first name", isPresented: $editingName) {
                TextField("First name", text: $nameDraft)
                    .textContentType(.givenName)
                Button("Save") { saveName() }
                Button("Cancel", role: .cancel) {}
            }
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

    private func saveName() {
        let name = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { firstName = name }
    }
}

/// Asks for the user's first name the first time the app opens.
struct NameCard: View {
    @Binding var name: String
    let onSave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Welcome to Milo")
                .appFont(.largeTitle)
            Text("What's your first name?")
                .appFont(.title3)
            TextField("First name", text: $name)
                .textContentType(.givenName)
                .submitLabel(.done)
                .onSubmit(onSave)
                .appFont(.body)
                .foregroundStyle(.black)
                .padding()
                .background(.white, in: RoundedRectangle(cornerRadius: 14))
            Button(action: onSave) {
                BigButtonLabel(title: "Continue", color: .black)
            }
            .buttonStyle(SolidWhiteButtonStyle())
            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 12)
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
