import SwiftUI

/// Everything from the welcome flow, editable: name, training days, goal and cool-down,
/// plus the rest timer and a way to see the welcome flow again.
struct SettingsView: View {
    @EnvironmentObject private var restTimer: RestTimer

    @AppStorage(UserProfile.firstNameKey) private var firstName = ""
    @AppStorage(UserProfile.daysPerWeekKey) private var daysPerWeek = 3
    @AppStorage(UserProfile.trainingDaysKey) private var trainingDaysText = ""
    @AppStorage(UserProfile.goalKey) private var goalRaw = ""
    @AppStorage(UserProfile.cuttingKey) private var cutting = false
    @AppStorage(WeightUnit.storageKey) private var weightUnit = WeightUnit.kg.rawValue
    @AppStorage(UserProfile.cooldownEnabledKey) private var cooldownEnabled = false
    @AppStorage(UserProfile.cooldownKey) private var cooldownIDs = ""
    @AppStorage(UserProfile.cardioEnabledKey) private var cardioEnabled = false
    @AppStorage(UserProfile.cardioMachineKey) private var cardioMachineID = CardioLibrary.all[0].id
    @AppStorage(UserProfile.cardioMinutesKey) private var cardioMinutes = CardioLibrary.defaultMinutes
    @AppStorage(UserProfile.cardioPlacementKey) private var cardioPlacement = CardioPlacement.after.rawValue
    @AppStorage(UserProfile.completedKey) private var completedWelcome = true

    @State private var confirmingReplay = false
    @FocusState private var nameFocused: Bool
    @Environment(\.selectedTab) private var selectedTab
    /// Changed when leaving this tab, so its page starts at the top again next time.
    @State private var scrollReset = UUID()
    @AppStorage(Strength.bodyweightKey) private var bodyweightKg = 0.0

    private var selectedGoal: TrainingGoal? { goalRaw.isEmpty ? nil : TrainingGoal.from(goalRaw) }

    private var days: Set<Int> {
        Set(trainingDaysText.split(separator: ",").compactMap { Int($0) })
    }

    private var cooldown: [LibraryExercise] {
        cooldownIDs.split(separator: ",").compactMap { StretchLibrary.stretch(id: String($0)) }
    }

    var body: some View {
        List {
            Group {
                Section("You") {
                    HStack {
                        Text("First name")
                        Spacer()
                        TextField("", text: $firstName, prompt: Text("Your name").foregroundStyle(.white.opacity(0.5)))
                            .multilineTextAlignment(.trailing)
                            .textContentType(.givenName)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .focused($nameFocused)
                    }
                    // For relative strength on History.
                    LabeledContent("Bodyweight") {
                        WeightStepper(text: Binding(get: { SetFormat.editable(bodyweightKg > 0 ? bodyweightKg : nil) },
                                                    set: { Strength.setBodyweight(SetFormat.parseKg($0) ?? 0) }),
                                      compact: true)
                            .frame(maxWidth: 190)
                            .environment(\.keypadTitle, "Bodyweight")
                    }
                }

                Section {
                    HStack(spacing: 6) {
                        ForEach(UserProfile.weekdayOrder, id: \.self) { weekday in
                            let isOn = days.contains(weekday)
                            Button {
                                toggle(weekday)
                            } label: {
                                Text(Calendar.current.veryShortWeekdaySymbols[weekday - 1])
                                    .font(.custom(AppFont.main, size: 16, relativeTo: .body))
                                    .foregroundStyle(isOn ? .white : .black)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 40)
                                    .background(Circle().fill(isOn ? Color.black : Color.white.opacity(0.45)))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Calendar.current.weekdaySymbols[weekday - 1])
                            .accessibilityAddTraits(isOn ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Training days")
                } footer: {
                    Text(days.isEmpty ? "Pick the days you plan to train."
                         : days.count == 1 ? "Once a week." : "\(days.count) days a week.")
                        .appFont(.footnote)
                }

                Section {
                    ForEach(TrainingGoal.allCases) { goal in
                        Button {
                            withAnimation(.snappy) { goalRaw = goal.rawValue }
                        } label: {
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(goal.title)
                                    Text(goal.detail)
                                        .appFont(.subheadline)
                                }
                                Spacer()
                                Image(systemName: selectedGoal == goal ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(selectedGoal == goal ? Color.black : Color.white.opacity(0.6))
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selectedGoal == goal ? .isSelected : [])
                    }
                    Toggle(isOn: $cutting) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("I'm cutting")
                            Text("Weights stay heavy to keep muscle; rests are a bit shorter.")
                                .appFont(.subheadline)
                        }
                    }
                    .tint(.black)
                } header: {
                    Text("Goal")
                } footer: {
                    Text("Your goal sets each exercise's rep range. Once you hit the top of the range on every set, the weight goes up.")
                        .appFont(.footnote)
                }

                Section {
                    Picker("Weights in", selection: $weightUnit) {
                        ForEach(WeightUnit.allCases) { unit in
                            Text(unit.title).tag(unit.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Units")
                }

                Section {
                    Toggle("Cool-down after workouts", isOn: Binding(
                        get: { cooldownEnabled },
                        set: { on in
                            withAnimation(.snappy) {
                                cooldownEnabled = on
                                if on && cooldown.isEmpty { shuffleCooldown() }
                            }
                        }))
                        .tint(.black)
                    if cooldownEnabled {
                        ForEach(cooldown) { stretch in
                            NavigationLink {
                                ExerciseProgressView(exerciseName: stretch.name, chartFirst: true)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(stretch.name)
                                        Text(StretchLibrary.groups(of: stretch)
                                                .sorted { $0.rawValue < $1.rawValue }
                                                .map(\.title).joined(separator: " · "))
                                            .appFont(.caption)
                                    }
                                    Spacer()
                                    Text(StretchLibrary.isPerSide(stretch) ? "30s a side" : "30s")
                                        .appFont(.subheadline)
                                }
                            }
                        }
                        Button {
                            withAnimation(.snappy) { shuffleCooldown() }
                        } label: {
                            Label("Shuffle stretches", systemImage: "shuffle")
                        }
                        .tint(.white)
                    }
                } header: {
                    Text("Cool-down")
                } footer: {
                    Text(cooldownEnabled
                         ? "Five static stretches added to the end of every workout you start, covering every muscle group. Tap one for how to do it."
                         : "Turn on to add five stretches to the end of every workout.")
                        .appFont(.footnote)
                }

                Section {
                    Toggle("Cardio in workouts", isOn: $cardioEnabled.animation(.snappy))
                        .tint(.black)
                    if cardioEnabled {
                        LabeledContent("Machine") {
                            Menu {
                                Picker("Machine", selection: $cardioMachineID) {
                                    ForEach(CardioLibrary.all) { machine in
                                        Text(machine.name).tag(machine.id)
                                    }
                                }
                            } label: {
                                MenuValue(text: CardioLibrary.machine(id: cardioMachineID)?.name ?? "Choose")
                            }
                        }
                        Stepper(value: $cardioMinutes, in: CardioLibrary.minuteRange, step: 5) {
                            LabeledContent("Minutes", value: "\(cardioMinutes)")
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
                    NavigationLink {
                        ExercisePreferencesView()
                    } label: {
                        Label("Exercise preferences", systemImage: "star")
                    }
                } footer: {
                    Text("Your preference lifts, and the exercises Milo should never give you.")
                        .appFont(.footnote)
                }

                Section {
                    LabeledContent("Rest between sets") {
                        Menu {
                            Picker("Rest between sets", selection: $restTimer.choice) {
                                ForEach(RestTimer.choiceOptions, id: \.self) { seconds in
                                    Text(RestTimer.label(for: seconds)).tag(seconds)
                                }
                            }
                        } label: {
                            MenuValue(text: RestTimer.label(for: restTimer.choice))
                        }
                    }
                } header: {
                    Text("Rest timer")
                } footer: {
                    Text("Auto rests longer after heavy, big lifts and shorter after lighter accessory work.")
                        .appFont(.footnote)
                }

                Section {
                    Button("Show the welcome screens again") {
                        withoutAnimation { confirmingReplay = true }
                    }
                    .tint(.white)
                } footer: {
                    Text("Your workouts, routines and history are kept.")
                        .appFont(.footnote)
                }
            }
            .listRowBackground(Theme.panel)
        }
        .id(scrollReset)
        .onChange(of: selectedTab) { old, _ in if old == .settings { scrollReset = UUID() } }
        .themedList()
        .navigationTitle("Settings")
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: nameFocused) { _, focused in
            if !focused { firstName = firstName.trimmingCharacters(in: .whitespaces) }
        }
        .sensoryFeedback(.selection, trigger: trainingDaysText)
        .sensoryFeedback(.selection, trigger: goalRaw)
        .fullScreenCover(isPresented: $confirmingReplay) {
            ConfirmPopup(
                title: "See the welcome again?",
                message: "You'll go through the first-time questions again. Your answers will replace the ones here.",
                confirmTitle: "Show me",
                confirmIsDestructive: false,
                cancelTitle: "Cancel",
                onConfirm: {
                    withoutAnimation { confirmingReplay = false }
                    withAnimation(.easeInOut(duration: 0.4)) { completedWelcome = false }
                },
                onResume: { withoutAnimation { confirmingReplay = false } }
            )
            .presentationBackground(.ultraThinMaterial)
        }
    }

    private func toggle(_ weekday: Int) {
        var updated = days
        if updated.contains(weekday) { updated.remove(weekday) } else { updated.insert(weekday) }
        withAnimation(.snappy) {
            trainingDaysText = UserProfile.encodeDays(updated)
            daysPerWeek = max(updated.count, 1)
        }
    }

    private func shuffleCooldown() {
        cooldownIDs = StretchLibrary.randomCooldown().map(\.id).joined(separator: ",")
    }
}

/// The value on a menu row (e.g. "Treadmill ⌃⌄"), in the app's font rather than the system's.
/// (The menu that opens is drawn by iOS, in its own font.)
private struct MenuValue: View {
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            Text(text)
                .font(.custom(AppFont.main, size: 17, relativeTo: .body))
            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 12, weight: .bold))
        }
        .foregroundStyle(Theme.mainText)
    }
}
