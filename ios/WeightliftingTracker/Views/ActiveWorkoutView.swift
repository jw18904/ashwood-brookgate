import SwiftUI

/// The workout itself. Everything is saved as you go, so you can leave and resume later.
///
/// The exercise being done now is a large card with a glowing outline where each set is
/// adjusted and logged in place (CurrentExerciseCard); finished exercises fold up with black text and a tick, and upcoming ones
/// shrink and fade slightly. Finishing an exercise springs the next one into focus.
struct ActiveWorkoutView: View {
    @EnvironmentObject private var store: WorkoutLogStore
    @EnvironmentObject private var restTimer: RestTimer
    @EnvironmentObject private var holdTimer: HoldTimer

    let session: WorkoutSession
    let onFinish: () -> Void

    @State private var showingPicker = false
    @State private var showingOrder = false
    @State private var confirmingDiscard = false
    /// The "Never give me this?" pop-up, and which exercise it's about.
    @State private var askingNever = false
    @State private var neverName = ""
    /// Exercises with every set logged (to spot the one just finished), and the one getting a
    /// quick well done for matching or beating last time.
    @State private var finishedNames: Set<String> = []
    @State private var cheering: String?
    /// Folded-away Cardio and Cool-down sections (remembered between workouts).
    @AppStorage("workoutCardioCollapsed") private var cardioCollapsed = false
    @AppStorage("workoutCooldownCollapsed") private var cooldownCollapsed = false
    /// The ⋯ "Workout options" pop-up.
    @State private var showingOptions = false
    @State private var confirmingFinish = false
    /// An exercise the user tapped to do (or edit) out of order.
    @State private var chosenName: String?
    /// The "Workout done!" screen, shown after finishing a workout with sets logged.
    @State private var showingComplete = false
    /// The exercise just finished, whose "How did that feel?" panel is showing.
    @State private var feelPrompt: String?
    /// Exercises whose panel was skipped (they can still be rated on their card).
    @State private var skippedFeel: Set<String> = []
    /// "Finish workout" pop-up, offered once every exercise is done.
    @State private var offeringFinish = false
    /// Whether that pop-up has already been offered (so "Not yet" doesn't bring it straight back).
    @State private var offeredFinish = false
    /// Hold-and-drag reordering: the card being dragged (where it started, how far it's moved),
    /// the order while dragging (the other cards slide up or down to make room), and where each
    /// card is, to know when to make room.
    @State private var drag: (id: UUID, startMinY: CGFloat, translation: CGFloat)?
    @State private var liveOrder: [PlanItem]?
    @State private var cardFrames: [UUID: CGRect] = [:]
    /// So letting go after a drag doesn't also count as tapping the card.
    @State private var lastDrop = Date.distantPast
    /// The card being moved by its ≡ handle (so the hold-to-drag on the same card stays out of it).
    @State private var handleDrag: UUID?

    private var loggedCount: Int { session.loggedSets.count }
    private var plannedCount: Int {
        session.plan.reduce(0) { $0 + rowCount(for: $1) }
    }

    /// The exercise in focus: the one tapped, otherwise the first with sets still to do.
    private var currentName: String? {
        if let chosenName, session.plan.contains(where: { $0.exerciseName == chosenName }) {
            return chosenName
        }
        guard let next = session.plan.first(where: { !isDone($0) }) else { return nil }
        // In a superset, go round the group: whichever exercise has done the fewest sets goes next.
        if let id = next.supersetID {
            return session.plan.filter { $0.supersetID == id && !isDone($0) }
                .min { session.sets(for: $0.exerciseName).count < session.sets(for: $1.exerciseName).count }?
                .exerciseName
        }
        return next.exerciseName
    }

    private static let focusSpring = Animation.spring(response: 0.55, dampingFraction: 0.82)

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 12) {
                    workoutClock

                    ForEach(shownPlan) { item in
                        if item.id == shownPlan.first(where: { CardioLibrary.isCardio($0.exerciseName) })?.id {
                            sectionHeader("Cardio", systemImage: "heart",
                                          items: shownPlan.filter { CardioLibrary.isCardio($0.exerciseName) },
                                          collapsed: $cardioCollapsed)
                        }
                        if item.id == shownPlan.first(where: { StretchLibrary.isStretch($0.exerciseName) })?.id {
                            sectionHeader("Cool-down", systemImage: "leaf",
                                          items: shownPlan.filter { StretchLibrary.isStretch($0.exerciseName) },
                                          collapsed: $cooldownCollapsed)
                        }
                        if !isFolded(item) {
                            if let header = supersetHeader(for: item) {
                                Label(header, systemImage: "link")
                                    .appFont(.headline)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.top, 6)
                            }
                            Group {
                                if item.exerciseName == currentName {
                                    CurrentExerciseCard(session: session, item: item,
                                                        superset: supersetPosition(for: item),
                                                        restsAfter: { CardioLibrary.isCardio(item.exerciseName) ? false
                                                                      : roundComplete(item: item, setNumber: $0) },
                                                        onNever: canNever(item.exerciseName) ? { askNever(item.exerciseName) } : nil,
                                                        onDoneEditing: { chosenName = nil })
                                        .transition(.asymmetric(insertion: .scale(scale: 0.94).combined(with: .opacity),
                                                                removal: .opacity))
                                } else if isDone(item) {
                                    doneCard(item)
                                        .transition(.opacity)
                                } else {
                                    upcomingCard(item)
                                        .transition(.opacity)
                                }
                            }
                            .padding(.leading, item.supersetID == nil ? 0 : 16)
                            .overlay(alignment: .leading) {
                                // One white bracket down the side of the superset's cards.
                                if let index = shownPlan.firstIndex(where: { $0.id == item.id }),
                                   let part = shownPlan.bracketPart(at: index) {
                                    SupersetBracket(part: part)
                                }
                            }
                            // The quick well done: a flash and glow round the card, and a little pop.
                            // On the row, so it shows while the card folds up from the big one.
                            .overlay {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                                        .fill(.white.opacity(0.22))
                                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                                        .stroke(.white, lineWidth: 3)
                                        .shadow(color: .white.opacity(0.9), radius: 10)
                                }
                                .padding(.leading, item.supersetID == nil ? 0 : 16)
                                .opacity(cheering == item.exerciseName ? 1 : 0)
                                .allowsHitTesting(false)
                            }
                            .scaleEffect(cheering == item.exerciseName ? 1.05 : 1)
                            // Hold a finished or upcoming card to pick it up, then drag it up or down.
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.listSpace)) } action: {
                                cardFrames[item.id] = $0
                            }
                            .scaleEffect(drag?.id == item.id ? 1.03 : 1)
                            .shadow(color: .black.opacity(drag?.id == item.id ? 0.25 : 0), radius: 16, y: 8)
                            .offset(y: dragOffset(for: item))
                            .zIndex(drag?.id == item.id ? 1 : 0)
                            .gesture(HoldAndDrag(isEnabled: item.exerciseName != currentName && handleDrag == nil,
                                                 onChanged: { if handleDrag == nil { dragged(item, by: $0) } },
                                                 onEnded: { if handleDrag == nil, drag != nil { drop() } }))
                            .id(item.exerciseName)
                        }
                    }

                    Button {
                        showingPicker = true
                    } label: {
                        Label("Add exercises", systemImage: "plus.circle")
                            .font(.appFont(.headline))
                            .foregroundStyle(Theme.mainText)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .overlay(Capsule().stroke(.white.opacity(0.7), lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 8)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .coordinateSpace(.named(Self.listSpace))
                .sensoryFeedback(.impact(weight: .medium), trigger: drag?.id)
                .sensoryFeedback(.selection, trigger: liveOrder?.map(\.id))
                .animation(Self.focusSpring, value: currentName)
                .animation(Self.focusSpring, value: loggedCount)
            }
            .scrollDisabled(drag != nil)
            .background(Theme.background)
            .onAppear {
                if let currentName { proxy.scrollTo(currentName, anchor: UnitPoint(x: 0.5, y: 0.28)) }
            }
            .onChange(of: currentName) { _, name in
                guard let name else { return }
                withAnimation(Self.focusSpring) {
                    proxy.scrollTo(name, anchor: UnitPoint(x: 0.5, y: 0.28))
                }
            }
        }
        .onChange(of: loggedCount) {
            // As soon as an exercise's last set is logged (in a superset too), ask how it felt.
            if let finished = justFinishedNeedingFeel() {
                withAnimation(.snappy) { feelPrompt = finished }
            }
            // Once the chosen exercise is finished, go back to the natural order.
            // (In a superset, let it carry on round the group.)
            if let chosenName, let item = session.plan.first(where: { $0.exerciseName == chosenName }),
               isDone(item) || item.supersetID != nil {
                self.chosenName = nil
            }
            cheerNewlyFinished()
            offerFinishIfAllDone()
        }
        .onChange(of: feelPrompt) { offerFinishIfAllDone() }
        // Rating an exercise on its card can be the last thing left before finishing.
        .onChange(of: unratedCount) { offerFinishIfAllDone() }
        .onAppear { finishedNames = Set(session.plan.filter { isDone($0) }.map(\.exerciseName)) }
        .sensoryFeedback(.impact(weight: .medium), trigger: currentName)
        .sensoryFeedback(.impact(weight: .heavy), trigger: cheering) { _, new in new != nil }
        .navigationTitle(session.name)
        .hidesTabBar()
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                if let name = feelPrompt, needsFeel(name) {
                    FeelPrompt(exerciseName: name, onPick: { value in
                        withAnimation(.snappy) {
                            store.setFeel(value, in: session, exerciseName: name)
                            feelPrompt = nil
                        }
                    }, onSkip: {
                        withAnimation(.snappy) {
                            skippedFeel.insert(name)
                            feelPrompt = nil
                        }
                    })
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                if holdTimer.current != nil {
                    HoldTimerBar()
                } else if restTimer.isRunning {
                    RestTimerBar()
                }
            }
        }
        .sensoryFeedback(.success, trigger: restTimer.finishedCount)
        .sensoryFeedback(.success, trigger: holdTimer.finishedCount)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Finish") {
                    if loggedCount < plannedCount {
                        withoutAnimation { confirmingFinish = true }
                    } else {
                        finish()
                    }
                }
                .tint(.white)
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    withoutAnimation { showingOptions = true }
                } label: {
                    Label("Workout options", systemImage: "ellipsis")
                }
                .tint(.white)
            }
        }
        .fullScreenCover(isPresented: $showingOptions) {
            WorkoutOptionsPopup(
                restChoice: $restTimer.choice,
                onOrder: { closeOptions { showingOrder = true } },
                onDiscard: { closeOptions { withoutAnimation { confirmingDiscard = true } } },
                onClose: { withoutAnimation { showingOptions = false } }
            )
            .presentationBackground(.ultraThinMaterial)
        }
        .fullScreenCover(isPresented: $confirmingFinish) {
            ConfirmPopup(
                title: "Finish workout?",
                message: finishMessage,
                confirmTitle: "Finish",
                onConfirm: {
                    withoutAnimation { confirmingFinish = false }
                    finish()
                },
                onResume: { withoutAnimation { confirmingFinish = false } }
            )
            .presentationBackground(.ultraThinMaterial)
        }
        .fullScreenCover(isPresented: $offeringFinish) {
            ConfirmPopup(
                title: "Finish workout",
                message: "That's every exercise done. Nice work.",
                confirmTitle: "Finish",
                confirmIsDestructive: false,
                cancelTitle: "Not yet",
                onConfirm: {
                    withoutAnimation { offeringFinish = false }
                    finish()
                },
                onResume: { withoutAnimation { offeringFinish = false } }
            )
            .presentationBackground(.ultraThinMaterial)
        }
        .fullScreenCover(isPresented: $confirmingDiscard) {
            ConfirmPopup(
                title: "Discard workout?",
                message: "This deletes the workout and every set logged in it.",
                confirmTitle: "Discard",
                onConfirm: {
                    withoutAnimation { confirmingDiscard = false }
                    restTimer.skip()
                    holdTimer.cancel()
                    store.delete(session)
                    onFinish()
                },
                onResume: { withoutAnimation { confirmingDiscard = false } }
            )
            .presentationBackground(.ultraThinMaterial)
        }
        .fullScreenCover(isPresented: $askingNever) {
            ConfirmPopup(
                title: "Never give me this?",
                message: neverMessage,
                confirmTitle: "Never again",
                cancelTitle: "Keep it",
                onConfirm: confirmNever,
                onResume: { withoutAnimation { askingNever = false } }
            )
            .presentationBackground(.ultraThinMaterial)
        }
        .fullScreenCover(isPresented: $showingComplete) {
            WorkoutCompleteView(session: session) {
                showingComplete = false
                onFinish()
            }
        }
        .sheet(isPresented: $showingOrder) {
            PlanOrderSheet(items: session.plan, name: \.exerciseName, detail: { item in
                let done = session.sets(for: item.exerciseName).count
                return done == 0 ? "\(item.sets) sets" : "\(done) of \(rowCount(for: item)) sets done"
            }, isDone: { isDone($0) }) { plan in
                withAnimation(Self.focusSpring) {
                    chosenName = nil
                    store.setPlan(plan, for: session)
                }
            }
        }
        .sheet(isPresented: $showingPicker) {
            NavigationStack {
                ExercisePickerView(buttonTitle: "Add") { selected in
                    store.addExercises(selected, to: session)
                    showingPicker = false
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showingPicker = false }
                    }
                }
            }
        }
    }

    // MARK: - Cards

    /// How long the workout's been going, big at the top of the page.
    private var workoutClock: some View {
        Text(session.startedAt, style: .timer)
            .font(.custom(AppFont.main, size: 34, relativeTo: .largeTitle))
            .foregroundStyle(Theme.mainText)
            .monospacedDigit()
            .frame(maxWidth: .infinity)
            .padding(.bottom, 4)
            .accessibilityLabel("Workout time")
    }

    /// A finished exercise, folded up: black text, a tick and what was done. Tap to edit its sets.
    private func doneCard(_ item: PlanItem) -> some View {
        let logs = session.sets(for: item.exerciseName)
        let needsFeel = !StretchLibrary.isStretch(item.exerciseName) && !CardioLibrary.isCardio(item.exerciseName)
            && !logs.contains { $0.feel != nil }
            && feelPrompt != item.exerciseName   // the pop-up is already asking
        return VStack(spacing: 0) {
        HStack(spacing: 0) {
        Button {
            guard drag == nil, Date.now.timeIntervalSince(lastDrop) > 0.4 else { return }
            chosenName = item.exerciseName
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .black))
                    .foregroundStyle(Theme.background)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(.black))
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.exerciseName)
                        .font(.custom(AppFont.main, size: 18, relativeTo: .headline))
                        .foregroundStyle(.black)
                    Text(logs.setsSummary)
                        .appFont(.caption)
                }
                Spacer()
                if logs.contains(where: store.isPersonalRecord) {
                    PRBadge()
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, canNever(item.exerciseName) ? 4 : 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.exerciseName), done. Edit sets")
        neverButton(item, color: .black)
        }
        if needsFeel {
            FeelPicker { value in
                withAnimation(.snappy) { store.setFeel(value, in: session, exerciseName: item.exerciseName) }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
            .transition(.opacity)
        }
        }
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.panel))
    }

    /// An exercise still to come: smaller and faded. Tap to do it now instead; drag the ≡ handle
    /// to move it up or down the workout.
    private func upcomingCard(_ item: PlanItem) -> some View {
        let done = session.sets(for: item.exerciseName).count
        return HStack(spacing: 0) {
            dragHandle(item)
            Button {
                guard drag == nil, Date.now.timeIntervalSince(lastDrop) > 0.4 else { return }
                chosenName = item.exerciseName
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.exerciseName)
                            .font(.custom(AppFont.main, size: 18, relativeTo: .headline))
                            .foregroundStyle(Theme.mainText)
                        Text("\(item.sets) × \(item.setSummary)")
                            .appFont(.caption)
                    }
                    Spacer()
                    Text("\(done)/\(rowCount(for: item))")
                        .appFont(.subheadline)
                }
                .padding(.leading, 2)
                .padding(.trailing, canNever(item.exerciseName) ? 4 : 16)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(item.exerciseName), up next. Do it now")
            neverButton(item, color: Theme.mainText)
        }
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.panel))
        .opacity(0.6)
        .scaleEffect(0.96)
    }

    // MARK: - Never give me this

    /// Whether a card gets the ⊘ button: library exercises not already on the never list.
    private func canNever(_ name: String) -> Bool {
        guard ExercisePreferences.applies(to: name), let exercise = ExerciseLibrary.exercise(named: name) else { return false }
        return !ExercisePreferences.isNever(exercise)
    }

    /// The ⊘ button on a finished or upcoming card.
    @ViewBuilder
    private func neverButton(_ item: PlanItem, color: Color) -> some View {
        if canNever(item.exerciseName) {
            Button {
                guard drag == nil, Date.now.timeIntervalSince(lastDrop) > 0.4 else { return }
                askNever(item.exerciseName)
            } label: {
                Image(systemName: "nosign")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(color.opacity(0.7))
                    .frame(width: 40, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, 4)
            .accessibilityLabel("Never give me \(item.exerciseName)")
        }
    }

    private func askNever(_ name: String) {
        neverName = name
        withoutAnimation { askingNever = true }
    }

    /// Sets logged today are kept; an exercise with none comes out of the workout.
    private var neverMessage: String {
        let logged = !session.sets(for: neverName).isEmpty
        return "\(neverName) won't come up in Milo's workouts again"
            + (logged ? ". Your sets today are kept." : ", and it'll come out of this one.")
            + " You can undo this in the Exercises tab."
    }

    private func confirmNever() {
        withoutAnimation { askingNever = false }
        guard let exercise = ExerciseLibrary.exercise(named: neverName) else { return }
        ExercisePreferences.setNever(true, exercise)
        if session.sets(for: neverName).isEmpty {
            let name = neverName
            if chosenName == name { chosenName = nil }
            withAnimation(Self.focusSpring) {
                store.setPlan(session.plan.filter { $0.exerciseName != name }, for: session)
            }
            offerFinishIfAllDone()
        }
    }

    // MARK: - Sets

    /// Planned sets, or more if extra sets were logged.
    private func rowCount(for item: PlanItem) -> Int {
        max(item.sets, session.sets(for: item.exerciseName).map(\.setNumber).max() ?? 0, 1)
    }

    // MARK: - How did that feel?

    /// Whether an exercise is finished and still waiting for its 1–5 rating
    /// (stretches and cardio aren't rated).
    private func needsFeel(_ name: String) -> Bool {
        guard !StretchLibrary.isStretch(name), !CardioLibrary.isCardio(name),
              let item = session.plan.first(where: { $0.exerciseName == name }), isDone(item) else { return false }
        return !session.sets(for: name).contains { $0.feel != nil }
    }

    /// The exercise whose last set was logged most recently, if it still needs rating.
    private func justFinishedNeedingFeel() -> String? {
        session.plan.map(\.exerciseName)
            .filter { needsFeel($0) && !skippedFeel.contains($0) }
            .max { (session.sets(for: $0).map(\.date).max() ?? .distantPast)
                < (session.sets(for: $1).map(\.date).max() ?? .distantPast) }
    }

    // MARK: - Supersets

    /// "Superset A" above the first exercise of each superset.
    private func supersetHeader(for item: PlanItem) -> String? {
        guard let id = item.supersetID,
              session.plan.first(where: { $0.supersetID == id })?.id == item.id,
              let letter = session.plan.supersetLetters()[id] else { return nil }
        return "Superset \(letter)"
    }

    private func supersetPosition(for item: PlanItem) -> SupersetPosition? {
        guard let id = item.supersetID else { return nil }
        let group = session.plan.filter { $0.supersetID == id }
        guard group.count > 1, let index = group.firstIndex(where: { $0.id == item.id }) else { return nil }
        // Next: the next exercise round the group that still needs this round's set.
        let round = session.sets(for: item.exerciseName).count + 1
        let others = (group[(index + 1)...] + group[..<index]).filter { other in
            rowCount(for: other) >= round && !session.sets(for: other.exerciseName).contains { $0.setNumber == round }
        }
        return SupersetPosition(letter: session.plan.supersetLetters()[id] ?? "A", position: index + 1,
                                count: group.count, nextName: others.first?.exerciseName)
    }

    /// After logging `setNumber` of an exercise: rest only once every exercise in its superset
    /// has done that set (always true outside a superset).
    private func roundComplete(item: PlanItem, setNumber: Int) -> Bool {
        guard let id = item.supersetID else { return true }
        return session.plan.filter { $0.supersetID == id && $0.id != item.id }.allSatisfy { other in
            rowCount(for: other) < setNumber
                || session.sets(for: other.exerciseName).contains { $0.setNumber == setNumber }
        }
    }

    private func isDone(_ item: PlanItem) -> Bool {
        let logged = Set(session.sets(for: item.exerciseName).map(\.setNumber))
        return (1...rowCount(for: item)).allSatisfy(logged.contains)
    }

    // MARK: - A quick well done

    /// After an exercise's last set: a half-second pop if nothing dropped since last time.
    private func cheerNewlyFinished() {
        let done = Set(session.plan.filter { isDone($0) }.map(\.exerciseName))
        let newlyDone = done.subtracting(finishedNames)
        finishedNames = done
        guard let name = newlyDone.first(where: { heldOrImproved($0) }) else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(80))
            // In for 0.15s, held for 0.2s, out for 0.15s: half a second in all.
            withAnimation(.easeOut(duration: 0.15)) { cheering = name }
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(.easeIn(duration: 0.15)) { cheering = nil }
        }
    }

    /// Smashed it: no set dropped from the one before (no less weight, and at the same weight no
    /// fewer reps or seconds), and, if it's been done before, no worse than last time (the same or
    /// a heavier top weight, and at that weight at least as many reps in total). Not for stretches
    /// or cardio.
    private func heldOrImproved(_ name: String) -> Bool {
        guard !StretchLibrary.isStretch(name), !CardioLibrary.isCardio(name) else { return false }
        let today = session.sets(for: name).sorted { $0.setNumber < $1.setNumber }
        guard !today.isEmpty else { return false }
        for (previous, set) in zip(today, today.dropFirst()) {
            let before = previous.weightKg ?? 0, now = set.weightKg ?? 0
            if now < before - 0.01 { return false }
            if abs(now - before) < 0.01 && set.reps < previous.reps { return false }
        }
        let before = store.lastPerformance(of: name, excluding: session)
        guard !before.isEmpty else { return true }   // a first go with no drop counts
        let topNow = today.compactMap(\.weightKg).max() ?? 0
        let topBefore = before.compactMap(\.weightKg).max() ?? 0
        if topNow > topBefore + 0.01 { return true }
        if topNow < topBefore - 0.01 { return false }
        func reps(_ sets: [ExerciseLog]) -> Int {
            sets.filter { abs(($0.weightKg ?? 0) - topNow) < 0.01 }.map(\.reps).reduce(0, +)
        }
        return reps(today) >= reps(before)
    }

    /// What's left when finishing early. Cool-down stretches aren't counted as exercises: with
    /// 2 exercises left it's "another 2 exercises to do"; with only stretches left, it says so.
    private var finishMessage: String {
        if loggedCount == 0 { return "You haven't logged any exercises yet." }
        let exercisesLeft = session.plan.filter { !StretchLibrary.isStretch($0.exerciseName) && !isDone($0) }.count
        if exercisesLeft > 0 {
            return exercisesLeft == 1 ? "You've still got 1 more exercise to do."
                : "You've still got another \(exercisesLeft) exercises to do."
        }
        let stretchesLeft = session.plan.filter { StretchLibrary.isStretch($0.exerciseName) && !isDone($0) }.count
        return stretchesLeft == 1 ? "You've still got 1 stretch left in your cool-down."
            : "You've still got \(stretchesLeft) stretches left in your cool-down."
    }

    /// Finished exercises still waiting for a "How did that feel?" rating, in the pop-up or on their cards.
    private var unratedCount: Int {
        session.plan.filter { needsFeel($0.exerciseName) }.count
    }

    /// Every exercise in the plan has all its sets logged.
    private var allDone: Bool {
        !session.plan.isEmpty && session.plan.allSatisfy(isDone)
    }

    /// Once the last set of the workout is logged: no rest (there's nothing left to rest for),
    /// and, once every exercise's "How did that feel?" is answered, offer to finish. (With any
    /// left unrated, Finish at the top still works whenever you like.)
    private func offerFinishIfAllDone() {
        guard allDone else {
            offeredFinish = false   // e.g. exercises were added, so offer again when they're done
            return
        }
        restTimer.skip()
        guard feelPrompt == nil, unratedCount == 0, !offeredFinish else { return }
        offeredFinish = true
        Task {
            try? await Task.sleep(for: .milliseconds(450))   // let the last tick land first
            guard allDone, feelPrompt == nil, unratedCount == 0, !showingComplete else {
                offeredFinish = false
                return
            }
            withoutAnimation { offeringFinish = true }
        }
    }

    // MARK: - Hold and drag to reorder

    /// ≡ on an upcoming card: grab it and drag straight away, no hold needed.
    private func dragHandle(_ item: PlanItem) -> some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(Theme.mainText)
            .frame(width: 44, height: 52)
            .contentShape(Rectangle())
            .highPriorityGesture(
                // Measured on the screen, not the card, since the card moves with the finger.
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { value in
                        handleDrag = item.id
                        dragged(item, by: value.translation.height)
                    }
                    .onEnded { _ in
                        handleDrag = nil
                        if drag != nil { drop() }
                    }
            )
            .accessibilityLabel("Move \(item.exerciseName)")
            .accessibilityHint("Drag up or down to change the order")
    }

    private static let listSpace = "workoutList"

    /// The plan as shown: while a card is being dragged, the order it would drop into.
    private var shownPlan: [PlanItem] { liveOrder ?? session.plan }

    /// How far the dragged card sits from its place in the list, so it stays under your finger.
    private func dragOffset(for item: PlanItem) -> CGFloat {
        guard let drag, drag.id == item.id, let frame = cardFrames[item.id] else { return 0 }
        return drag.startMinY + drag.translation - frame.minY
    }

    /// Hold a card for a moment to pick it up, then drag it (see HoldAndDrag: a quick swipe on a
    /// card still scrolls the page).
    private func dragged(_ item: PlanItem, by translation: CGFloat) {
        if drag == nil, let frame = cardFrames[item.id] {
            liveOrder = session.plan
            drag = (item.id, frame.minY, 0)
        }
        guard drag?.id == item.id else { return }
        drag?.translation = translation
        makeRoom()
    }

    /// Slides the other cards up or down so there's a gap where the dragged card's middle is.
    private func makeRoom() {
        guard let drag, let order = liveOrder,
              let moving = order.first(where: { $0.id == drag.id }),
              let height = cardFrames[drag.id]?.height else { return }
        let middle = drag.startMinY + drag.translation + height / 2
        // Only cards on screen count; folded-away ones keep their place among them.
        var others = order.filter { $0.id != drag.id }
        let shown = others.filter { !isFolded($0) }
        let above = shown.filter { (cardFrames[$0.id]?.midY ?? .infinity) < middle }.count
        let to: Int
        if above == 0 {
            to = shown.first.flatMap { first in others.firstIndex { $0.id == first.id } } ?? others.count
        } else {
            to = (others.firstIndex { $0.id == shown[above - 1].id } ?? others.count - 1) + 1
        }
        others.insert(moving, at: to)
        guard others.map(\.id) != order.map(\.id) else { return }
        withAnimation(.snappy(duration: 0.25)) { liveOrder = others }
    }

    /// Whether a card is hidden in a folded Cardio or Cool-down section (the one you're on still shows).
    private func isFolded(_ item: PlanItem) -> Bool {
        guard item.exerciseName != currentName else { return false }
        if CardioLibrary.isCardio(item.exerciseName) { return cardioCollapsed }
        if StretchLibrary.isStretch(item.exerciseName) { return cooldownCollapsed }
        return false
    }

    /// "Cardio" or "Cool-down", with how many are done; tap to fold the section away or open it.
    private func sectionHeader(_ title: String, systemImage: String, items: [PlanItem],
                               collapsed: Binding<Bool>) -> some View {
        Button {
            withAnimation(Self.focusSpring) { collapsed.wrappedValue.toggle() }
        } label: {
            HStack(spacing: 10) {
                Label(title, systemImage: systemImage)
                    .appFont(.title3)
                Spacer(minLength: 8)
                Text("\(items.filter { isDone($0) }.count) of \(items.count) done")
                    .appFont(.subheadline)
                Image(systemName: "chevron.down")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.mainText)
                    .rotationEffect(.degrees(collapsed.wrappedValue ? -90 : 0))
            }
            .padding(.top, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: collapsed.wrappedValue)
        .accessibilityHint(collapsed.wrappedValue ? "Shows this section" : "Hides this section")
    }

    /// Puts the card down in its gap. It leaves a superset unless it's still next to one of its group.
    private func drop() {
        defer {
            lastDrop = .now
            withAnimation(.snappy(duration: 0.25)) {
                self.drag = nil
                self.liveOrder = nil
            }
        }
        guard let drag, var order = liveOrder,
              let i = order.firstIndex(where: { $0.id == drag.id }) else { return }
        if let group = order[i].supersetID,
           !(i > 0 && order[i - 1].supersetID == group),
           !(i + 1 < order.count && order[i + 1].supersetID == group) {
            order[i].supersetID = nil
        }
        if order != session.plan { store.setPlan(order, for: session) }
    }

    /// Closes the options pop-up, then (once it's gone) opens whatever was chosen in it.
    private func closeOptions(then next: @escaping () -> Void) {
        withoutAnimation { showingOptions = false }
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            next()
        }
    }

    private func finish() {
        restTimer.skip()
        holdTimer.cancel()
        let hadSets = !(session.sets ?? []).isEmpty
        store.finish(session)
        if hadSets {
            showingComplete = true
        } else {
            onFinish()
        }
    }
}

/// "NOW" with a softly pulsing dot, on the exercise being done.
struct NowBadge: View {
    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Theme.background)
                .frame(width: 8, height: 8)
                .phaseAnimator([false, true]) { dot, bright in
                    dot.scaleEffect(bright ? 1.25 : 0.8).opacity(bright ? 1 : 0.5)
                } animation: { _ in .easeInOut(duration: 0.8) }
            Text("NOW")
                .font(.custom(AppFont.main, size: 13, relativeTo: .caption))
                .tracking(1.5)
                .foregroundStyle(Theme.background)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Capsule().fill(.black))
        // Never squeezed by whatever shares its row (e.g. a superset's chip).
        .fixedSize()
    }
}

/// A white outline that slowly breathes, glowing brighter and softer.
struct GlowOutline: View {
    let cornerRadius: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .stroke(.white, lineWidth: 2)
            .phaseAnimator([false, true]) { outline, bright in
                outline.shadow(color: .white.opacity(bright ? 0.9 : 0.25), radius: bright ? 12 : 3)
            } animation: { _ in .easeInOut(duration: 1.6) }
            .allowsHitTesting(false)
    }
}

/// Countdown shown at the bottom of the workout while resting.
struct RestTimerBar: View {
    @EnvironmentObject private var restTimer: RestTimer

    var body: some View {
        if let end = restTimer.endDate, end > Date() {
            HStack(spacing: 12) {
                Image(systemName: "timer")
                    .foregroundStyle(.white)
                Text("Rest")
                    .appFont(.headline)
                Text(timerInterval: Date()...end, countsDown: true)
                    .appFont(.title3)
                    .monospacedDigit()
                Spacer()
                Button { restTimer.add(seconds: 15) } label: { TimerBarButtonLabel(title: "+15s") }
                    .buttonStyle(SolidWhiteButtonStyle())
                Button { restTimer.skip() } label: { TimerBarButtonLabel(title: "Skip") }
                    .buttonStyle(SolidWhiteButtonStyle())
            }
            .padding()
            .background(Theme.background)
        }
    }
}

/// Marks a set that beat the previous best for its exercise.
struct PRBadge: View {
    var body: some View {
        Label("PR", systemImage: "trophy.fill")
            .font(.custom(AppFont.main, size: 12, relativeTo: .caption))
            .foregroundStyle(Theme.goldGradient)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(.black))
            .overlay(Capsule().stroke(Theme.gold.opacity(0.6), lineWidth: 1))
            .accessibilityLabel("Personal record")
    }
}

#Preview {
    let store = WorkoutLogStore()
    let session = store.startWorkout(WorkoutDraft(
        name: "Push",
        items: ExerciseLibrary.all.prefix(2).map(PlanItem.init(exercise:))
    ))
    return NavigationStack {
        ActiveWorkoutView(session: session) {}
            .environmentObject(store)
            .environmentObject(RestTimer())
            .environmentObject(HoldTimer())
    }
}

/// Black text for the small white buttons in the rest timer bar.
struct TimerBarButtonLabel: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.appFont(.headline))
            .foregroundStyle(.black)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
    }
}
