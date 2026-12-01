import SwiftUI

/// The newbie flow, shown once on first launch: name, how often and on which days they
/// train, their goal, their favourite lifts (and what they last did on them), cardio, and
/// whether to add a cool-down (five stretches picked for them).
/// Big Instrument Serif questions on the orange background.
struct OnboardingView: View {
    let onFinish: () -> Void

    @EnvironmentObject private var store: WorkoutLogStore

    @AppStorage(UserProfile.firstNameKey) private var firstName = ""
    @AppStorage(UserProfile.daysPerWeekKey) private var daysPerWeek = 3
    @AppStorage(UserProfile.trainingDaysKey) private var trainingDaysText = ""
    @AppStorage(UserProfile.goalKey) private var goalRaw = ""
    @AppStorage(UserProfile.cuttingKey) private var cutting = false
    @AppStorage(UserProfile.cooldownEnabledKey) private var cooldownEnabled = false
    @AppStorage(UserProfile.cooldownKey) private var cooldownIDs = ""

    private enum Step: Int, CaseIterable {
        case hello, name, frequency, days, goal, bodyweight, favourites, lastTimes, cardio, cooldown, done
    }

    @State private var step = Step.hello
    @State private var movingBack = false
    @State private var days: Set<Int> = UserProfile.defaultDays(perWeek: 3)
    @State private var goal: TrainingGoal?
    @State private var wantsCooldown: Bool?
    @State private var wantsCardio: Bool?
    @AppStorage(UserProfile.cardioEnabledKey) private var cardioEnabled = false
    @AppStorage(UserProfile.cardioMachineKey) private var cardioMachineID = CardioLibrary.all[0].id
    @AppStorage(UserProfile.cardioMinutesKey) private var cardioMinutes = CardioLibrary.defaultMinutes
    @AppStorage(UserProfile.cardioPlacementKey) private var cardioPlacement = CardioPlacement.after.rawValue
    @State private var cooldown: [LibraryExercise] = StretchLibrary.randomCooldown()
    /// Preference lifts picked so far (starting from any saved ones), in the order picked.
    @State private var picks: [LiftDraft] = ExercisePreferences.lifts.compactMap { LiftDraft($0) }
    /// Bodyweight, typed in the chosen unit (empty: not given).
    @State private var bodyweightText = SetFormat.editable(Strength.bodyweightKg)
    /// The muscle group whose exercises are listed on the favourites step.
    @State private var pickGroup = MuscleGroup.allCases[0]
    /// On "What did you last do?": the group being filled in. Groups before it fold up to titles.
    @State private var lastTimesGroup: MuscleGroup?
    @FocusState private var nameFocused: Bool

    private var name: String { firstName.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            topBar
                .frame(height: 44)
                .padding(.top, 8)
                .padding(.horizontal, 24)

            ScrollViewReader { proxy in
                ScrollView {
                    content
                        .padding(.horizontal, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 28)
                        .padding(.bottom, 24)
                        .id(step)
                        .transition(.asymmetric(
                            insertion: .move(edge: movingBack ? .leading : .trailing).combined(with: .opacity),
                            removal: .move(edge: movingBack ? .trailing : .leading).combined(with: .opacity)))
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: lastTimesGroup) { _, group in
                    // Groups above fold up, so bring the one being filled in to the top.
                    guard let group, group != MuscleGroup.allCases.first(where: { g in
                        picks.contains { $0.exercise.muscleGroup == g } }) else { return }
                    Task {
                        try? await Task.sleep(for: .milliseconds(80))
                        withAnimation(.snappy) { proxy.scrollTo(Self.groupAnchor(group), anchor: .top) }
                    }
                }
            }

            Button(action: next) {
                BigButtonLabel(title: buttonTitle, color: .black)
            }
            .buttonStyle(SolidWhiteButtonStyle())
            .disabled(!canContinue)
            .padding(.bottom, 12)
            .padding(.horizontal, 24)
        }
        .background(Theme.background.ignoresSafeArea())
        .sensoryFeedback(.selection, trigger: step)
    }

    // MARK: - Parts

    private var topBar: some View {
        HStack(spacing: 14) {
            if step != .hello {
                Button(action: back) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(.white.opacity(0.35)))
                }
                .accessibilityLabel("Back")

                // One dash per question; filled up to the current one.
                HStack(spacing: 6) {
                    ForEach(Step.name.rawValue...Step.cooldown.rawValue, id: \.self) { index in
                        Capsule()
                            .fill(index <= step.rawValue ? Color.black : Color.white.opacity(0.4))
                            .frame(height: 5)
                    }
                }
                .animation(.snappy, value: step)
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .hello: hello
        case .name: nameStep
        case .frequency: frequencyStep
        case .days: daysStep
        case .goal: goalStep
        case .bodyweight: bodyweightStep
        case .favourites: favouritesStep
        case .lastTimes: lastTimesStep
        case .cardio: cardioStep
        case .cooldown: cooldownStep
        case .done: doneStep
        }
    }

    private var hello: some View {
        VStack(alignment: .leading, spacing: 28) {
            Image("LaunchLogo")
                .resizable()
                .scaledToFit()
                .frame(height: 170)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
                .padding(.top, 24)
            question("Hello. I'm Milo.",
                     detail: "Let's get you set up. It only takes a minute.")
        }
    }

    private var nameStep: some View {
        VStack(alignment: .leading, spacing: 32) {
            question("What's your first name?")
            VStack(spacing: 6) {
                TextField("", text: $firstName,
                          prompt: Text("First name").foregroundStyle(.black.opacity(0.3)))
                    .font(.custom(AppFont.small, size: 42, relativeTo: .largeTitle))
                    // The text field clips the italic J's curl, so the name is drawn over it instead.
                    .foregroundStyle(.clear)
                    .tint(.black)
                    .overlay(alignment: .leading) {
                        Text(firstName)
                            .font(.custom(AppFont.small, size: 42, relativeTo: .largeTitle))
                            .foregroundStyle(.black)
                            .fixedSize()
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    .textContentType(.givenName)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                    .focused($nameFocused)
                    .onSubmit { if canContinue { next() } }
                Rectangle()
                    .fill(.black)
                    .frame(height: 2)
            }
        }
        .onAppear { nameFocused = true }
    }

    private var frequencyStep: some View {
        VStack(alignment: .leading, spacing: 32) {
            question("How many days a week do you want to train, \(name)?")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
                ForEach(1...7, id: \.self) { count in
                    let isOn = count == daysPerWeek
                    Button {
                        withAnimation(.snappy) {
                            daysPerWeek = count
                            days = UserProfile.defaultDays(perWeek: count)
                        }
                    } label: {
                        Text("\(count)")
                            .font(.custom(AppFont.main, size: 26, relativeTo: .title))
                            .foregroundStyle(isOn ? .white : .black)
                            .frame(width: 66, height: 66)
                            .background(Circle().fill(isOn ? Color.black : Color.white.opacity(0.45)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            Text(daysPerWeek == 1 ? "Once a week" : "\(daysPerWeek) days a week")
                .font(.custom(AppFont.small, size: 24, relativeTo: .title3))
                .foregroundStyle(.black.opacity(0.7))
                .contentTransition(.numericText(value: Double(daysPerWeek)))
        }
    }

    private var daysStep: some View {
        VStack(alignment: .leading, spacing: 24) {
            question("Which days suit you?",
                     detail: days.count == daysPerWeek
                        ? "Perfect, that's \(daysPerWeek)."
                        : "Pick \(daysPerWeek) \(daysPerWeek == 1 ? "day" : "days") (\(days.count) picked).")
            VStack(spacing: 10) {
                ForEach(UserProfile.weekdayOrder, id: \.self) { weekday in
                    let isOn = days.contains(weekday)
                    Button {
                        withAnimation(.snappy) {
                            if isOn { days.remove(weekday) } else { days.insert(weekday) }
                        }
                    } label: {
                        HStack {
                            Text(Calendar.current.weekdaySymbols[weekday - 1])
                                .font(.custom(AppFont.main, size: 19, relativeTo: .headline))
                            Spacer()
                            Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 22))
                        }
                        .foregroundStyle(isOn ? .white : .black)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 14)
                        .background(Capsule().fill(isOn ? Color.black : Color.white.opacity(0.45)))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
    }

    private var goalStep: some View {
        VStack(alignment: .leading, spacing: 24) {
            question("What are you training for?",
                     detail: "This sets your reps and rest. You can change it any time in Settings.")
            VStack(spacing: 12) {
                ForEach(TrainingGoal.allCases) { option in
                    choiceCard(title: option.title, detail: option.detail, isOn: goal == option) {
                        withAnimation(.snappy) { goal = option }
                    }
                }
            }
            Toggle(isOn: $cutting) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("I'm cutting")
                        .font(.custom(AppFont.main, size: 19, relativeTo: .headline))
                        .foregroundStyle(.black)
                    Text("Losing fat? Weights stay heavy to keep your muscle, with slightly shorter rests.")
                        .font(.custom(AppFont.small, size: 18, relativeTo: .body))
                        .foregroundStyle(.black.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(.black)
            .padding(18)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.white.opacity(0.45)))
        }
    }

    private var bodyweightStep: some View {
        VStack(alignment: .leading, spacing: 24) {
            question("What do you weigh, roughly?",
                     detail: "For relative strength: how strong you are for your size. It stays on your phone, and you can skip it.")
            SetupTile(label: "Your weight") {
                WeightStepper(text: $bodyweightText)
            }
        }
    }

    private var favouritesStep: some View {
        VStack(alignment: .leading, spacing: 24) {
            question("Which lifts do you love?",
                     detail: "Pick your favourites for each muscle group. Milo puts one in most workouts he makes you, and they come up more often.")

            if !picks.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Your preference lifts")
                        .font(.custom(AppFont.small, size: 24, relativeTo: .title3))
                        .foregroundStyle(.black)
                    FlowLayout(spacing: 8) {
                        ForEach(picks) { pick in
                            Button {
                                withAnimation(.snappy) { togglePick(pick.exercise) }
                            } label: {
                                HStack(spacing: 6) {
                                    Text(pick.exercise.name)
                                        .font(.custom(AppFont.main, size: 15, relativeTo: .subheadline))
                                    Image(systemName: "xmark")
                                        .font(.system(size: 10, weight: .heavy))
                                }
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(Capsule().fill(.black))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(pick.exercise.name)")
                        }
                    }
                }
                .transition(.opacity)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(MuscleGroup.allCases) { group in
                        let isOn = group == pickGroup
                        let count = picks.filter { $0.exercise.muscleGroup == group }.count
                        Button {
                            withAnimation(.snappy) { pickGroup = group }
                        } label: {
                            Text(count > 0 ? "\(group.title) · \(count)" : group.title)
                                .font(.custom(AppFont.main, size: 16, relativeTo: .subheadline))
                                .foregroundStyle(isOn ? .white : .black)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .background(Capsule().fill(isOn ? Color.black : Color.white.opacity(0.45)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
            }
            .scrollClipDisabled()

            VStack(spacing: 8) {
                ForEach(ExerciseLibrary.ranked(ExerciseLibrary.exercises(in: pickGroup), store: store)) { exercise in
                    let isOn = picks.contains { $0.id == exercise.id }
                    Button {
                        withAnimation(.snappy) { togglePick(exercise) }
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(exercise.name)
                                    .font(.custom(AppFont.main, size: 17, relativeTo: .headline))
                                Text(exercise.equipmentSummary)
                                    .font(.custom(AppFont.small, size: 17, relativeTo: .subheadline))
                                    .opacity(0.75)
                            }
                            Spacer()
                            Image(systemName: isOn ? "checkmark.circle.fill" : "plus.circle")
                                .font(.system(size: 22))
                        }
                        .foregroundStyle(isOn ? .white : .black)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(isOn ? Color.black : Color.white.opacity(0.45)))
                        .contentShape(RoundedRectangle(cornerRadius: 22))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .id(pickGroup)
        }
    }

    private var lastTimesStep: some View {
        VStack(alignment: .leading, spacing: 24) {
            question("What did you last do?",
                     detail: "Roughly is fine, like 3 sets of 10 at 18kg. Milo starts your weights from here. Can't remember one? Leave its switch off.")
            let groups = MuscleGroup.allCases.filter { group in picks.contains { $0.exercise.muscleGroup == group } }
            let current = lastTimesGroup.flatMap { groups.firstIndex(of: $0) } ?? 0
            ForEach(Array(groups.enumerated()), id: \.element) { index, group in
                VStack(alignment: .leading, spacing: 12) {
                    Text(group.title)
                        .font(.custom(AppFont.small, size: 30, relativeTo: .title2))
                        .foregroundStyle(.black)
                        .id(Self.groupAnchor(group))
                    ForEach($picks) { $pick in
                        if pick.exercise.muscleGroup == group {
                            if index < current {
                                // A group already done: just the title and what was entered. Tap to reopen.
                                LastTimeSummary(pick: pick) {
                                    withAnimation(.snappy) { lastTimesGroup = group }
                                }
                                .transition(.opacity)
                            } else {
                                LastTimeCard(pick: $pick) {
                                    guard lastTimesGroup != group else { return }
                                    withAnimation(.snappy) { lastTimesGroup = group }
                                }
                                .transition(.opacity)
                            }
                        }
                    }
                }
            }
        }
    }

    private static func groupAnchor(_ group: MuscleGroup) -> String { "lastTimes-\(group.id)" }

    private var cardioStep: some View {
        VStack(alignment: .leading, spacing: 24) {
            question("Want some cardio in your workouts?",
                     detail: "A timed session on the machine of your choice, before or after your lifting.")
            VStack(spacing: 12) {
                choiceCard(title: "Yes please", detail: "Add cardio to every workout.", isOn: wantsCardio == true) {
                    withAnimation(.snappy) { wantsCardio = true }
                }
                choiceCard(title: "No thanks", detail: "Just lifting.", isOn: wantsCardio == false) {
                    withAnimation(.snappy) { wantsCardio = false }
                }
            }
            if wantsCardio == true {
                cardioOptions
                    .transition(.opacity)
            }
        }
    }

    private var cardioOptions: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Which machine?")
                .font(.custom(AppFont.small, size: 28, relativeTo: .title2))
                .foregroundStyle(.black)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(CardioLibrary.all) { machine in
                    let isOn = machine.id == cardioMachineID
                    Button {
                        withAnimation(.snappy) { cardioMachineID = machine.id }
                    } label: {
                        Text(machine.name)
                            .font(.custom(AppFont.main, size: 15, relativeTo: .subheadline))
                            .foregroundStyle(isOn ? .white : .black)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .padding(.horizontal, 10)
                            .background(Capsule().fill(isOn ? Color.black : Color.white.opacity(0.45)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }

            Text("For how long?")
                .font(.custom(AppFont.small, size: 28, relativeTo: .title2))
                .foregroundStyle(.black)
            SetupTile(label: "Minutes") {
                NumberStepper(value: $cardioMinutes, range: CardioLibrary.minuteRange, step: 5)
            }

            Text("When?")
                .font(.custom(AppFont.small, size: 28, relativeTo: .title2))
                .foregroundStyle(.black)
            HStack(spacing: 10) {
                ForEach(CardioPlacement.allCases) { place in
                    choiceCard(title: place.title, detail: place.detail, isOn: cardioPlacement == place.rawValue) {
                        withAnimation(.snappy) { cardioPlacement = place.rawValue }
                    }
                }
            }
        }
    }

    private var cooldownStep: some View {
        VStack(alignment: .leading, spacing: 24) {
            question("Want a cool-down at the end of each workout?",
                     detail: "Five static stretches, about four minutes. It helps you recover and stay mobile.")
            VStack(spacing: 12) {
                choiceCard(title: "Yes please", detail: "Add five stretches to the end of every workout.",
                           isOn: wantsCooldown == true) {
                    withAnimation(.snappy) { wantsCooldown = true }
                }
                choiceCard(title: "No thanks", detail: "You can always stretch on your own.",
                           isOn: wantsCooldown == false) {
                    withAnimation(.snappy) { wantsCooldown = false }
                }
            }
        }
    }

    private var doneStep: some View {
        VStack(alignment: .leading, spacing: 24) {
            question("You're all set, \(name).",
                     detail: wantsCooldown == true
                        ? "Here's your cool-down. It goes at the end of every workout."
                        : "Time to lift.")
            if wantsCooldown == true {
                VStack(spacing: 10) {
                    ForEach(cooldown) { stretch in
                        HStack(spacing: 14) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(stretch.name)
                                    .font(.custom(AppFont.main, size: 18, relativeTo: .headline))
                                    .foregroundStyle(Theme.mainText)
                                Text(StretchLibrary.groups(of: stretch)
                                        .sorted { $0.rawValue < $1.rawValue }
                                        .map(\.title).joined(separator: " · "))
                                    .font(.custom(AppFont.small, size: 17, relativeTo: .subheadline))
                                    .foregroundStyle(.black)
                            }
                            Spacer()
                            Text(StretchLibrary.isPerSide(stretch)
                                 ? "\(stretch.durationSeconds ?? StretchLibrary.holdSeconds)s a side"
                                 : "\(stretch.durationSeconds ?? StretchLibrary.holdSeconds)s")
                                .font(.custom(AppFont.small, size: 18, relativeTo: .subheadline))
                                .foregroundStyle(.black)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.panel))
                        .transition(.opacity.combined(with: .scale(scale: 0.95)))
                    }
                }
                Button {
                    withAnimation(.snappy) { cooldown = StretchLibrary.randomCooldown() }
                } label: {
                    Label("Shuffle stretches", systemImage: "shuffle")
                        .font(.appFont(.headline))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .overlay(Capsule().stroke(.black, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.impact(weight: .light), trigger: cooldown.map(\.id))
            }
        }
    }

    // MARK: - Pieces

    /// A big serif question with an optional smaller line under it.
    private func question(_ text: String, detail: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(text)
                .font(.custom(AppFont.main, size: 36, relativeTo: .largeTitle))
                .foregroundStyle(Theme.mainText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let detail {
                Text(detail)
                    .font(.custom(AppFont.small, size: 24, relativeTo: .title3))
                    .foregroundStyle(.black.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
            }
        }
    }

    /// A tappable card: white, or black when chosen.
    private func choiceCard(title: String, detail: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.custom(AppFont.main, size: 22, relativeTo: .title3))
                Text(detail)
                    .font(.custom(AppFont.small, size: 19, relativeTo: .body))
                    .opacity(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(isOn ? .white : .black)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(isOn ? Color.black : Color.white))
            .contentShape(RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(PopupButtonStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    // MARK: - Flow

    private var buttonTitle: String {
        switch step {
        case .hello: return "Let's go"
        case .bodyweight where bodyweightText.isEmpty: return "Skip for now"
        case .favourites where picks.isEmpty: return "Skip for now"
        case .done: return "Start training"
        default: return "Next"
        }
    }

    private var canContinue: Bool {
        switch step {
        case .name: return !name.isEmpty
        case .days: return days.count == daysPerWeek
        case .goal: return goal != nil
        case .cardio: return wantsCardio != nil
        case .cooldown: return wantsCooldown != nil
        default: return true
        }
    }

    /// "What did you last do?" only comes up once some lifts are picked.
    private func isSkipped(_ candidate: Step) -> Bool {
        candidate == .lastTimes && picks.isEmpty
    }

    private func togglePick(_ exercise: LibraryExercise) {
        if let index = picks.firstIndex(where: { $0.id == exercise.id }) {
            picks.remove(at: index)
        } else {
            picks.append(LiftDraft(exercise))
        }
    }

    private func next() {
        guard canContinue else { return }
        nameFocused = false
        var candidate = Step(rawValue: step.rawValue + 1)
        while let skipped = candidate, isSkipped(skipped) { candidate = Step(rawValue: skipped.rawValue + 1) }
        guard let following = candidate else {
            finish()
            return
        }
        movingBack = false
        withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) { step = following }
    }

    private func back() {
        var candidate = Step(rawValue: step.rawValue - 1)
        while let skipped = candidate, isSkipped(skipped) { candidate = Step(rawValue: skipped.rawValue - 1) }
        guard let previous = candidate else { return }
        nameFocused = false
        movingBack = true
        withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) { step = previous }
    }

    private func finish() {
        firstName = name
        trainingDaysText = UserProfile.encodeDays(days)
        goalRaw = goal?.rawValue ?? ""
        cooldownEnabled = wantsCooldown == true
        cardioEnabled = wantsCardio == true
        cooldownIDs = cooldown.map(\.id).joined(separator: ",")
        UserDefaults.standard.set(SetFormat.parseKg(bodyweightText) ?? 0, forKey: Strength.bodyweightKey)
        for pick in picks { ExercisePreferences.setNever(false, pick.exercise) }
        ExercisePreferences.saveLifts(picks.map(\.lift))
        onFinish()
    }
}

/// A preference lift being picked in the welcome flow, with what the user remembers of last time.
private struct LiftDraft: Identifiable {
    let exercise: LibraryExercise
    var remembers = false
    var sets = 3
    var reps: Int
    var weightText = ""

    var id: String { exercise.id }

    init(_ exercise: LibraryExercise) {
        self.exercise = exercise
        reps = exercise.durationSeconds ?? 10
    }

    /// From a saved preference lift (e.g. when the welcome screens are shown again).
    init?(_ lift: PreferenceLift) {
        guard let exercise = lift.exercise else { return nil }
        self.init(exercise)
        if let sets = lift.sets, let reps = lift.reps {
            remembers = true
            self.sets = sets
            self.reps = reps
            weightText = SetFormat.editable(lift.weightKg)
        }
    }

    var lift: PreferenceLift {
        remembers ? PreferenceLift(exerciseID: exercise.id, sets: sets, reps: reps, weightKg: SetFormat.parseKg(weightText))
            : PreferenceLift(exerciseID: exercise.id)
    }
}

/// One preference lift on "What did you last do?": a switch, then sets, reps and weight.
private struct LastTimeCard: View {
    @Binding var pick: LiftDraft
    /// Called when anything on the card changes (the switch, sets, reps or weight).
    var onEdit: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle(isOn: $pick.remembers.animation(.snappy)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(pick.exercise.name)
                        .font(.custom(AppFont.main, size: 19, relativeTo: .headline))
                        .foregroundStyle(Theme.mainText)
                    Text(pick.remembers ? "Last time I did:" : "I remember what I did")
                        .font(.custom(AppFont.small, size: 18, relativeTo: .body))
                        .foregroundStyle(.black)
                }
            }
            .tint(.black)

            if pick.remembers {
                HStack(spacing: 10) {
                    SetupTile(label: "Sets") {
                        NumberStepper(value: $pick.sets, range: 1...10, step: 1)
                    }
                    SetupTile(label: pick.exercise.isTimed ? "Seconds" : "Reps") {
                        NumberStepper(value: $pick.reps, range: pick.exercise.isTimed ? 5...600 : 1...50,
                                      step: pick.exercise.isTimed ? 5 : 1)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                SetupTile(label: "Weight") {
                    WeightStepper(text: $pick.weightText)
                }
                .transition(.opacity)
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.panel))
        .onChange(of: "\(pick.remembers) \(pick.sets) \(pick.reps) \(pick.weightText)") { onEdit() }
    }
}

/// A folded-up card on "What did you last do?": the exercise and what was entered. Tap to reopen its group.
private struct LastTimeSummary: View {
    let pick: LiftDraft
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                Text(pick.exercise.name)
                    .font(.custom(AppFont.main, size: 17, relativeTo: .headline))
                    .foregroundStyle(Theme.mainText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                Text(pick.lift.rememberedText ?? "Not sure")
                    .font(.custom(AppFont.small, size: 18, relativeTo: .body))
                    .foregroundStyle(.black)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.black.opacity(0.6))
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.panel))
            .contentShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows this muscle group's lifts again")
    }
}

#Preview {
    OnboardingView {}
        .environmentObject(WorkoutLogStore())
}
