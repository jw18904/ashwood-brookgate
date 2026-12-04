import SwiftUI

/// Settings › Exercise preferences: the preference lifts (with what you remember of last time)
/// and the exercises Milo should never give you. Add to either with its + row; swipe to remove;
/// tap for the exercise's page.
struct ExercisePreferencesView: View {
    @AppStorage(ExercisePreferences.liftsKey) private var liftsText = ""
    @AppStorage(ExercisePreferences.neverKey) private var neverText = ""
    /// Which list the picker is adding to, while it's open.
    @State private var picking: PreferencePicker.Kind?

    private var lifts: [(lift: PreferenceLift, exercise: LibraryExercise)] {
        ExercisePreferences.lifts(from: liftsText).compactMap { lift in lift.exercise.map { (lift, $0) } }
    }

    private var never: [LibraryExercise] {
        ExercisePreferences.never(from: neverText).compactMap { ExerciseLibrary.exercise(id: $0) }
            .sorted { $0.name < $1.name }
    }

    var body: some View {
        List {
            Group {
                Section {
                    ForEach(lifts, id: \.lift.id) { entry in
                        NavigationLink {
                            ExerciseDetailView(exercise: entry.exercise)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.exercise.name)
                                Text(entry.lift.rememberedText.map { "\(entry.exercise.muscleGroup.title) · last time \($0)" }
                                     ?? entry.exercise.muscleGroup.title)
                                    .appFont(.caption)
                            }
                        }
                        .swipeActions {
                            Button("Remove", role: .destructive) {
                                withAnimation { ExercisePreferences.setPreferred(false, entry.exercise) }
                            }
                        }
                    }
                    addRow(lifts.isEmpty ? "Choose preference lifts" : "Add or remove", kind: .preferred)
                } header: {
                    Label("Preference lifts", systemImage: "star")
                } footer: {
                    Text("Milo puts one of these in most workouts he makes you, and they come up five times as often as other exercises. Swipe to remove one.")
                        .appFont(.footnote)
                }

                Section {
                    ForEach(never) { exercise in
                        NavigationLink {
                            ExerciseDetailView(exercise: exercise)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(exercise.name)
                                Text(exercise.muscleGroup.title)
                                    .appFont(.caption)
                            }
                        }
                        .swipeActions {
                            Button("Allow again") {
                                withAnimation { ExercisePreferences.setNever(false, exercise) }
                            }
                            .tint(.black)
                        }
                    }
                    addRow(never.isEmpty ? "Choose exercises to avoid" : "Add or remove", kind: .never)
                } header: {
                    Label("Never give me", systemImage: "nosign")
                } footer: {
                    Text("Milo leaves these out of the workouts he makes you. You can still add them yourself. Swipe to allow one again.")
                        .appFont(.footnote)
                }
            }
            .listRowBackground(Theme.panel)
        }
        .themedList()
        .navigationTitle("Exercise preferences")
        .sheet(item: $picking) { kind in
            PreferencePicker(kind: kind)
        }
    }

    private func addRow(_ title: String, kind: PreferencePicker.Kind) -> some View {
        Button {
            picking = kind
        } label: {
            Label(title, systemImage: "plus.circle")
        }
        .tint(.white)
    }
}

/// Picks exercises for the preference lifts or the never list: every exercise by muscle group,
/// or search. Tap one to tick it on or off. An exercise can't be on both lists, so ticking one
/// that's on the other list moves it (its row says so).
struct PreferencePicker: View {
    enum Kind: String, Identifiable {
        case preferred, never
        var id: String { rawValue }
    }

    let kind: Kind

    @Environment(\.dismiss) private var dismiss
    @AppStorage(ExercisePreferences.liftsKey) private var liftsText = ""
    @AppStorage(ExercisePreferences.neverKey) private var neverText = ""
    @State private var search = ""

    private var preferredIDs: Set<String> { Set(ExercisePreferences.lifts(from: liftsText).map(\.exerciseID)) }
    private var neverIDs: Set<String> { ExercisePreferences.never(from: neverText) }
    private var hasQuery: Bool { !search.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack {
            List {
                Group {
                    if hasQuery {
                        let results = ExerciseLibrary.search(search, in: ExerciseLibrary.all)
                        if results.isEmpty {
                            Text("No exercises match \u{201C}\(search)\u{201D}")
                        }
                        ForEach(results) { exercise in
                            row(exercise, showsMuscle: true)
                        }
                    } else {
                        ForEach(MuscleGroup.allCases) { group in
                            Section(group.title) {
                                ForEach(ExerciseLibrary.exercises(in: group)) { exercise in
                                    row(exercise, showsMuscle: group == .legs)
                                }
                            }
                        }
                    }
                }
                .listRowBackground(Theme.panel)
            }
            .themedList()
            .searchable(text: $search, prompt: "Search name, muscle or equipment")
            .navigationTitle(kind == .preferred ? "Preference lifts" : "Never give me")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: kind == .preferred ? liftsText : neverText)
    }

    private func row(_ exercise: LibraryExercise, showsMuscle: Bool) -> some View {
        let isOn = kind == .preferred ? preferredIDs.contains(exercise.id) : neverIDs.contains(exercise.id)
        let onOtherList = kind == .preferred ? neverIDs.contains(exercise.id) : preferredIDs.contains(exercise.id)
        var details: [String] = []
        if showsMuscle { details.append(exercise.primaryMuscle.title) }
        if onOtherList { details.append(kind == .preferred ? "on your never list" : "a preference lift") }
        let detail = details.joined(separator: " · ")
        return Button {
            withAnimation(.snappy) {
                if kind == .preferred {
                    ExercisePreferences.setPreferred(!isOn, exercise)
                } else {
                    ExercisePreferences.setNever(!isOn, exercise)
                }
            }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name)
                    if !detail.isEmpty {
                        Text(detail)
                            .appFont(.caption)
                    }
                }
                Spacer(minLength: 8)
                Image(systemName: isOn ? (kind == .preferred ? "star.circle.fill" : "nosign") : "circle")
                    .font(.system(size: 22))
                    .foregroundStyle(Theme.mainText)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Swipe right on an exercise to star it as a preference lift, left to never get it from Milo.
struct PreferenceSwipes: ViewModifier {
    let exercise: LibraryExercise

    @AppStorage(ExercisePreferences.liftsKey) private var liftsText = ""
    @AppStorage(ExercisePreferences.neverKey) private var neverText = ""

    func body(content: Content) -> some View {
        let preferred = ExercisePreferences.lifts(from: liftsText).contains { $0.exerciseID == exercise.id }
        let never = ExercisePreferences.never(from: neverText).contains(exercise.id)
        content
            .swipeActions(edge: .leading) {
                Button {
                    withAnimation { ExercisePreferences.setPreferred(!preferred, exercise) }
                } label: {
                    Label(preferred ? "Unstar" : "Star", systemImage: preferred ? "star.slash" : "star")
                }
                .tint(.black)
            }
            .swipeActions(edge: .trailing) {
                Button {
                    withAnimation { ExercisePreferences.setNever(!never, exercise) }
                } label: {
                    Label(never ? "Allow" : "Never", systemImage: never ? "checkmark.circle" : "nosign")
                }
                .tint(never ? .gray : .red)
            }
    }
}

/// Lays its children out left to right, wrapping onto new lines (for chips).
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: result.width, height: result.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(width: bounds.width, subviews: subviews)
        for (index, point) in result.points.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y),
                                  proposal: .unspecified)
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var points: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            points.append(CGPoint(x: x, y: y))
            widest = max(widest, x + size.width)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return (points, widest, y + rowHeight)
    }
}
