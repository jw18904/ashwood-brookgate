import SwiftUI

/// The exercise being done now. Everything happens on the card: the set chips pick a set,
/// the − value + tiles set its reps (or seconds) and weight, and one button logs it
/// (or starts the countdown for a hold). Tap a ticked set to change or delete it.
struct CurrentExerciseCard: View {
    @EnvironmentObject private var store: WorkoutLogStore
    @EnvironmentObject private var restTimer: RestTimer
    @EnvironmentObject private var holdTimer: HoldTimer

    let session: WorkoutSession
    let item: PlanItem
    /// Called after saving a change to an exercise whose sets are all done, so it folds up again.
    /// Where this exercise sits in its superset, if it's in one.
    var superset: SupersetPosition? = nil
    /// Whether to start resting after logging a set (false mid-way round a superset).
    var restsAfter: (Int) -> Bool = { _ in true }
    /// Shows "Machine taken?" (before any set is logged) to swap the exercise for another.
    var onMachineTaken: (() -> Void)? = nil
    let onDoneEditing: () -> Void

    /// The set tapped; nil means the next set still to do.
    @State private var selected: Int?
    @State private var reps = 10
    @State private var weightText = ""
    @FocusState private var weightFocused: Bool

    private var logs: [ExerciseLog] { session.sets(for: item.exerciseName) }
    private var rowCount: Int { max(item.sets, logs.map(\.setNumber).max() ?? 0, 1) }
    private var nextSet: Int? { (1...rowCount).first { n in !logs.contains { $0.setNumber == n } } }
    private var setNumber: Int { selected ?? nextSet ?? rowCount }
    private var selectedLog: ExerciseLog? { logs.first { $0.setNumber == setNumber } }
    private var scheme: RepScheme? { ExerciseLibrary.exercise(named: item.exerciseName).map(Progression.scheme(for:)) }
    private var repsLabel: String { scheme.map { "Reps (\($0.rangeText))" } ?? "Reps" }

    private var isCardio: Bool { CardioLibrary.isCardio(item.exerciseName) }
    /// Cardio is set in minutes (stored as seconds, like holds).
    private var minutes: Binding<Int> {
        Binding(get: { max(1, reps / 60) }, set: { reps = $0 * 60 })
    }

    private var holdingThisSet: Bool {
        holdTimer.current?.exerciseName == item.exerciseName && holdTimer.current?.setNumber == setNumber
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header

            VStack(alignment: .leading, spacing: 2) {
                Text(item.exerciseName)
                    .font(.custom(AppFont.main, size: 24, relativeTo: .title2))
                    .foregroundStyle(Theme.mainText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                if let exercise = ExerciseLibrary.exercise(named: item.exerciseName) {
                    Text("\(exercise.primaryMuscle.title) · \(exercise.equipmentSummary)")
                        .appFont(.subheadline)
                }
            }

            if let onMachineTaken, logs.isEmpty, ExerciseSwap.canSwap(item.exerciseName) {
                Button(action: onMachineTaken) {
                    Label("Machine taken?", systemImage: "arrow.triangle.2.circlepath")
                        .font(.custom(AppFont.main, size: 14, relativeTo: .footnote))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(.white.opacity(0.85)))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Suggests other exercises for the same muscles")
            }

            if let advice = Progression.suggest(for: item.exerciseName, store: store, excluding: session,
                                                plannedSets: item.sets) {
                AdviceLine(suggestion: advice)
            }

            if let superset {
                Label(superset.nextName.map { "Superset: next is \($0), then rest." } ?? "Superset: rest after this one.",
                      systemImage: "arrow.turn.down.right")
                    .appFont(.footnote)
            }

            if isCardio {
                SetupTile(label: "Minutes") {
                    NumberStepper(value: minutes, range: CardioLibrary.minuteRange, step: 5)
                }
                .disabled(holdingThisSet)
            } else {
            setChips

            HStack(spacing: 10) {
                SetupTile(label: item.isTimed ? "Seconds" : repsLabel) {
                    NumberStepper(value: $reps, range: item.isTimed ? 5...600 : 1...100, step: item.isTimed ? 5 : 1)
                }
                SetupTile(label: "Weight") {
                    WeightStepper(text: $weightText, focus: $weightFocused, compact: true)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .disabled(holdingThisSet)
            }

            actionButtons

            if let lastTime = store.lastTimeText(for: item.exerciseName, excluding: session) {
                Label {
                    Text(lastTime)
                } icon: {
                    Image(systemName: "clock.arrow.circlepath")
                }
                .appFont(.caption)
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(.white.opacity(0.14)))
        .overlay(GlowOutline(cornerRadius: 28))
        .onAppear(perform: loadValues)
        .onChange(of: setNumber) { loadValues() }
        .onChange(of: logs.count) { loadValues() }
        .sensoryFeedback(.success, trigger: logs.count)
        .toolbar {
            // Only for the weight field; the reps/seconds keypad brings its own Done.
            if weightFocused {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { weightFocused = false }
                        .tint(.black)
                }
            }
        }
    }

    // MARK: - Parts

    private var header: some View {
        HStack(spacing: 10) {
            NowBadge()
            if let superset {
                Text("\(superset.letter) · \(superset.position)/\(superset.count)")
                    .font(.custom(AppFont.main, size: 13, relativeTo: .caption))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(.white.opacity(0.5)))
                    .accessibilityLabel("Superset \(superset.letter), exercise \(superset.position) of \(superset.count)")
            }
            Text("Set \(setNumber) of \(rowCount)")
                .font(.custom(AppFont.main, size: 15, relativeTo: .subheadline))
                .foregroundStyle(Theme.mainText)
                .contentTransition(.numericText(value: Double(setNumber)))
            Spacer()
            NavigationLink(value: HomeRoute.progress(item.exerciseName)) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(.white.opacity(0.2)))
            }
            .accessibilityLabel("\(item.exerciseName) progress")
        }
    }

    /// One circle per set (black with a tick when logged), the chosen one ringed, then + to add a set.
    private var setChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(1...rowCount, id: \.self) { n in
                    let log = logs.first { $0.setNumber == n }
                    Button {
                        withAnimation(.snappy(duration: 0.25)) { selected = n == nextSet ? nil : n }
                    } label: {
                        SetChip(number: n, log: log, isSelected: n == setNumber)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(log.map { "Set \(n), done, \($0.setSummary). Edit" } ?? "Set \(n)")
                }
                Button {
                    withAnimation(.snappy(duration: 0.25)) {
                        store.addSet(to: session, exerciseName: item.exerciseName)
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .overlay(Circle().strokeBorder(.white.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add a set")
            }
            .padding(4)
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        if holdingThisSet {
            Label(isCardio ? "In progress…" : "Holding…", systemImage: "timer")
                .font(.appFont(.headline))
                .foregroundStyle(Theme.mainText)
                .symbolEffect(.pulse)
                .frame(maxWidth: .infinity)
                .padding()
                .overlay(Capsule().stroke(.white.opacity(0.7), lineWidth: 1.5))
        } else if let log = selectedLog {
            HStack(spacing: 10) {
                Button {
                    withAnimation(.snappy) {
                        store.delete(log)
                        selected = nil
                    }
                } label: {
                    Text("Delete")
                        .font(.appFont(.headline))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .overlay(Capsule().stroke(.white.opacity(0.7), lineWidth: 1.5))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .frame(width: 120)

                Button {
                    weightFocused = false
                    store.update(log, reps: reps, weightKg: SetFormat.parseKg(weightText))
                    let allDone = nextSet == nil
                    withAnimation(.snappy) { selected = nil }
                    if allDone { onDoneEditing() }
                } label: {
                    BigButtonLabel(title: "Save set \(setNumber)", color: .black)
                }
                .buttonStyle(SolidWhiteButtonStyle())
            }
        } else {
            Button(action: logSelectedSet) {
                BigButtonLabel(title: item.isTimed ? (isCardio ? "Start \(SetFormat.seconds(reps))" : "Start \(reps)s")
                               : "Log set \(setNumber)", color: .black)
            }
            .buttonStyle(SolidWhiteButtonStyle())
            .disabled(holdTimer.current != nil)
        }
    }

    // MARK: - Actions

    /// Values for the chosen set: what was logged, else the set before it, else the plan.
    private func loadValues() {
        let source = selectedLog ?? logs.filter { $0.setNumber < setNumber }.max { $0.setNumber < $1.setNumber }
        reps = source?.reps ?? item.reps
        weightText = SetFormat.editable(source.map(\.weightKg) ?? item.weightKg)
    }

    /// Rest after a set, unless more of the superset round is still to do.
    private func restIfRoundDone(after setNumber: Int) {
        if restsAfter(setNumber) {
            restTimer.start(suggested: scheme?.restSeconds)
        } else {
            restTimer.skip()
        }
    }

    private func logSelectedSet() {
        weightFocused = false
        let number = setNumber
        let weightKg = SetFormat.parseKg(weightText)
        if item.isTimed {
            restTimer.skip()
            holdTimer.start(exerciseName: item.exerciseName, setNumber: number, seconds: reps) { held in
                store.logSet(in: session, exerciseName: item.exerciseName, setNumber: number,
                             reps: held, weightKg: weightKg)
                restIfRoundDone(after: number)
            }
        } else {
            withAnimation(.snappy) {
                store.logSet(in: session, exerciseName: item.exerciseName, setNumber: number,
                             reps: reps, weightKg: weightKg)
                selected = nil
            }
            restIfRoundDone(after: number)
        }
    }
}

/// A set's circle: black with a tick once logged, its number while still to do; ringed when chosen.
private struct SetChip: View {
    let number: Int
    let log: ExerciseLog?
    let isSelected: Bool

    var body: some View {
        ZStack {
            if log != nil {
                Circle().fill(.black)
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .black))
                    .foregroundStyle(.white)
            } else {
                Circle().fill(.white.opacity(isSelected ? 0.95 : 0.22))
                Text("\(number)")
                    .font(.custom(AppFont.main, size: 16, relativeTo: .body))
                    .foregroundStyle(isSelected ? .black : .white)
            }
        }
        .frame(width: 40, height: 40)
        .padding(3)
        .overlay(Circle().stroke(.white, lineWidth: isSelected ? 2.5 : 0))
        .scaleEffect(isSelected ? 1.08 : 1)
    }
}

/// An exercise's place in its superset, for the NOW card.
struct SupersetPosition {
    let letter: String
    let position: Int
    let count: Int
    /// The exercise to do next in this round, or nil when it's time to rest.
    let nextName: String?
}
