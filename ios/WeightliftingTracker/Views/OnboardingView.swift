import SwiftUI

/// The newbie flow, shown once on first launch: name, how often and on which days they
/// train, their goal, and whether to add a cool-down (five stretches picked for them).
/// Big Instrument Serif questions on the orange background.
struct OnboardingView: View {
    let onFinish: () -> Void

    @AppStorage(UserProfile.firstNameKey) private var firstName = ""
    @AppStorage(UserProfile.daysPerWeekKey) private var daysPerWeek = 3
    @AppStorage(UserProfile.trainingDaysKey) private var trainingDaysText = ""
    @AppStorage(UserProfile.goalKey) private var goalRaw = ""
    @AppStorage(UserProfile.cuttingKey) private var cutting = false
    @AppStorage(UserProfile.cooldownEnabledKey) private var cooldownEnabled = false
    @AppStorage(UserProfile.cooldownKey) private var cooldownIDs = ""

    private enum Step: Int, CaseIterable {
        case hello, name, frequency, days, goal, cardio, cooldown, done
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
    @FocusState private var nameFocused: Bool

    private var name: String { firstName.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            topBar
                .frame(height: 44)
                .padding(.top, 8)

            ScrollView {
                content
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

            Button(action: next) {
                BigButtonLabel(title: buttonTitle, color: .black)
            }
            .buttonStyle(SolidWhiteButtonStyle())
            .disabled(!canContinue)
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 24)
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
                    .foregroundStyle(.black)
                    .tint(.black)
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

    private func next() {
        guard canContinue else { return }
        nameFocused = false
        guard let following = Step(rawValue: step.rawValue + 1) else {
            finish()
            return
        }
        movingBack = false
        withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) { step = following }
    }

    private func back() {
        guard let previous = Step(rawValue: step.rawValue - 1) else { return }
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
        onFinish()
    }
}

#Preview {
    OnboardingView {}
}
