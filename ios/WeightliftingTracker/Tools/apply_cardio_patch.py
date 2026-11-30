import os, sys
os.chdir(sys.argv[1])

def patch(path, old, new, count=1):
    s = open(path).read()
    assert s.count(old) == count, (path, old[:100], s.count(old))
    open(path, "w").write(s.replace(old, new))

# ---------- Profile ----------
U = "Models/UserProfile.swift"
patch(U, '''    static let cooldownKey = "cooldownStretchIDs"
''', '''    static let cooldownKey = "cooldownStretchIDs"
    static let cardioEnabledKey = "cardioEnabled"
    /// The chosen machine's ID (see CardioLibrary).
    static let cardioMachineKey = "cardioMachine"
    static let cardioMinutesKey = "cardioMinutes"
    /// "before" or "after" the lifting.
    static let cardioPlacementKey = "cardioPlacement"
''')
patch(U, '''    /// The cool-down stretches to add to the end of each workout (empty if turned off).''', '''    /// The cardio block to add to each workout, and where (nil if turned off).
    static func cardioItem(defaults: UserDefaults = .standard) -> (item: PlanItem, placement: CardioPlacement)? {
        guard defaults.bool(forKey: cardioEnabledKey) else { return nil }
        let machine = CardioLibrary.machine(id: defaults.string(forKey: cardioMachineKey) ?? "") ?? CardioLibrary.all[0]
        let minutes = defaults.object(forKey: cardioMinutesKey) as? Int ?? CardioLibrary.defaultMinutes
        let placement = CardioPlacement(rawValue: defaults.string(forKey: cardioPlacementKey) ?? "") ?? .after
        return (CardioLibrary.planItem(for: machine, minutes: minutes), placement)
    }

    /// The cool-down stretches to add to the end of each workout (empty if turned off).''')

# ---------- Library lookups and labels ----------
L = "Models/ExerciseLibrary.swift"
patch(L, '''byID[id] ?? StretchLibrary.stretch(id: id) }''', '''byID[id] ?? StretchLibrary.stretch(id: id) ?? CardioLibrary.machine(id: id) }''')
patch(L, '''byName[name] ?? StretchLibrary.stretch(named: name) }''', '''byName[name] ?? StretchLibrary.stretch(named: name) ?? CardioLibrary.machine(named: name) }''')
patch(L, '''    var equipmentSummary: String {
        equipment.isEmpty ? "Bodyweight" : equipment.map(\\.title).joined(separator: " · ")
    }''', '''    var equipmentSummary: String {
        if id.hasPrefix("cardio-") { return "Cardio" }
        return equipment.isEmpty ? "Bodyweight" : equipment.map(\\.title).joined(separator: " · ")
    }''')

# Cardio, like stretching, doesn't count as training a muscle group or get rep/weight suggestions.
patch("Models/Progression.swift", '''        guard !StretchLibrary.isStretch(name), let exercise''',
      '''        guard !StretchLibrary.isStretch(name), !CardioLibrary.isCardio(name), let exercise''')
patch("Models/Progression.swift", '''        for log in store.logs where log.date > since && !StretchLibrary.isStretch(log.exerciseName) {''',
      '''        for log in store.logs where log.date > since && !StretchLibrary.isStretch(log.exerciseName)
            && !CardioLibrary.isCardio(log.exerciseName) {''')
patch("Models/Progression.swift", '''                  !StretchLibrary.isStretch(name) else { continue }''',
      '''                  !StretchLibrary.isStretch(name), !CardioLibrary.isCardio(name) else { continue }''')
patch("Models/WorkoutGenerator.swift", '''        for log in store.logs where log.date > since && !StretchLibrary.isStretch(log.exerciseName) {''',
      '''        for log in store.logs where log.date > since && !StretchLibrary.isStretch(log.exerciseName)
            && !CardioLibrary.isCardio(log.exerciseName) {''')
patch("Models/HomeSummary.swift", '''        for log in sets where !StretchLibrary.isStretch(log.exerciseName) {''',
      '''        for log in sets where !StretchLibrary.isStretch(log.exerciseName) && !CardioLibrary.isCardio(log.exerciseName) {''')

# ---------- Times: "45 sec", "20 min" ----------
F = "Models/WorkoutPlan.swift"
patch(F, '''    static func summary(reps: Int, weightKg: Double?, timed: Bool = false) -> String {
        let amount = timed ? "\\(reps) sec" : "\\(reps) reps"''', '''    /// "45 sec", "20 min", "2 min 30 sec".
    static func seconds(_ seconds: Int) -> String {
        guard seconds >= 120 else { return "\\(seconds) sec" }
        return seconds % 60 == 0 ? "\\(seconds / 60) min" : "\\(seconds / 60) min \\(seconds % 60) sec"
    }

    /// "45s", "20m", "2m30s".
    static func shortSeconds(_ seconds: Int) -> String {
        guard seconds >= 120 else { return "\\(seconds)s" }
        return seconds % 60 == 0 ? "\\(seconds / 60)m" : "\\(seconds / 60)m\\(seconds % 60)s"
    }

    static func summary(reps: Int, weightKg: Double?, timed: Bool = false) -> String {
        let amount = timed ? seconds(reps) : "\\(reps) reps"''')
patch(F, '''        let amount = timed ? "\\(reps)s" : "\\(reps)"''', '''        let amount = timed ? shortSeconds(reps) : "\\(reps)"''')
patch(F, '''            return "\\(count) × \\(first.reps)\\(timed ? "s" : "")\\(weight)"''',
      '''            return "\\(count) × \\(timed ? SetFormat.shortSeconds(first.reps) : "\\(first.reps)")\\(weight)"''')

patch("Views/ExerciseProgressView.swift", '''    private var isTimed: Bool { ExerciseLibrary.exercise(named: exerciseName)?.isTimed ?? false }
''', '''    private var isTimed: Bool { ExerciseLibrary.exercise(named: exerciseName)?.isTimed ?? false }
    private var timedRecordTitle: String { CardioLibrary.isCardio(exerciseName) ? "Longest session" : "Longest hold" }
''')
patch("Views/ExerciseProgressView.swift", '''isTimed ? "Longest hold" : "Most reps in a set"''', '''isTimed ? timedRecordTitle : "Most reps in a set"''')
patch("Views/ExerciseProgressView.swift", '''$0 == .reps && isTimed ? "Longest hold" : $0.rawValue''', '''$0 == .reps && isTimed ? timedRecordTitle : $0.rawValue''')

# ---------- Starting a workout: add the cardio block ----------
patch("Views/WorkoutSetupView.swift", '''        let cooldown = UserProfile.cooldownItems().filter { !names.contains($0.exerciseName) }
        onStart(store.startWorkout(WorkoutDraft(name: name, items: plan + cooldown)))''', '''        let cooldown = UserProfile.cooldownItems().filter { !names.contains($0.exerciseName) }
        var items = plan
        if let cardio = UserProfile.cardioItem(), !plan.contains(where: { CardioLibrary.isCardio($0.exerciseName) }) {
            items = cardio.placement == .before ? [cardio.item] + items : items + [cardio.item]
        }
        onStart(store.startWorkout(WorkoutDraft(name: name, items: items + cooldown)))''')

# ---------- Workout screen ----------
A = "Views/ActiveWorkoutView.swift"
patch(A, '''                        if item.id == session.plan.first(where: { StretchLibrary.isStretch($0.exerciseName) })?.id {''', '''                        if item.id == session.plan.first(where: { CardioLibrary.isCardio($0.exerciseName) })?.id {
                            Label("Cardio", systemImage: "heart")
                                .appFont(.title3)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, 12)
                        }
                        if item.id == session.plan.first(where: { StretchLibrary.isStretch($0.exerciseName) })?.id {''')
patch(A, '''                                                    restsAfter: { roundComplete(item: item, setNumber: $0) },''',
      '''                                                    restsAfter: { CardioLibrary.isCardio(item.exerciseName) ? false
                                                                  : roundComplete(item: item, setNumber: $0) },''')
patch(A, '''        let needsFeel = !StretchLibrary.isStretch(item.exerciseName) && !logs.contains { $0.feel != nil }''',
      '''        let needsFeel = !StretchLibrary.isStretch(item.exerciseName) && !CardioLibrary.isCardio(item.exerciseName)
            && !logs.contains { $0.feel != nil }''')

# NOW card: minutes instead of sets/reps/weight; Start counts up.
C = "Views/CurrentExerciseCard.swift"
patch(C, '''    private var holdingThisSet: Bool {''', '''    private var isCardio: Bool { CardioLibrary.isCardio(item.exerciseName) }
    /// Cardio is set in minutes (stored as seconds, like holds).
    private var minutes: Binding<Int> {
        Binding(get: { max(1, reps / 60) }, set: { reps = $0 * 60 })
    }

    private var holdingThisSet: Bool {''')
patch(C, '''            setChips

            HStack(spacing: 10) {''', '''            if isCardio {
                SetupTile(label: "Minutes") {
                    NumberStepper(value: minutes, range: CardioLibrary.minuteRange, step: 5)
                }
                .disabled(holdingThisSet)
            } else {
            setChips

            HStack(spacing: 10) {''')
patch(C, '''            .fixedSize(horizontal: false, vertical: true)
            .disabled(holdingThisSet)
''', '''            .fixedSize(horizontal: false, vertical: true)
            .disabled(holdingThisSet)
            }
''')
patch(C, '''BigButtonLabel(title: item.isTimed ? "Start \\(reps)s" : "Log set \\(setNumber)", color: .black)''',
      '''BigButtonLabel(title: item.isTimed ? (isCardio ? "Start \\(SetFormat.seconds(reps))" : "Start \\(reps)s")
                               : "Log set \\(setNumber)", color: .black)''')
patch(C, '''            Label("Holding…", systemImage: "timer")''', '''            Label(isCardio ? "In progress…" : "Holding…", systemImage: "timer")''')

# Timer bar: cardio counts up towards the target.
T = "Views/HoldTimerBar.swift"
patch(T, '''                Text("\\(hold.exerciseName) · Set \\(hold.setNumber)")
                    .appFont(.subheadline)
                Text(timerInterval: Date()...max(hold.endDate, Date()), countsDown: true)''', '''                let cardio = CardioLibrary.isCardio(hold.exerciseName)
                Text(cardio ? "\\(hold.exerciseName) · target \\(SetFormat.seconds(hold.seconds))"
                     : "\\(hold.exerciseName) · Set \\(hold.setNumber)")
                    .appFont(.subheadline)
                // Holds count down; cardio counts up towards the target (the bell rings when you reach it).
                Text(timerInterval: cardio ? hold.startDate...hold.endDate : Date()...max(hold.endDate, Date()),
                     countsDown: !cardio)''')
patch(T, '''                    .foregroundStyle(Theme.mainText)
                HStack(spacing: 12) {''', '''                    .foregroundStyle(Theme.mainText)
                if cardio {
                    ProgressView(timerInterval: hold.startDate...hold.endDate, countsDown: false) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                    .tint(.white)
                }
                HStack(spacing: 12) {''')
patch(T, '''                        Text("Stop & log")''', '''                        Text(cardio ? "Finish & log" : "Stop & log")''')

# ---------- Welcome flow: a cardio step before the cool-down ----------
O = "Views/OnboardingView.swift"
patch(O, '''        case hello, name, frequency, days, goal, cooldown, done''', '''        case hello, name, frequency, days, goal, cardio, cooldown, done''')
patch(O, '''    @State private var wantsCooldown: Bool?
''', '''    @State private var wantsCooldown: Bool?
    @State private var wantsCardio: Bool?
    @AppStorage(UserProfile.cardioEnabledKey) private var cardioEnabled = false
    @AppStorage(UserProfile.cardioMachineKey) private var cardioMachineID = CardioLibrary.all[0].id
    @AppStorage(UserProfile.cardioMinutesKey) private var cardioMinutes = CardioLibrary.defaultMinutes
    @AppStorage(UserProfile.cardioPlacementKey) private var cardioPlacement = CardioPlacement.after.rawValue
''')
patch(O, '''        case .cooldown: cooldownStep''', '''        case .cardio: cardioStep
        case .cooldown: cooldownStep''')
patch(O, '''        case .cooldown: return wantsCooldown != nil''', '''        case .cardio: return wantsCardio != nil
        case .cooldown: return wantsCooldown != nil''')
patch(O, '''        cooldownEnabled = wantsCooldown == true''', '''        cooldownEnabled = wantsCooldown == true
        cardioEnabled = wantsCardio == true''')
patch(O, '''    private var cooldownStep: some View {''', '''    private var cardioStep: some View {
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

    private var cooldownStep: some View {''')

# ---------- Settings ----------
S = "Views/SettingsView.swift"
patch(S, '''    @AppStorage(UserProfile.cooldownKey) private var cooldownIDs = ""
''', '''    @AppStorage(UserProfile.cooldownKey) private var cooldownIDs = ""
    @AppStorage(UserProfile.cardioEnabledKey) private var cardioEnabled = false
    @AppStorage(UserProfile.cardioMachineKey) private var cardioMachineID = CardioLibrary.all[0].id
    @AppStorage(UserProfile.cardioMinutesKey) private var cardioMinutes = CardioLibrary.defaultMinutes
    @AppStorage(UserProfile.cardioPlacementKey) private var cardioPlacement = CardioPlacement.after.rawValue
''')
patch(S, '''                Section {
                    Picker("Rest between sets", selection: $restTimer.choice) {''', '''                Section {
                    Toggle("Cardio in workouts", isOn: $cardioEnabled.animation(.snappy))
                        .tint(.black)
                    if cardioEnabled {
                        Picker("Machine", selection: $cardioMachineID) {
                            ForEach(CardioLibrary.all) { machine in
                                Text(machine.name).tag(machine.id)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(.white)
                        Stepper(value: $cardioMinutes, in: CardioLibrary.minuteRange, step: 5) {
                            LabeledContent("Minutes", value: "\\(cardioMinutes)")
                        }
                        Picker("When", selection: $cardioPlacement) {
                            ForEach(CardioPlacement.allCases) { place in
                                Text(place.title).tag(place.rawValue)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                } header: {
                    Text("Cardio")
                } footer: {
                    Text(cardioEnabled
                         ? "Added to every workout you start. You can change the minutes on the day before pressing Start."
                         : "Turn on to add a cardio session to every workout.")
                        .appFont(.footnote)
                }

                Section {
                    Picker("Rest between sets", selection: $restTimer.choice) {''')
print("ok")
