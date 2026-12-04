import SwiftUI

/// The Exercises tab: browse the library by muscle group, or search it.
struct ExerciseLibraryView: View {
    @EnvironmentObject private var store: WorkoutLogStore
    @Environment(\.selectedTab) private var selectedTab
    /// Changed when leaving this tab, so its page starts at the top again next time.
    @State private var scrollReset = UUID()
    @State private var search = ""
    @FocusState private var searchFocused: Bool

    private var hasQuery: Bool { !search.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Search by name, muscle or equipment, in the serif, with a ✕ to clear it.
    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.black.opacity(0.55))
            TextField("", text: $search,
                      prompt: Text("Search name, muscle or equipment").foregroundStyle(.black.opacity(0.45)))
                .font(.custom(AppFont.small, size: 19, relativeTo: .body))
                .foregroundStyle(.black)
                .focused($searchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !search.isEmpty {
                Button {
                    search = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.black.opacity(0.45))
                }
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Capsule().fill(.white.opacity(0.35)))
    }

    var body: some View {
        NavigationStack {
            List {
                Group {
                if !hasQuery {
                    if !store.loggedExerciseNames.isEmpty {
                        Section {
                            ForEach(store.loggedExerciseNames, id: \.self) { name in
                                NavigationLink(value: ExerciseProgressRoute(exerciseName: name)) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(name)
                                        if let lastTime = store.lastTimeText(for: name) {
                                            Text(lastTime)
                                                .appFont(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                        } header: {
                            Text("Exercises you've logged")
                        }
                    }
                    Section("All exercises") {
                        ForEach(MuscleGroup.allCases) { group in
                            NavigationLink(value: group) {
                                LabeledContent(group.title,
                                               value: "\(ExerciseLibrary.exercises(in: group).count)")
                            }
                        }
                    }
                } else {
                    let results = ExerciseLibrary.search(search, in: ExerciseLibrary.all)
                    if results.isEmpty {
                        Text("No exercises match “\(search)”")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(results) { exercise in
                        NavigationLink(value: exercise) {
                            LibraryExerciseRow(exercise: exercise, showsMuscle: true)
                        }
                        .modifier(PreferenceSwipes(exercise: exercise))
                    }
                }
                            }
                .listRowBackground(Theme.panel)
            }
            .id(scrollReset)
            .onChange(of: selectedTab) { old, _ in if old == .exercises { scrollReset = UUID() } }
            .themedList()
            .scrollDismissesKeyboard(.immediately)
            // No top bar: the title sits where the Workout tab's greeting does (28 points down),
            // with Milo's own search field under it.
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Exercise Library")
                        .appFont(.largeTitle)
                        .accessibilityAddTraits(.isHeader)
                    searchField
                }
                .padding(.horizontal, 16)
                .padding(.top, 28)
                .padding(.bottom, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.background)
            }
            .navigationDestination(for: MuscleGroup.self) { group in
                MuscleExercisesView(group: group)
            }
            .navigationDestination(for: LibraryExercise.self) { exercise in
                ExerciseDetailView(exercise: exercise)
            }
            .navigationDestination(for: ExerciseProgressRoute.self) { route in
                ExerciseProgressView(exerciseName: route.exerciseName)
            }
        }
    }
}

struct MuscleExercisesView: View {
    let group: MuscleGroup

    @EnvironmentObject private var store: WorkoutLogStore
    /// Read so the order updates when a preference lift is starred or unstarred.
    @AppStorage(ExercisePreferences.liftsKey) private var liftsText = ""

    var body: some View {
        List(ExerciseLibrary.ranked(ExerciseLibrary.exercises(in: group), store: store)) { exercise in
            NavigationLink(value: exercise) {
                LibraryExerciseRow(exercise: exercise, showsMuscle: group == .legs)
            }
            .modifier(PreferenceSwipes(exercise: exercise))
            .listRowBackground(Theme.panel)
        }
        .themedList()
        .navigationTitle(group.title)
    }
}

struct LibraryExerciseRow: View {
    let exercise: LibraryExercise
    let showsMuscle: Bool

    @AppStorage(ExercisePreferences.liftsKey) private var liftsText = ""
    @AppStorage(ExercisePreferences.neverKey) private var neverText = ""

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name)
                if showsMuscle {
                    Text(exercise.primaryMuscle.title)
                        .appFont(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            // A star for a preference lift, ⊘ for one Milo should never give you.
            if ExercisePreferences.never(from: neverText).contains(exercise.id) {
                Image(systemName: "nosign")
                    .accessibilityLabel("Never give me this")
            } else if ExercisePreferences.lifts(from: liftsText).contains(where: { $0.exerciseID == exercise.id }) {
                Image(systemName: "star.fill")
                    .accessibilityLabel("Preference lift")
            }
        }
    }
}

/// An exercise's landing page: name, muscle map, muscles worked, instructions,
/// equipment, and your records, chart and history.
struct ExerciseDetailView: View {
    let exercise: LibraryExercise
    /// Progress chart and records first (the default everywhere); false puts the muscle map first.
    var chartFirst = true

    @AppStorage(ExercisePreferences.liftsKey) private var liftsText = ""
    @AppStorage(ExercisePreferences.neverKey) private var neverText = ""

    private var isPreferred: Bool {
        ExercisePreferences.lifts(from: liftsText).contains { $0.exerciseID == exercise.id }
    }
    private var isNever: Bool { ExercisePreferences.never(from: neverText).contains(exercise.id) }

    private var preferencesFooter: String? {
        if isPreferred { return nil }
        if isNever { return "Milo won't put this in the workouts he makes you. You can still add it yourself." }
        return "Star it to get it more often, or tell Milo to leave it out."
    }

    private func highlight(_ muscle: Muscle) -> MuscleHighlight {
        if muscle == exercise.primaryMuscle { return .primary }
        return exercise.secondaryMuscles.contains(muscle) ? .secondary : .none
    }

    private var secondaryText: String {
        exercise.secondaryMuscles.isEmpty ? "None" : exercise.secondaryMuscles.map(\.title).joined(separator: ", ")
    }

    var body: some View {
        List {
            if chartFirst {
                Group {
                    ExerciseHistorySections(exerciseName: exercise.name, chartFirst: true)
                }
                .listRowBackground(Theme.panel)
            }

            Section {
                VStack(spacing: 16) {
                    Text(exercise.name)
                        .appFont(.largeTitle)
                        .multilineTextAlignment(.center)
                    MiloMuscleMap(highlight: highlight)
                        .frame(maxWidth: 340)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Muscle map. Primary: \(exercise.primaryMuscle.title). Secondary: \(secondaryText).")
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
            .listRowBackground(Color.clear)

            Group {
                if ExercisePreferences.applies(to: exercise.name) {
                    Section {
                        Toggle(isOn: Binding(get: { isPreferred }, set: { on in
                            withAnimation { ExercisePreferences.setPreferred(on, exercise) }
                        })) {
                            Label("Preference lift", systemImage: "star")
                        }
                        .tint(.black)
                        Toggle(isOn: Binding(get: { isNever }, set: { on in
                            withAnimation { ExercisePreferences.setNever(on, exercise) }
                        })) {
                            Label("Never give me this", systemImage: "nosign")
                        }
                        .tint(.black)
                    } header: {
                        Text("Your preferences")
                    } footer: {
                        if let preferencesFooter {
                            Text(preferencesFooter)
                                .appFont(.footnote)
                        }
                    }
                }
                Section("Muscles worked") {
                    muscleRow(color: MiloMuscleMap.primaryColor, title: "Primary", value: exercise.primaryMuscle.title)
                    muscleRow(color: MiloMuscleMap.secondaryColor, title: "Secondary", value: secondaryText)
                }
                Section("How to do it") {
                    Text(exercise.instructions)
                }
                Section("Equipment") {
                    Text(exercise.equipment.isEmpty ? "None (bodyweight)"
                         : exercise.equipment.map(\.title).joined(separator: ", "))
                    Text("Works with: " + exercise.kits.map(\.title).joined(separator: ", "))
                        .appFont(.subheadline)
                }
                if !chartFirst {
                    ExerciseHistorySections(exerciseName: exercise.name)
                }
            }
            .listRowBackground(Theme.panel)
        }
        .themedList()
        .navigationTitle(exercise.name)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func muscleRow(color: Color, title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle()
                .fill(color)
                .frame(width: 12, height: 12)
                .accessibilityHidden(true)
            Text(title)
            Spacer()
            Text(value)
                .multilineTextAlignment(.trailing)
        }
    }
}

#Preview {
    ExerciseLibraryView()
        .environmentObject(WorkoutLogStore())
}
