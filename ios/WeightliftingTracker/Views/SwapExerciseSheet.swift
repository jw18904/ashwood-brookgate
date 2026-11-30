import SwiftUI

/// Identifies the exercise being swapped, for `.sheet(item:)`.
struct SwapTarget: Identifiable {
    let exerciseName: String
    var id: String { exerciseName }
}

/// "Machine taken?": a few ready-to-go swaps for an exercise, each with where to start, or
/// "Something else" for the full list of that muscle group. Picking one replaces the exercise
/// in the workout, keeping its place, its sets and any superset.
struct SwapExerciseSheet: View {
    @EnvironmentObject private var store: WorkoutLogStore
    @Environment(\.dismiss) private var dismiss

    let session: WorkoutSession
    let exerciseName: String

    private var planNames: [String] { session.plan.map(\.exerciseName) }
    private var plannedSets: Int { session.plan.first { $0.exerciseName == exerciseName }?.sets ?? 3 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(intro)
                        .font(.custom(AppFont.small, size: 21, relativeTo: .body))
                        .foregroundStyle(Theme.smallText)
                        .fixedSize(horizontal: false, vertical: true)

                    let options = ExerciseSwap.alternatives(for: exerciseName, avoiding: planNames, store: store)
                    ForEach(options) { option in
                        Button {
                            choose(option)
                        } label: {
                            SwapOptionCard(exercise: option,
                                           suggestion: Progression.suggest(for: option.name, store: store,
                                                                           excluding: session, plannedSets: plannedSets))
                        }
                        .buttonStyle(PopupButtonStyle())
                    }

                    if let group = ExerciseLibrary.exercise(named: exerciseName)?.muscleGroup {
                        NavigationLink {
                            SwapPickList(group: group, avoiding: planNames, onPick: choose)
                        } label: {
                            BigButtonLabel(title: "Something else", color: .black)
                        }
                        .buttonStyle(SolidWhiteButtonStyle())
                        .padding(.top, 6)
                    }
                }
                .padding(20)
            }
            .background(Theme.background)
            .navigationTitle("Machine taken?")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .tint(.white)
                }
            }
        }
    }

    private var intro: String {
        let busy = ExerciseSwap.busyEquipment(for: exerciseName).map { " without the \($0)" } ?? ""
        return "Instead of \(exerciseName), try one of these. They work the same muscles\(busy)."
    }

    private func choose(_ exercise: LibraryExercise) {
        store.swap(exerciseName, for: exercise, in: session)
        dismiss()
    }
}

/// One suggested swap: its name, equipment, and where to start.
private struct SwapOptionCard: View {
    let exercise: LibraryExercise
    let suggestion: Suggestion?

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(exercise.name)
                    .font(.custom(AppFont.main, size: 19, relativeTo: .headline))
                    .foregroundStyle(Theme.mainText)
                    .multilineTextAlignment(.leading)
                Text(exercise.equipmentSummary)
                    .appFont(.subheadline)
                if let suggestion {
                    Text("Start with \(suggestion.sets) × \(SetFormat.summary(reps: suggestion.reps, weightKg: suggestion.weightKg, timed: exercise.isTimed))")
                        .font(.custom(AppFont.main, size: 14, relativeTo: .footnote))
                        .foregroundStyle(.black)
                        .padding(.top, 2)
                }
            }
            Spacer(minLength: 8)
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 38, height: 38)
                .background(Circle().fill(.white))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.panel))
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityHint("Swaps it into your workout")
    }
}

/// Every exercise for a muscle group, searchable; tap one to swap it in.
private struct SwapPickList: View {
    let group: MuscleGroup
    let avoiding: [String]
    let onPick: (LibraryExercise) -> Void

    @State private var search = ""

    var body: some View {
        let available = ExerciseLibrary.exercises(in: group).filter { !avoiding.contains($0.name) }
        let shown = search.trimmingCharacters(in: .whitespaces).isEmpty
            ? available : ExerciseLibrary.search(search, in: available)
        List {
            Section {
                if shown.isEmpty {
                    Text("No \(group.title.lowercased()) exercises match “\(search)”")
                        .appFont(.subheadline)
                }
                ForEach(shown) { exercise in
                    Button {
                        onPick(exercise)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(exercise.name)
                                Text(group == .legs ? "\(exercise.primaryMuscle.title) · \(exercise.equipmentSummary)"
                                     : exercise.equipmentSummary)
                                    .appFont(.caption)
                            }
                            Spacer()
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .listRowBackground(Theme.panel)
        }
        .appFont(.body)
        .themedList()
        .searchable(text: $search, prompt: "Search \(group.title.lowercased())")
        .navigationTitle(group.title)
    }
}
