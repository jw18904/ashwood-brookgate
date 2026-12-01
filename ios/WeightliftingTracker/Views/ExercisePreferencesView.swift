import SwiftUI

/// Settings › Exercise preferences: the preference lifts (with what you remember of last time)
/// and the exercises Milo should never give you. Swipe to remove; tap for the exercise's page.
struct ExercisePreferencesView: View {
    @AppStorage(ExercisePreferences.liftsKey) private var liftsText = ""
    @AppStorage(ExercisePreferences.neverKey) private var neverText = ""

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
                    if lifts.isEmpty {
                        Text("None yet")
                    }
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
                } header: {
                    Label("Preference lifts", systemImage: "star")
                } footer: {
                    Text("Milo puts at least one of these in every workout he makes you, and they come up three times as often as other exercises. Star more in the Exercises tab. Swipe to remove one.")
                        .appFont(.footnote)
                }

                Section {
                    if never.isEmpty {
                        Text("None")
                    }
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
