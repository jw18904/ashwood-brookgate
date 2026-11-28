import SwiftUI

/// Step 2 of "Create my own workout": choose sets, reps and weight for each exercise.
struct WorkoutSetupView: View {
    let onDone: (CustomWorkout) -> Void

    @State private var items: [SetupItem]

    init(exercises: [LibraryExercise], onDone: @escaping (CustomWorkout) -> Void) {
        self.onDone = onDone
        _items = State(initialValue: exercises.map { SetupItem(exercise: $0) })
    }

    var body: some View {
        List {
            ForEach($items) { $item in
                Section {
                    Stepper(value: $item.sets, in: 1...10) {
                        LabeledContent("Sets", value: "\(item.sets)")
                    }
                    Stepper(value: $item.reps, in: 1...50) {
                        LabeledContent("Reps per set", value: "\(item.reps)")
                    }
                    HStack {
                        Text("Weight")
                        Spacer()
                        TextField("0", text: $item.weightText)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                        Text("kg")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text(item.exercise.name)
                        .font(.caslon(.headline))
                        .foregroundStyle(.primary)
                        .textCase(nil)
                }
            }
            .onDelete { items.remove(atOffsets: $0) }

            Section {
                EmptyView()
            } footer: {
                Text("Leave the weight at 0 for bodyweight. Swipe left on an exercise to remove it.")
            }
        }
        .navigationTitle("Sets & weights")
        .safeAreaInset(edge: .bottom) {
            Button {
                onDone(CustomWorkout(exercises: items.map(\.planned)))
            } label: {
                BigButtonLabel(title: "Done")
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .disabled(items.isEmpty)
            .padding()
            .background(.bar)
        }
        .hidesTabBar()
    }
}

/// Editable row state; the weight is kept as text so typing isn't lost when tapping Done.
private struct SetupItem: Identifiable {
    let id = UUID()
    let exercise: LibraryExercise
    var sets = 3
    var reps = 10
    var weightText = ""

    var planned: PlannedExercise {
        let kg = Double(weightText.replacingOccurrences(of: ",", with: "."))
        return PlannedExercise(
            exercise: exercise,
            sets: sets,
            reps: reps,
            weightKg: (kg ?? 0) > 0 ? kg : nil
        )
    }
}

#Preview {
    NavigationStack {
        WorkoutSetupView(exercises: Array(ExerciseLibrary.all.prefix(2))) { _ in }
    }
}
