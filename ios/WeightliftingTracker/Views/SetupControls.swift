import SwiftUI

/// One exercise in workout setup: name and details on top, then tiles for sets,
/// reps (or seconds) and weight, each with the value between a − and a + button.
struct SetupExerciseCard: View {
    let number: Int
    /// "A1", "A2"… for exercises in a superset (shown instead of the number).
    var tag: String? = nil
    let exerciseName: String
    @Binding var sets: Int
    @Binding var reps: Int
    @Binding var weightText: String
    let lastTime: String?
    /// Why the reps and weight are what they are.
    var advice: Suggestion?

    private var exercise: LibraryExercise? { ExerciseLibrary.exercise(named: exerciseName) }
    private var isTimed: Bool { exercise?.isTimed ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                Text(tag ?? "\(number)")
                    .font(.custom(AppFont.main, size: 17))
                    .foregroundStyle(Theme.background)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(.black))
                VStack(alignment: .leading, spacing: 1) {
                    Text(exerciseName)
                        .font(.custom(AppFont.main, size: 21, relativeTo: .title3))
                        .foregroundStyle(Theme.mainText)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    if let exercise {
                        Text("\(exercise.primaryMuscle.title) · \(exercise.equipmentSummary)")
                            .appFont(.subheadline)
                            .lineLimit(1)
                    }
                }
            }

            HStack(spacing: 10) {
                SetupTile(label: "Sets") {
                    NumberStepper(value: $sets, range: 1...10, step: 1)
                }
                SetupTile(label: isTimed ? "Seconds each"
                          : exercise.map { "Reps (\(Progression.scheme(for: $0).rangeText))" } ?? "Reps each") {
                    NumberStepper(value: $reps, range: isTimed ? 5...600 : 1...50, step: isTimed ? 5 : 1)
                }
            }

            SetupTile(label: "Weight") {
                WeightStepper(text: $weightText)
            }

            if let lastTime {
                Label {
                    Text(lastTime)
                } icon: {
                    Image(systemName: "clock.arrow.circlepath")
                }
                .appFont(.footnote)
                .padding(.horizontal, 4)
            }

            if let advice {
                AdviceLine(suggestion: advice)
                    .padding(.horizontal, 4)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Theme.panel))
    }
}

/// A lighter rounded tile with a small serif label above its control.
struct SetupTile<Content: View>: View {
    let label: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 6) {
            Text(label)
                .appFont(.caption)
            content
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.white.opacity(0.16)))
    }
}

/// − value +, with the number centred between the buttons. Tap the number to type one
/// on the keypad instead; it's kept within the range when the keypad closes.
struct NumberStepper: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int

    @State private var typed = ""
    @FocusState private var typing: Bool

    private let numberFont = Font.custom(AppFont.main, size: 30, relativeTo: .title)

    var body: some View {
        HStack(spacing: 4) {
            StepButton(systemImage: "minus", enabled: value > range.lowerBound) {
                change(to: value - step)
            }
            ZStack {
                // The keypad field: empty with the current value as a faded hint, so typing replaces it.
                TextField("", text: $typed, prompt: Text("\(value)").foregroundStyle(.white.opacity(0.5)))
                    .font(numberFont)
                    .foregroundStyle(Theme.mainText)
                    .multilineTextAlignment(.center)
                    .monospacedDigit()
                    .focused($typing)
                    #if os(iOS)
                    .keyboardType(.numberPad)
                    #endif
                    .opacity(typing ? 1 : 0)
                    .onChange(of: typed) { _, new in
                        let digits = String(new.filter(\.isNumber).prefix(3))
                        if digits != new { typed = digits; return }
                        if let number = Int(digits) {
                            value = min(max(number, range.lowerBound), range.upperBound)
                        }
                    }

                Text("\(value)")
                    .font(numberFont)
                    .foregroundStyle(Theme.mainText)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText(value: Double(value)))
                    .opacity(typing ? 0 : 1)
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .contentShape(Rectangle())
                    .onTapGesture { typing = true }
                    .allowsHitTesting(!typing)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint("Double-tap to type a number")
            }
            .frame(maxWidth: .infinity)
            StepButton(systemImage: "plus", enabled: value < range.upperBound) {
                change(to: value + step)
            }
        }
        .sensoryFeedback(.selection, trigger: value) { _, _ in !typing }
        .onChange(of: typing) { _, isTyping in
            if isTyping {
                typed = ""
            } else {
                if let number = Int(typed) { change(to: number) }
                typed = ""
            }
        }
        .toolbar {
            if typing {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { typing = false }
                        .tint(.black)
                }
            }
        }
    }

    private func change(to newValue: Int) {
        withAnimation(.snappy(duration: 0.2)) {
            value = min(max(newValue, range.lowerBound), range.upperBound)
        }
    }
}

/// − weight +, in 2.5kg or 5lb steps (from Settings). Like sets and reps, tap the number to type
/// one on the keypad (typing replaces it; 0 means bodyweight). Empty means bodyweight.
struct WeightStepper: View {
    @Binding var text: String
    /// For half-width tiles: shows "BW" rather than "Bodyweight" when empty.
    var compact = false

    @State private var typed = ""
    @FocusState private var typing: Bool

    private var placeholder: String { compact ? "BW" : "Bodyweight" }
    private var unit: WeightUnit { WeightUnit.current }
    /// The weight, in the chosen unit.
    private var amount: Double { Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0 }
    private var numberFont: Font { .custom(AppFont.main, size: compact ? 24 : 30, relativeTo: .title) }

    var body: some View {
        HStack(spacing: 4) {
            StepButton(systemImage: "minus", enabled: amount > 0) {
                change(up: false)
            }
            ZStack {
                // The keypad field: empty with the current weight as a faded hint, so typing replaces it.
                TextField("", text: $typed, prompt: Text(text.isEmpty ? placeholder : text)
                    .foregroundStyle(.white.opacity(0.5)))
                    .font(numberFont)
                    .foregroundStyle(Theme.mainText)
                    .multilineTextAlignment(.center)
                    .monospacedDigit()
                    .focused($typing)
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                    .opacity(typing ? 1 : 0)
                    .onChange(of: typed) { _, new in
                        let cleaned = Self.clean(new)
                        if cleaned != new { typed = cleaned; return }
                        // Kept up to date while typing, so logging a set with the keypad open uses it.
                        if !cleaned.isEmpty { text = cleaned }
                    }

                HStack(alignment: .firstTextBaseline, spacing: compact ? 1 : 4) {
                    Text(text.isEmpty ? placeholder : text)
                        .font(numberFont)
                        .foregroundStyle(text.isEmpty ? Color.white.opacity(0.55) : Theme.mainText)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if !text.isEmpty {
                        Text(unit.symbol)
                            .appFont(.subheadline)
                    }
                }
                .opacity(typing ? 0 : 1)
                .frame(maxWidth: .infinity, minHeight: 36)
                .contentShape(Rectangle())
                .onTapGesture { typing = true }
                .allowsHitTesting(!typing)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Double-tap to type a weight")
            }
            .frame(maxWidth: .infinity)
            StepButton(systemImage: "plus", enabled: true) {
                change(up: true)
            }
        }
        .sensoryFeedback(.selection, trigger: text) { _, _ in !typing }
        .onChange(of: typing) { _, isTyping in
            // On closing the keypad, tidy what was typed ("40." → 40, 0 → bodyweight).
            if !isTyping, !typed.isEmpty {
                text = amount > 0 ? Self.format(amount) : ""
            }
            typed = ""
        }
        .toolbar {
            if typing {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { typing = false }
                        .tint(.black)
                }
            }
        }
    }

    private func change(up: Bool) {
        // Snap to the step grid, so 41 goes to 42.5 or 40 (kg).
        let step = unit.step
        let steps = up ? (amount / step).rounded(.down) + 1 : (amount / step).rounded(.up) - 1
        let value = max(steps * step, 0)
        withAnimation(.snappy(duration: 0.2)) {
            text = value > 0 ? Self.format(value) : ""
        }
    }

    private static func format(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }

    /// Digits and at most one decimal point, up to 6 characters.
    private static func clean(_ input: String) -> String {
        var out = ""
        var hasPoint = false
        for c in input {
            if c.isASCII, c.isNumber {
                out.append(c)
            } else if c == "." || c == ",", !hasPoint {
                hasPoint = true
                out.append(c)
            }
        }
        return String(out.prefix(6))
    }
}

/// Closes whichever keypad is open.
func dismissKeyboard() {
    #if os(iOS)
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    #endif
}

/// A solid white circle with a black − or +, matching the app's white buttons.
struct StepButton: View {
    let systemImage: String
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(.black)
                .frame(width: 36, height: 36)
                .background(Circle().fill(.white))
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(systemImage == "plus" ? "Increase" : "Decrease")
    }
}
